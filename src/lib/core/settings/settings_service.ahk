; == 设置服务 ==
; 配置写入唯一入口（单键写口 UpdatePersistedValue），负责配置加载/保存/应用/重置的编排。

class SettingsSubmission {
    __New(draft, isApply, baseCommitted, baseVersion, phase) {
        this.draft := draft
        this.isApply := isApply
        this.baseCommitted := baseCommitted
        this.baseVersion := baseVersion
        this.phase := phase
        this.missingEntries := []
        this.missingPaths := []
        this.pathEntries := []
        this.autoStartCandidate := ""
    }
}

class SettingsService {
    static _Committed := ""
    static _CommittedVersion := 0
    static STATUS_CONFIRMATION_REQUIRED := "confirmation_required"
    static STATUS_NOT_COMMITTED := "not_committed"
    static STATUS_COMMITTED := "committed"
    static STATUS_RESET := "reset"
    static STATUS_CANCELLED := "cancelled"
    static STATUS_NOT_WRITTEN := "not_written"
    static NOTICE_INFO := "info"
    static NOTICE_WARNING := "warning"
    static NOTICE_ERROR := "error"
    static PHASE_CONFLICTS := "conflicts"
    static PHASE_TOKEN := "token"
    static PHASE_TOKEN_STORAGE := "token_storage"
    static PHASE_PATHS := "paths"
    static PHASE_MISSING_PATHS := "missing_paths"
    static PHASE_VALIDATE_PATHS := "validate_paths"
    static PHASE_CUSTOM_HOTKEYS := "custom_hotkeys"
    static PHASE_AUTO_START := "auto_start"
    static PHASE_AUTO_START_AUDIT := "auto_start_audit"
    static PHASE_COMMIT := "commit"

    ; 当前已提交配置的只读快照
    static GetCommitted() {
        return this._Committed
    }

    ; 内部：替换已提交快照并推进版本
    static _ReplaceCommitted(committed) {
        this._Committed := committed
        this._CommittedVersion += 1
    }

    ; 从当前已提交配置建立独立的设置草稿
    static CreateDraft() {
        return SettingsDraft.FromCommitted(this._Committed)
    }

    ; 启动时加载设置
    static Initialize() {
        Config.CleanupStaleFiles()
        CustomHotkeyStore.CleanupStaleFiles()
        Config.MigrateFrameRate()
        Config.MigrateGitHubToken()
        Config.MigrateHotkeyCase()
        Config.LoadFromIni()
        Config.MigrateHoverOperate()
        if (IniRead(Config.IniFile, "Main", "ThemeMode", "__AFA_MISSING_KEY__") = "__AFA_MISSING_KEY__") {
            themeBackfill := Config._PersistSingleValue("ThemeMode", "auto")
            if !themeBackfill.success
                Logger.Warn("Settings", "回填主题设置失败：" themeBackfill.message)
        }
        Config.MigrateGamePaths()
        this._ReplaceCommitted(this._CaptureCommitted())
        I18n.Init(this._Committed.GetImportant("Language"))
        Theme.Confirm(this._Committed.GetImportant("ThemeMode"))
        this._RefreshRuntime()
    }

    ; 内部：从当前工作副本建立已提交配置快照
    static _CaptureCommitted() {
        return this._CreateCommitted(this._DraftFromWorkingCopy())
    }

    ; 内部：把显式设置值集规范化为新的已提交快照
    static _CreateCommitted(draft) {
        return CommittedSettings(
            draft.GetHotkeys(),
            draft.GetImportantSettings(),
            draft.GetCustomSettings(),
            Config.NormalizeCustomHotkeys(draft.GetCustomHotkeys())
        )
    }

    ; 内部：启动加载时从旧配置工作副本建立初始候选
    static _DraftFromWorkingCopy() {
        hotkeys := Map()
        for key in Config.AllHotkeys
            hotkeys[key] := Config.GetHotkey(key)
        important := Map()
        for key in Config.AllImportant
            important[key] := Config.GetImportant(key)
        custom := Map()
        for key in Config.AllCustom
            custom[key] := Config.GetCustom(key)
        return SettingsDraft(hotkeys, important, custom, Config.AllCustomHotkeys)
    }

