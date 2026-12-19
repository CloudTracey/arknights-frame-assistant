; == 设置服务 ==
; 配置写入唯一入口（单键写口 UpdatePersistedValue），负责配置加载/保存/应用/重置的编排。

class SettingsService {
    static _Committed := ""

    static Init() {
        EventBus.Subscribe("SettingsSaveRequested", (data) => this.Save(data.draft))
        EventBus.Subscribe("SettingsApplyRequested", (data) => this.Apply(data.draft))
        EventBus.Subscribe("SettingsCancelRequested", (*) => this.Cancel())
        EventBus.Subscribe("SettingsResetRequested", (*) => this.Reset())
    }

    ; 当前已提交配置的只读快照
    static GetCommitted() {
        return this._Committed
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
        this._Committed := this._CaptureCommitted()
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
        this._Committed := this._Committed.WithValue(key, committedValue)

        if (key = "ThemeMode")
            Theme.Confirm(committedValue)
        EventBus.Publish("SettingsChanged", {key: key, value: committedValue, previousValue: previousValue})
        return this._SingleValueResult(key, committedValue, true, true, "committed", "")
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
        return this._SingleValueResult(key, "", false, false, "not_written", message)
    }

    ; 保存并关闭
    static Save(draft) {
        return this._SaveOrApply(draft, false)
    }

    ; 应用设置
    static Apply(draft) {
        return this._SaveOrApply(draft, true)
    }

    ; 取消设置修改
    static Cancel() {
        Theme.Confirm(this._Committed.GetImportant("ThemeMode"))
        Logger.Info("Settings", "取消设置修改并恢复配置")
        EventBus.Publish("SettingsCancelled")
    }

    ; 重置按键为默认值
    static Reset() {
        result := MessageBox.Confirm(I18n.T("  确定重置*所有*非自定义按键为默认设置吗 ？"), I18n.T("重置按键设置"))
        if (result != "Yes")
            return
        EventBus.Publish("HotkeyOff")        ; Legacy
        EventBus.Publish("UnsetSwitchKey")   ; Legacy
        EventBus.Publish("SettingsSaveStarting")
        Config.ResetHotkeyToDefaults()
        saveResult := Config.SaveHotkeysToIni()
        if (!saveResult.success) {
            Logger.Warn("Settings", "重置按键并保存中止：" saveResult.message)
            HotkeyService.RestoreAfterSaveFailure()
            MessageBox.Error(saveResult.message, I18n.T("设置保存失败"))
            return
        }
        this._Committed := this._Committed.WithHotkeys(Config.AllHotkeys, Config.GetCustom("SwitchHotkey"))
        this._RefreshRuntime()
        EventBus.Publish("SettingsReset")
        Logger.Info("Settings", "已重置按键并保存默认设置")
    }

    ; 内部：保存/应用共用流程；只在校验与持久化候选副本
    static _SaveOrApply(submittedDraft, isApply) {
        draft := submittedDraft.Clone()
        saved := false
        try {
            if (!this._ValidateAndPersist(draft)) {
                Logger.Warn("Settings", isApply ? "设置应用中止" : "设置保存中止")
                return {success: false}
            }
            Theme.Confirm(this._Committed.GetImportant("ThemeMode"))
            this._RefreshRuntime()
            this._ResetGameStateIfNeeded()
            result := {success: true, committed: this._Committed}
            if (isApply) {
                saved := true
                EventBus.Publish("SettingsApplied", result)
                Logger.Info("Settings", "设置已应用")
                MessageBox.Info(I18n.T("设置已应用！"), I18n.T("应用成功"))
            } else {
                saved := true
                EventBus.Publish("SettingsSaved", result)
                Logger.Info("Settings", "设置已保存并关闭")
                MessageBox.Info(I18n.T("设置已保存！后续可双击右下角托盘区图标或通过右键菜单打开设置"), I18n.T("保存成功"))
            }
            return result
        } finally {
            if (!saved)
                HotkeyService.RestoreAfterSaveFailure()
        }
    }

    ; 内部：验证并持久化显式传入的候选草稿
    static _ValidateAndPersist(draft) {
        EventBus.Publish("HotkeyOff")        ; Legacy
        EventBus.Publish("UnsetSwitchKey")   ; Legacy
        EventBus.Publish("SettingsSaveStarting")

        validation := this._ValidateDraft(draft)
        if (!validation.success)
            return false
        if (!this._PersistDraft(draft, validation))
            return false
        this._Committed := this._CreateCommitted(draft)
        Config.ReplaceWorkingCopy(draft)
        return true
    }