    ; 内部：刷新与配置相关的运行时缓存
    static _RefreshRuntime() {
        Logger.SetConsoleEnabled(this._Committed.GetImportant("DebugEnabled") == "1")
        TimingService.Refresh()
        HotkeyService.SetHoverOperate(this._Committed.GetCustom("HoverOperate") == "1")
        lang := this._Committed.GetImportant("Language")
        if (lang = "auto")
            lang := I18n.DetectAutoLocale()
        I18n.SetLocale(lang)
        if IsSet(LevelDetector)
            LevelDetector.SyncGuardSetting()
    }

    ; 单键配置变更入口：在短临界区内完成读取旧值、写盘、更新快照与发布 SettingsChanged
    static UpdatePersistedValue(key, value) {
        wasCritical := A_IsCritical
        Critical("On")
        try {
            return this._UpdatePersistedValueCore(key, value)
        } finally {
            Critical(wasCritical)
        }
    }

    ; 内部：串行执行一次单键写入及快照、事件同步
    static _UpdatePersistedValueCore(key, value) {
        if (key != "Frame"
            && !Config.AllHotkeys.Has(key)
            && !Config.AllCustom.Has(key)
            && !Config.AllImportant.Has(key)) {
            return this._SingleValueNotWritten(key, "未知配置键：" key)
        }

        previousValue := this._Committed.GetValue(key)
        persistResult := Config._PersistSingleValue(key, value)
        if (!persistResult.success)
            return this._SingleValueNotWritten(key, persistResult.message)

        committedValue := persistResult.value
        if (key = "Frame") {
            Config.SetImportant("Frame", committedValue)
        } else if (Config.AllHotkeys.Has(key)) {
            Config.SetHotkey(key, committedValue)
        } else if (Config.AllCustom.Has(key)) {
            Config.SetCustom(key, committedValue)
        } else if (Config.AllImportant.Has(key)) {
            Config.SetImportant(key, committedValue)
        }
        this._ReplaceCommitted(this._Committed.WithValue(key, committedValue))

        if (key = "ThemeMode")
            Theme.Confirm(committedValue)
        EventBus.Publish("SettingsChanged", {key: key, value: committedValue, previousValue: previousValue})
        return this._SingleValueResult(key, committedValue, true, true, this.STATUS_COMMITTED, "")
    }

    ; 按当前已提交值取反自动开局开关，不读取调用方基准或窗口草稿
    static ToggleAutoBeginSetting(key) {
        wasCritical := A_IsCritical
        Critical("On")
        try {
            currentValue := this._Committed.GetImportant(key)
            newValue := (currentValue = "1") ? "0" : "1"
            return this._UpdatePersistedValueCore(key, newValue)
        } finally {
            Critical(wasCritical)
        }
    }

    ; 单键写入结果：success/committed 表示已落盘并替换快照；failedDomains 留给后续运行域投影结果
    static _SingleValueResult(key, value, success, committed, status, message, failedDomains := []) {
        return {
            success: success,
            committed: committed,
            status: status,
            key: key,
            value: value,
            message: message,
            failedDomains: failedDomains
        }
    }

    static _SingleValueNotWritten(key, message) {
        return this._SingleValueResult(key, "", false, false, this.STATUS_NOT_WRITTEN, message)
    }

    ; 保存并关闭
    static Save(draft) {
        return this._StartSubmission(draft, false)
    }

    ; 应用设置
    static Apply(draft) {
        return this._StartSubmission(draft, true)
    }

    ; 界面收集用户选择后继续同一次保存或应用
    static ResumeSubmission(pending, accepted) {
        if (!IsObject(pending))
            return this._SubmissionResult(this.STATUS_NOT_COMMITTED)
        if (!accepted) {
            if (pending.phase = this.PHASE_MISSING_PATHS)
                Logger.Warn("Settings", "保存中止：用户选择自行修正无效路径，共 " pending.missingEntries.Length " 条")
            else if (pending.phase = this.PHASE_AUTO_START_AUDIT)
                Logger.Warn("Settings", "保存中止：用户取消启用随游戏自动启动")
            return this._SubmissionFailed(pending)
        }
        if (this._CommittedVersion != pending.baseVersion)
            return this._SubmissionFailed(pending, [this._StaleSubmissionNotice()])
        return this._AdvanceSubmission(pending)
    }

    ; 取消设置修改
    static Cancel() {
        Theme.Confirm(this._Committed.GetImportant("ThemeMode"))
        Logger.Info("Settings", "取消设置修改并恢复配置")
        result := this._SubmissionResult(this.STATUS_CANCELLED)
        result.committed := this._Committed
        return result
    }

    ; 重置按键为默认值
    static Reset() {
        EventBus.Publish("HotkeyOff")        ; Legacy
        EventBus.Publish("UnsetSwitchKey")   ; Legacy
        EventBus.Publish("SettingsSaveStarting")
        Config.ResetHotkeyToDefaults()
        saveResult := Config.SaveHotkeysToIni()
        if (!saveResult.success) {
            Logger.Warn("Settings", "重置按键并保存中止：" saveResult.message)
            HotkeyService.RestoreAfterSaveFailure()
            return this._SubmissionResult(this.STATUS_NOT_COMMITTED,
                [this._Notice(this.NOTICE_ERROR, I18n.T("设置保存失败"), saveResult.message)])
        }
        this._ReplaceCommitted(this._Committed.WithHotkeys(Config.AllHotkeys, Config.GetCustom("SwitchHotkey")))
        this._RefreshRuntime()
        EventBus.Publish("SettingsReset")
        Logger.Info("Settings", "已重置按键并保存默认设置")
        result := this._SubmissionResult(this.STATUS_RESET)
        result.committed := this._Committed
        return result
    }

    ; 内部：开始一次保存/应用并捕获基线草稿、快照与版本
    static _StartSubmission(submittedDraft, isApply) {
        wasCritical := A_IsCritical
        Critical("On")
        try {
            pending := SettingsSubmission(submittedDraft.Clone(), isApply,
                this._Committed, this._CommittedVersion, this.PHASE_CONFLICTS)
        } finally {
            Critical(wasCritical)
        }
        return this._AdvanceSubmission(pending)
    }

    ; 内部：按阶段推进同一次提交
    static _AdvanceSubmission(pending) {
        notices := []
        loop {
            result := ""
            switch pending.phase {
                case this.PHASE_CONFLICTS:
                    result := this._CheckConflicts(pending, notices)
                case this.PHASE_TOKEN:
                    result := this._CheckToken(pending, notices)
                case this.PHASE_TOKEN_STORAGE:
                    result := this._PrepareTokenStorage(pending, notices)
                case this.PHASE_PATHS:
                    result := this._CheckPaths(pending, notices)
                case this.PHASE_MISSING_PATHS:
                    result := this._ConfirmMissingPaths(pending)
                case this.PHASE_VALIDATE_PATHS:
                    result := this._ValidatePaths(pending, notices)
                case this.PHASE_CUSTOM_HOTKEYS:
                    result := this._ValidateCustomHotkeys(pending, notices)
                case this.PHASE_AUTO_START:
                    result := this._PrepareAutoStart(pending, notices)
                case this.PHASE_AUTO_START_AUDIT:
                    pending.phase := this.PHASE_COMMIT
                    continue
                case this.PHASE_COMMIT:
                    return this._CommitSubmission(pending, notices)
                default:
                    throw Error("未知设置提交阶段：" pending.phase)
            }
            if IsObject(result)
                return result
        }
    }