    ; 内部：校验草稿；返回 {success, missingEntries, missingPaths}
    static _ValidateDraft(draft) {
        Logger.RegisterSecret(draft.GetImportant("GitHubToken"))

        currentToken := draft.GetImportant("GitHubToken")
        persistedToken := this._Committed.GetImportant("GitHubToken")
        if (currentToken != "" && currentToken != persistedToken) {
            tokenResult := GitHubTokenService.Validate(currentToken)
            if (!tokenResult.valid) {
                Logger.Warn("Settings", "GitHub Token 验证失败：" tokenResult.message)
                result := MessageBox.Confirm(I18n.T("GitHub Token验证失败：{1}`n`n是否仍要保存此Token？", tokenResult.message), I18n.T("Token验证失败"))
                if (result = "No")
                    return {success: false}
            } else {
                Logger.Info("Settings", "GitHub Token 验证成功")
                MessageBox.Info(I18n.T("GitHub Token验证成功！`n用户: {1}`nAPI配额: {2}", tokenResult.username, tokenResult.rateLimit), I18n.T("Token有效"))
            }
        }

        ; 预检 Token 的 DPAPI 加密
        tokenStorage := Config.PrepareGitHubTokenForStorage(currentToken)
        if (!tokenStorage.success) {
            Logger.Warn("Settings", "保存中止：GitHub Token 无法安全保存（" tokenStorage.message "）")
            MessageBox.Error(I18n.T("GitHub Token 无法安全保存：`n{1}", tokenStorage.message), I18n.T("设置保存失败"))
            return {success: false}
        }

        ; 验证游戏路径
        missingEntries := []
        missingPaths := []
        pathEntries := []   ; {key, path, serverId}，只保留非空配置项供后续区服校验
        for entry in ServerProfile.AllGamePathEntries() {
            value := draft.GetImportant(entry.key)
            if (value = "")
                continue
            attrs := FileExist(value)
            if (attrs = "") {
                missingEntries.Push(entry)
                missingPaths.Push(value)
                continue
            }
            ; 含目录：统一由 FromExePath 判是否为 Arknights.exe
            pathEntries.Push({key: entry.key, path: value, serverId: entry.serverId})
        }
        if (missingEntries.Length > 0) {
            if (MessageBox.Confirm(this._BuildMissingPathsPrompt(missingEntries, missingPaths), I18n.T("路径不存在")) != "Yes") {
                Logger.Warn("Settings", "保存中止：用户选择自行修正无效路径，共 " missingEntries.Length " 条")
                return {success: false}
            }
            ; 只记录清理意图，真正清空候选草稿推迟到落盘前（_ClearConfirmedPaths）
        }
        for item in pathEntries {
            info := ServerProfile.FromExePath(item.path)
            if (info.serverId = "" || info.serverId = "Unknown") {
                MessageBox.Error(I18n.T("游戏路径不正确：`n{1}`n`n目标文件不是明日方舟可执行文件（Arknights.exe），请修正后再保存。", item.path), I18n.T("路径不正确"))
                Logger.Warn("Settings", "保存中止：无法从路径推断区服：" item.path)
                return {success: false}
            }
            Logger.Info("Settings", "游戏路径区服识别：" info.serverId " - " item.path)
        }

        ; 校验自定义按键功能与参数
        for i, entry in draft.GetCustomHotkeys() {
            result := CustomScriptEngine.Validate(entry.Func, entry.Arg)
            if (!result.success) {
                name := entry.Name != "" ? entry.Name : I18n.T("自定义按键 {1}", i)
                Logger.Warn("Settings", "保存中止：自定义按键「" name "」功能参数非法：" result.message)
                MessageBox.Error(I18n.T("自定义按键「{1}」：`n{2}", name, result.message), I18n.T("自定义按键参数错误"))
                return {success: false}
            }
        }

        return {success: true, missingEntries: missingEntries, missingPaths: missingPaths}
    }

    static _PersistDraft(draft, validation) {
        autoStartState := this._SnapshotAutoStartState(draft)
        this._ClearConfirmedPaths(draft, validation.missingEntries)
        autoStartCandidate := this._BuildAutoStartCandidate(draft)
        autoStartOk := this._ApplyGameAutoStart(autoStartCandidate)
        if (!autoStartOk) {
            Logger.Warn("Settings", "保存中止：随游戏自动启动设置应用失败")
            this._RestoreAutoStart(autoStartState)
            return false
        }

        ; 保存到 INI；已确认的失效路径清理在此提交
        this._NormalizeDraftGamePaths(draft)

        saveResult := Config.SaveAllToIni(draft)
        if (!saveResult.success) {
            this._ShowSaveFailure(saveResult.message, this._RestoreAutoStart(autoStartState))
            return false
        }

        ; 落盘自定义按键（独立文件）
        customSaveResult := CustomHotkeyStore.Save(draft.GetCustomHotkeys())
        if (!customSaveResult.success) {
            Logger.Warn("Settings", "保存中止：自定义按键文件写入失败：" customSaveResult.message)
            rollback := this._RollbackPersistence(saveResult.backup, autoStartState)
            Logger.Info("Settings", "设置未保存，回滚结果：Settings.ini=" (rollback.rolledBack ? "已恢复" : "未恢复") "，计划任务=" (rollback.autoStartRestored ? "已恢复" : "未恢复"))
            this._ShowSaveFailure(this._BuildCustomSaveFailureMessage(customSaveResult.message, rollback.rolledBack), rollback.autoStartRestored)
            return false
        }
        Config.DiscardIniBackup(saveResult.backup)
        this._LogConfirmedPathsCleared(validation.missingEntries, validation.missingPaths)
        return true
    }