    ; 内部：热键冲突阻断校验
    static _CheckConflicts(pending, notices) {
        conflictNotice := this._ValidateHotkeyConflicts(pending.draft)
        if IsObject(conflictNotice) {
            notices.Push(conflictNotice)
            return this._SubmissionFailed(pending, notices)
        }
        pending.phase := this.PHASE_TOKEN
        return ""
    }

    ; 内部：Token 网络验证（仅当与提交基线不同）
    static _CheckToken(pending, notices) {
        currentToken := pending.draft.GetImportant("GitHubToken")
        Logger.RegisterSecret(currentToken)
        persistedToken := pending.baseCommitted.GetImportant("GitHubToken")
        if (StrLen(currentToken) > 0 && StrCompare(currentToken, persistedToken, true) != 0) {
            tokenResult := GitHubTokenService.Validate(currentToken)
            if (!tokenResult.valid) {
                Logger.Warn("Settings", "GitHub Token 验证失败：" tokenResult.message)
                pending.phase := this.PHASE_TOKEN_STORAGE
                return this._ConfirmationResult(pending, I18n.T("Token验证失败"),
                    I18n.T("GitHub Token验证失败：{1}`n`n是否仍要保存此Token？", tokenResult.message), notices)
            }
            Logger.Info("Settings", "GitHub Token 验证成功")
            notices.Push(this._Notice(this.NOTICE_INFO, I18n.T("Token有效"),
                I18n.T("GitHub Token验证成功！`n用户: {1}`nAPI配额: {2}", tokenResult.username, tokenResult.rateLimit)))
        }
        pending.phase := this.PHASE_TOKEN_STORAGE
        return ""
    }

    ; 内部：Token 存储加密准备
    static _PrepareTokenStorage(pending, notices) {
        tokenStorage := Config.PrepareGitHubTokenForStorage(pending.draft.GetImportant("GitHubToken"))
        if (!tokenStorage.success) {
            Logger.Warn("Settings", "保存中止：GitHub Token 无法安全保存（" tokenStorage.message "）")
            notices.Push(this._Notice(this.NOTICE_ERROR, I18n.T("设置保存失败"),
                I18n.T("GitHub Token 无法安全保存：`n{1}", tokenStorage.message)))
            return this._SubmissionFailed(pending, notices)
        }
        pending.phase := this.PHASE_PATHS
        return ""
    }

    ; 内部：检查路径存在性并收集待确认的失效记录
    static _CheckPaths(pending, notices) {
        missingEntries := []
        missingPaths := []
        pathEntries := []
        for entry in ServerProfile.AllGamePathEntries() {
            value := pending.draft.GetImportant(entry.key)
            if (StrLen(value) = 0)
                continue
            if !FileExist(value) {
                missingEntries.Push(entry)
                missingPaths.Push(value)
                continue
            }
            pathEntries.Push({key: entry.key, path: value, serverId: entry.serverId})
        }
        pending.missingEntries := missingEntries
        pending.missingPaths := missingPaths
        pending.pathEntries := pathEntries
        if (missingEntries.Length > 0) {
            pending.phase := this.PHASE_MISSING_PATHS
            return this._ConfirmationResult(pending, I18n.T("路径不存在"),
                this._BuildMissingPathsPrompt(missingEntries, missingPaths), notices)
        }
        pending.phase := this.PHASE_VALIDATE_PATHS
        return ""
    }

    ; 内部：用户确认后清理候选草稿中的失效路径
    static _ConfirmMissingPaths(pending) {
        this._ClearConfirmedPaths(pending.draft, pending.missingEntries)
        pending.phase := this.PHASE_VALIDATE_PATHS
        return ""
    }

    ; 内部：验证已存在路径的区服归属
    static _ValidatePaths(pending, notices) {
        for item in pending.pathEntries {
            info := ServerProfile.FromExePath(item.path)
            if (StrLen(info.serverId) = 0 || info.serverId = "Unknown") {
                Logger.Warn("Settings", "保存中止：无法从路径推断区服：" item.path)
                notices.Push(this._Notice(this.NOTICE_ERROR, I18n.T("路径不正确"),
                    I18n.T("游戏路径不正确：`n{1}`n`n目标文件不是明日方舟可执行文件（Arknights.exe），请修正后再保存。", item.path)))
                return this._SubmissionFailed(pending, notices)
            }
            Logger.Info("Settings", "游戏路径区服识别：" info.serverId " - " item.path)
        }
        pending.phase := this.PHASE_CUSTOM_HOTKEYS
        return ""
    }

    ; 内部：验证自定义按键功能与参数
    static _ValidateCustomHotkeys(pending, notices) {
        for i, entry in pending.draft.GetCustomHotkeys() {
            result := CustomScriptEngine.Validate(entry.Func, entry.Arg)
            if (!result.success) {
                name := StrLen(entry.Name) > 0 ? entry.Name : I18n.T("自定义按键 {1}", i)
                Logger.Warn("Settings", "保存中止：自定义按键「" name "」功能参数非法：" result.message)
                notices.Push(this._Notice(this.NOTICE_ERROR, I18n.T("自定义按键参数错误"),
                    I18n.T("自定义按键「{1}」：`n{2}", name, result.message)))
                return this._SubmissionFailed(pending, notices)
            }
        }
        pending.phase := this.PHASE_AUTO_START
        return ""
    }

    ; 内部：校验自启候选路径并收集审核确认
    static _PrepareAutoStart(pending, notices) {
        candidate := this._BuildAutoStartCandidate(pending.draft)
        candidate.appliedPaths := []
        if (candidate.supported) {
            collect := this._CollectAutoStartPaths(candidate.enabled, candidate.paths)
            if (StrLen(collect.invalidMessage) > 0) {
                Logger.Warn("Settings", "保存中止：随游戏自动启动设置验证失败：" collect.invalidMessage)
                notices.Push(this._Notice(this.NOTICE_ERROR, I18n.T("无法启用随游戏自动启动"), collect.invalidMessage))
                return this._SubmissionFailed(pending, notices)
            }
            candidate.appliedPaths := collect.paths
        }
        pending.autoStartCandidate := candidate
        if (candidate.supported && candidate.enabled && candidate.appliedPaths.Length > 0
            && pending.baseCommitted.GetImportant("AutoStartWithGame") != "1") {
            pending.phase := this.PHASE_AUTO_START_AUDIT
            return this._ConfirmationResult(pending, I18n.T("启用随游戏自动启动"),
                I18n.T("启用此功能需要开启 Windows 的“进程创建成功审核”。`nWindows 将为进程启动记录安全日志；关闭此功能后，审核设置仍会保留。`n`n是否继续？"), notices)
        }
        pending.phase := this.PHASE_COMMIT
        return ""
    }

    ; 内部：服务端热键冲突校验
    static _ValidateHotkeyConflicts(draft) {
        result := HotkeyConflictValidator.FindAllInDraft(draft)
        if !result.HasConflicts
            return ""
        customHotkeys := draft.GetCustomHotkeys()
        lines := ""
        for conflict in result.Items {
            first := HotkeyConflictValidator.GetDisplayName(conflict.FirstControl, customHotkeys)
            second := HotkeyConflictValidator.GetDisplayName(conflict.SecondControl, customHotkeys)
            lines .= (StrLen(lines) = 0 ? "" : "`n") first " = " conflict.Key " ↔ " second
        }
        Logger.Warn("Settings", "保存中止：检测到 " result.Items.Length " 处热键冲突：" lines)
        return this._Notice(this.NOTICE_ERROR, I18n.T("存在按键冲突"),
            I18n.T("检测到热键冲突：`n{1}`n`n请先修改冲突的按键后再保存或应用。", lines))
    }