    ; 内部：自定义按键文件写入失败提示（含回滚结果）
    static _BuildCustomSaveFailureMessage(customMessage, rolledBack) {
        message := I18n.T("配置文件写入失败：{1}", customMessage) "`n`n"
        if (rolledBack)
            return message I18n.T("设置未保存，原配置已恢复。")
        return message I18n.T("设置未保存，但配置文件可能已被部分修改，请检查 Settings.ini 与 CustomHotkeys.json。")
    }

    ; 内部：保存失败提示
    static _ShowSaveFailure(message, autoStartRestored) {
        if (!autoStartRestored)
            message .= "`n`n" I18n.T("随游戏自动启动的计划任务可能已改变，重启 AFA 会自动校准。")
        MessageBox.Error(message, I18n.T("设置保存失败"))
    }

    ; 内部：回退已提交的文件与已应用的自启任务
    static _RollbackPersistence(iniBackup, autoStartState) {
        rolledBack := (iniBackup = "") ? true : Config.RollbackIni(iniBackup)
        return {rolledBack: rolledBack, autoStartRestored: this._RestoreAutoStart(autoStartState)}
    }

    ; 内部：捕获提交前的自启状态（保存失败时用于恢复任务）
    static _SnapshotAutoStartState(draft) {
        if !draft.AllImportant.Has("AutoStartWithGame")
            return {supported: false, enabled: false, paths: []}
        enabled := this._Committed.GetImportant("AutoStartWithGame") = "1"
        if (!enabled)
            return {supported: true, enabled: false, paths: []}
        return {supported: true, enabled: true, paths: GameAutoStartManager.GetConfiguredGamePaths(this._Committed)}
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
            return true

        enabled := candidate.enabled
        collect := this._CollectAutoStartPaths(enabled, candidate.paths)
        if (collect.invalidMessage != "") {
            MessageBox.Error(collect.invalidMessage, I18n.T("无法启用随游戏自动启动"))
            return false
        }
        appliedGamePaths := collect.paths
        if (enabled && appliedGamePaths.Length = 0) {
            ; 无有效路径：跳过任务创建/删除，且不改动开关
            Logger.Info("Settings", "无有效路径：跳过随游戏自动启动的计划任务创建")
            return true
        }

        if (enabled && candidate.enabledValue != "1") {
            result := MessageBox.Confirm(I18n.T("启用此功能需要开启 Windows 的“进程创建成功审核”。`nWindows 将为进程启动记录安全日志；关闭此功能后，审核设置仍会保留。`n`n是否继续？"), I18n.T("启用随游戏自动启动"))
            if (result = "No")
                return false
        }

        result := GameAutoStartManager.Apply(enabled, appliedGamePaths)
        if (!result.success) {
            MessageBox.Error(result.message, enabled ? I18n.T("启用随游戏自动启动失败") : I18n.T("关闭随游戏自动启动失败"))
            return false
        }
        return true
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
            if (gamePath = "")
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
            if (gamePath = "")
                continue
            normalized := GameAutoStartManager.NormalizeGamePath(gamePath)
            if (normalized != "" && normalized != gamePath)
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
            label := entry.name != "" ? entry.name ": " : ""
            lines .= (lines = "" ? "" : "`n") label missingPaths[i]
        }
        return lines
    }

    ; 无效路径询问文案（选“是”才会清除配置）
    static _BuildMissingPathsPrompt(missingEntries, missingPaths) {
        return I18n.T("以下游戏路径已不存在：`n{1}`n`n是否清除这些路径记录并继续保存？",
            this._BuildMissingPathsLines(missingEntries, missingPaths))
    }

    ; 重置游戏状态
    static _ResetGameStateIfNeeded() {
        if (this._Committed.GetImportant("AutoExit") == "1" && !GameTarget.Exists()) {
            GameMonitor.ResetRunRecord()
        }
    }
}