    ; 内部：发布设置事实、提交候选并返回结果
    static _CommitSubmission(pending, notices) {
        if (this._CommittedVersion != pending.baseVersion) {
            notices.Push(this._StaleSubmissionNotice())
            return this._SubmissionFailed(pending, notices)
        }
        saved := false
        hotkeysTurnedOff := false
        try {
            EventBus.Publish("HotkeyOff")        ; Legacy
            EventBus.Publish("UnsetSwitchKey")   ; Legacy
            EventBus.Publish("SettingsSaveStarting")
            hotkeysTurnedOff := true
            wasCritical := A_IsCritical
            Critical("On")
            try {
                if (this._CommittedVersion != pending.baseVersion) {
                    notices.Push(this._StaleSubmissionNotice())
                    return this._SubmissionFailed(pending, notices)
                }
                persistResult := this._PersistDraft(pending.draft, pending)
                if (!persistResult.success) {
                    for notice in persistResult.notices
                        notices.Push(notice)
                    return this._SubmissionFailed(pending, notices)
                }
                this._ReplaceCommitted(this._CreateCommitted(pending.draft))
                Config.ReplaceWorkingCopy(pending.draft)
            } finally {
                Critical(wasCritical)
            }
            Theme.Confirm(this._Committed.GetImportant("ThemeMode"))
            this._RefreshRuntime()
            this._ResetGameStateIfNeeded()
            result := this._SubmissionResult(this.STATUS_COMMITTED, notices)
            result.committed := this._Committed
            if (pending.isApply) {
                saved := true
                EventBus.Publish("SettingsApplied", {success: true, committed: this._Committed})
                Logger.Info("Settings", "设置已应用")
                result.completionNotice := this._Notice(this.NOTICE_INFO, I18n.T("应用成功"), I18n.T("设置已应用！"))
            } else {
                saved := true
                EventBus.Publish("SettingsSaved", {success: true, committed: this._Committed})
                Logger.Info("Settings", "设置已保存并关闭")
                result.completionNotice := this._Notice(this.NOTICE_INFO, I18n.T("保存成功"),
                    I18n.T("设置已保存！后续可双击右下角托盘区图标或通过右键菜单打开设置"))
            }
            return result
        } finally {
            if (hotkeysTurnedOff && !saved)
                HotkeyService.RestoreAfterSaveFailure()
        }
    }

    static _PersistDraft(draft, pending) {
        autoStartState := this._SnapshotAutoStartState(draft, pending.baseCommitted)
        autoStartResult := this._ApplyGameAutoStart(pending.autoStartCandidate)
        if (!autoStartResult.success) {
            Logger.Warn("Settings", "保存中止：随游戏自动启动设置应用失败")
            autoStartRestored := this._RestoreAutoStart(autoStartState)
            notice := autoStartResult.notice
            if (!autoStartRestored)
                notice.message .= "`n`n" I18n.T("随游戏自动启动的计划任务可能已改变，重启 AFA 会自动校准。")
            return {success: false, notices: [notice]}
        }

        this._NormalizeDraftGamePaths(draft)

        saveResult := Config.SaveAllToIni(draft)
        if (!saveResult.success)
            return {success: false, notices: [this._BuildSaveFailureNotice(saveResult.message, this._RestoreAutoStart(autoStartState))]}

        customSaveResult := CustomHotkeyStore.Save(draft.GetCustomHotkeys())
        if (!customSaveResult.success) {
            Logger.Warn("Settings", "保存中止：自定义按键文件写入失败：" customSaveResult.message)
            rollback := this._RollbackPersistence(saveResult.backup, autoStartState)
            Logger.Info("Settings", "设置未保存，回滚结果：Settings.ini=" (rollback.rolledBack ? "已恢复" : "未恢复") "，计划任务=" (rollback.autoStartRestored ? "已恢复" : "未恢复"))
            return {success: false, notices: [this._BuildSaveFailureNotice(
                this._BuildCustomSaveFailureMessage(customSaveResult.message, rollback.rolledBack), rollback.autoStartRestored)]}
        }
        Config.DiscardIniBackup(saveResult.backup)
        this._LogConfirmedPathsCleared(pending.missingEntries, pending.missingPaths)
        return {success: true, notices: []}
    }

    ; 内部：自定义按键文件写入失败提示（含回滚结果）
    static _BuildCustomSaveFailureMessage(customMessage, rolledBack) {
        message := I18n.T("配置文件写入失败：{1}", customMessage) "`n`n"
        if (rolledBack)
            return message I18n.T("设置未保存，原配置已恢复。")
        return message I18n.T("设置未保存，但配置文件可能已被部分修改，请检查 Settings.ini 与 CustomHotkeys.json。")
    }

    ; 内部：保存失败提示结果
    static _BuildSaveFailureNotice(message, autoStartRestored) {
        if (!autoStartRestored)
            message .= "`n`n" I18n.T("随游戏自动启动的计划任务可能已改变，重启 AFA 会自动校准。")
        return this._Notice(this.NOTICE_ERROR, I18n.T("设置保存失败"), message)
    }

    ; 内部：回退已提交的文件与已应用的自启任务
    static _RollbackPersistence(iniBackup, autoStartState) {
        rolledBack := (StrLen(iniBackup) = 0) ? true : Config.RollbackIni(iniBackup)
        return {rolledBack: rolledBack, autoStartRestored: this._RestoreAutoStart(autoStartState)}
    }

    ; 内部：捕获提交前的自启状态（保存失败时用于恢复任务）
    static _SnapshotAutoStartState(draft, committed) {
        if !draft.AllImportant.Has("AutoStartWithGame")
            return {supported: false, enabled: false, paths: []}
        enabled := committed.GetImportant("AutoStartWithGame") = "1"
        if (!enabled)
            return {supported: true, enabled: false, paths: []}
        return {supported: true, enabled: true, paths: GameAutoStartManager.GetConfiguredGamePaths(committed)}
    }

    ; 内部：读取本次提交的自启候选值
    static _BuildAutoStartCandidate(draft) {
        enabledValue := draft.GetImportant("AutoStartWithGame")
        enabled := (enabledValue = "1")
        candidates := []
        for entry in ServerProfile.AllGamePathEntries()
            candidates.Push(draft.GetImportant(entry.key))
        return {
            supported: draft.AllImportant.Has("AutoStartWithGame"),
            enabled: enabled,
            enabledValue: enabledValue,
            paths: GameAutoStartManager.NormalizeConfiguredGamePaths(candidates)
        }
    }

    ; 应用随游戏自动启动配置（外部任务成功后才保存开关）
    static _ApplyGameAutoStart(candidate) {
        if !candidate.supported
            return {success: true}
        if (candidate.enabled && candidate.appliedPaths.Length = 0) {
            Logger.Info("Settings", "无有效路径：跳过随游戏自动启动的计划任务创建")
            return {success: true}
        }
        result := GameAutoStartManager.Apply(candidate.enabled, candidate.appliedPaths)
        if (!result.success) {
            title := candidate.enabled ? I18n.T("启用随游戏自动启动失败") : I18n.T("关闭随游戏自动启动失败")
            return {success: false, notice: this._Notice(this.NOTICE_ERROR, title, result.message)}
        }
        return {success: true}
    }

    ; 内部：把计划任务恢复到已持久化状态
    static _RestoreAutoStart(state) {
        if (!state.supported)
            return true
        try {
            if (!state.enabled) {
                result := GameAutoStartManager.Disable()
                if (!result.success) {
                    Logger.Error("Settings", "恢复随游戏自动启动失败：" result.message)
                    return false
                }
            } else if (state.paths.Length > 0) {
                auditResult := GameAutoStartManager.EnableProcessCreationAudit()
                if (!auditResult.success) {
                    Logger.Error("Settings", "恢复随游戏自动启动失败：" auditResult.message)
                    return false
                }
                taskResult := GameAutoStartManager.EnsureTask(state.paths)
                if (!taskResult.success) {
                    Logger.Error("Settings", "恢复随游戏自动启动失败：" taskResult.message)
                    return false
                }
            } else
                Logger.Warn("Settings", "自启开关已开启但无已持久化路径，跳过计划任务恢复")
            return true
        } catch Error as e {
            Logger.Error("Settings", "恢复随游戏自动启动失败：" e.Message)
            return false
        }
    }

    ; 收集要写入自启任务的路径；返回 {paths, invalidMessage}
    static _CollectAutoStartPaths(enabled, configuredPaths) {
        result := {paths: [], invalidMessage: ""}
        if (!enabled)
            return result

        for gamePath in configuredPaths {
            if (StrLen(gamePath) = 0)
                continue
            validation := GameAutoStartManager.ValidateGamePath(gamePath)
            if (!validation.success) {
                result.invalidMessage := validation.message
                return result
            }
            result.paths.Push(validation.path)
        }
        return result
    }

    ; 内部：把已配置的游戏路径规范化为绝对长路径
    static _NormalizeDraftGamePaths(draft) {
        for entry in ServerProfile.AllGamePathEntries() {
            gamePath := draft.GetImportant(entry.key)
            if (StrLen(gamePath) = 0)
                continue
            normalized := GameAutoStartManager.NormalizeGamePath(gamePath)
            if (StrLen(normalized) > 0 && normalized != gamePath)
                draft.SetImportant(entry.key, normalized)
        }
    }

    ; 在候选草稿中清空已确认的失效路径
    static _ClearConfirmedPaths(draft, missingEntries) {
        for entry in missingEntries
            draft.SetImportant(entry.key, "")
    }

    ; 记录已提交的失效路径清理
    static _LogConfirmedPathsCleared(missingEntries, missingPaths) {
        if (missingEntries.Length = 0)
            return
        Logger.Info("Settings", "已清除 " missingEntries.Length " 条失效游戏路径记录：" this._BuildMissingPathsLines(missingEntries, missingPaths))
    }

    ; 无效路径多行文本（“区服名: 路径”）
    static _BuildMissingPathsLines(missingEntries, missingPaths) {
        lines := ""
        for i, entry in missingEntries {
            label := StrLen(entry.name) > 0 ? entry.name ": " : ""
            lines .= (StrLen(lines) = 0 ? "" : "`n") label missingPaths[i]
        }
        return lines
    }

    ; 无效路径询问文案（选“是”才会清除配置）
    static _BuildMissingPathsPrompt(missingEntries, missingPaths) {
        return I18n.T("以下游戏路径已不存在：`n{1}`n`n是否清除这些路径记录并继续保存？",
            this._BuildMissingPathsLines(missingEntries, missingPaths))
    }

    ; 内部：设置命令的结构化结果与待显示提示
    static _SubmissionResult(status, notices := []) {
        success := (status = this.STATUS_COMMITTED || status = this.STATUS_RESET || status = this.STATUS_CANCELLED)
        result := {
            success: success,
            committed: "",
            status: status,
            notices: [],
            completionNotice: "",
            confirmation: "",
            pending: ""
        }
        for notice in notices
            result.notices.Push(notice)
        return result
    }

    static _ConfirmationResult(pending, title, message, notices := []) {
        result := this._SubmissionResult(this.STATUS_CONFIRMATION_REQUIRED, notices)
        result.pending := pending
        result.confirmation := {title: title, message: message}
        return result
    }

    static _SubmissionFailed(pending, notices := []) {
        Logger.Warn("Settings", pending.isApply ? "设置应用中止" : "设置保存中止")
        return this._SubmissionResult(this.STATUS_NOT_COMMITTED, notices)
    }

    static _Notice(kind, title, message) {
        return {kind: kind, title: title, message: message}
    }

    static _StaleSubmissionNotice() {
        return this._Notice(this.NOTICE_ERROR, I18n.T("设置保存失败"), I18n.T("设置在提交过程中已发生变化，请重新保存或应用。"))
    }

    ; 重置游戏状态
    static _ResetGameStateIfNeeded() {
        if (this._Committed.GetImportant("AutoExit") == "1" && !GameTarget.Exists()) {
            GameMonitor.ResetRunRecord()
        }
    }
}
