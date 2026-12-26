; == 日志压缩包导出 ==

class LogExporter {
    ; 订阅客户端集合变化，保持诊断信息所需缓存/日志最新（计划 2.6 事件契约）
    static Init() {
        EventBus.Subscribe("GameClientsChanged", (data) => this._HandleGameClientsChanged(data))
    }

    static _HandleGameClientsChanged(data) {
        Logger.Info("Diagnostics", "游戏客户端集合变化，数量=" data.clients.Length)
    }

    static CreateArchiveInteractive() {
        defaultName := A_Desktop "\AFA-Logs-" Version.Get() "-" FormatTime(, "yyyyMMdd-HHmmss") ".zip"
        target := FileSelect("S", defaultName, I18n.T("生成日志压缩包"), "ZIP 压缩包 (*.zip)")
        if (target = "")
            return {success: false, cancelled: true, path: "", message: I18n.T("用户取消导出。")}

        result := this.CreateArchive(target)
        if (result.success)
            MessageBox.Info(I18n.T("日志压缩包已生成"), I18n.T("导出成功"))
        else
            MessageBox.Error(result.message, I18n.T("导出失败"))
        return result
    }

    static CreateArchive(targetPath) {
        Logger.Info("Diagnostics", "开始生成日志压缩包")
        if !RegExMatch(targetPath, "i)\.zip$")
            targetPath .= ".zip"

        staging := A_Temp "\ArknightsFrameAssistant\diagnostics-" FormatTime(, "yyyyMMdd-HHmmss") "-" Random(1000, 9999)
        tempZip := staging ".zip"
        result := {success: false, cancelled: false, path: targetPath, message: ""}

        try {
            committed := SettingsService.GetCommitted()
            DirCreate(staging "\logs")
            logFiles := Logger.GetLogFiles()
            retention := Logger.GetRetentionSummary(logFiles)
            for file in logFiles {
                SplitPath(file.path, &fileName)
                try {
                    content := FileRead(file.path, "UTF-8")
                    FileAppend(Logger.Redact(content, true), staging "\logs\" fileName, "UTF-8-RAW")
                } catch Error as e {
                    errorMessage := Logger.Redact(e.Message, true)
                    FileAppend("读取日志失败：" errorMessage "`n", staging "\logs\read-errors.txt", "UTF-8-RAW")
                }
            }

            FileAppend(this._BuildDiagnostics(retention, committed), staging "\diagnostics.txt", "UTF-8-RAW")
            FileAppend(this._BuildSanitizedSettings(committed), staging "\settings-sanitized.ini", "UTF-8-RAW")

            psStage := this._PowerShellQuote(staging)
            psZip := this._PowerShellQuote(tempZip)
            psCode := "Add-Type -AssemblyName System.IO.Compression.FileSystem; [IO.Compression.ZipFile]::CreateFromDirectory(" psStage "," psZip ",[IO.Compression.CompressionLevel]::Optimal,$false)"
            command := "powershell.exe -NoProfile -NonInteractive -Command `"" psCode "`""
            exitCode := RunWait(command, A_ScriptDir, "Hide")
            if (exitCode != 0 || !FileExist(tempZip)) {
                result.message := I18n.T("压缩日志失败，PowerShell 返回码：{1}", exitCode)
                return result
            }

            FileMove(tempZip, targetPath, true)
            result.success := (FileExist(targetPath) != "")
            if (!result.success)
                result.message := I18n.T("压缩包已生成但无法移动到目标位置。")
            else {
                SplitPath(targetPath, &targetName)
                Logger.Info("Diagnostics", "日志压缩包已生成：" targetName)
            }
        } catch Error as e {
            result.message := I18n.T("生成日志压缩包失败：{1}", e.Message)
            Logger.Exception("Diagnostics", e, "压缩包导出失败")
        } finally {
            try {
                if DirExist(staging)
                    DirDelete(staging, true)
            }
            try {
                if FileExist(tempZip)
                    FileDelete(tempZip)
            }
        }
        return result
    }

    static OpenLogDirectory() {
        logDirectory := Logger.GetLogDirectory()
        try {
            if !DirExist(logDirectory)
                DirCreate(logDirectory)
            Run(logDirectory)
        } catch Error as e {
            Logger.Exception("Diagnostics", e, "打开日志目录失败")
            MessageBox.Error(I18n.T("无法打开日志目录：`n{1}", e.Message), I18n.T("打开失败"))
        }
    }

    static _BuildDiagnostics(retention, committed) {
        gamePath := committed.GetImportant("GamePath")
        lines := []
        lines.Push("AFA 诊断信息")
        lines.Push("Version=" Version.Get())
        lines.Push("AutoHotkey=" A_AhkVersion)
        lines.Push("OS=" A_OSVersion)
        lines.Push("OS64=" A_Is64bitOS)
        lines.Push("Compiled=" A_IsCompiled)
        lines.Push("Admin=" A_IsAdmin)
        lines.Push("StartedByGameAutoStart=" AppContext.GetStartedByGameAutoStart())
        lines.Push("GamePathConfigured=" (gamePath != ""))
        lines.Push("GameFileExists=" ((gamePath != "" && FileExist(gamePath)) ? "true" : "false"))
        clients := GameClientRegistry.GetClients()
        lines.Push("GameRunning=" ((GameClientRegistry.HasClients() || GameTarget.ProcessExists()) ? "true" : "false"))
        lines.Push("ClientCount=" clients.Length)
        for i, client in clients
            lines.Push("Client" i "=" client.pid "|" client.hwnd "|" client.serverId "|" client.exePath)
        foreground := GameClientRegistry.GetForegroundClient()
        lines.Push("ForegroundClient=" (foreground = "" ? "" : foreground.pid "|" foreground.serverId))
        for serverId in ServerProfile.Ids()
            lines.Push("RegistryRoot" serverId "=" ServerProfile.RegistryRoot(serverId))
        lines.Push("GeneratedAt=" FormatTime(, "yyyy-MM-dd HH:mm:ss.") A_MSec)
        ; 记录运行时**实际**控制台状态（SetConsoleEnabled 在 AllocConsole 失败时会复位降级，
        ; 设置的 DebugEnabled 值仅存在于 settings-sanitized.ini 中）
        lines.Push("DebugConsoleEnabled=" (Logger.ConsoleEnabled ? "true" : "false"))
        ; 环境事实：导出那一刻在跑的全部进程名
        for line in this._BuildProcessListLines()
            lines.Push(line)
        lines.Push("LogDirectoryAvailable=" (Logger.FileAvailable ? "true" : "false"))
        if !IsObject(retention)
            retention := Logger.GetRetentionSummary()
        lines.Push("LogOrdinaryFileAvailable=" (retention.ordinaryFileAvailable ? "true" : "false"))
        lines.Push("LogCriticalFileAvailable=" (retention.criticalFileAvailable ? "true" : "false"))
        lines.Push("LogOrdinaryFiles=" retention.ordinaryFiles)
        lines.Push("LogOrdinaryBytes=" retention.ordinaryBytes)
        lines.Push("LogOrdinaryBudgetBytes=" retention.ordinaryBudgetBytes)
        lines.Push("LogCriticalFiles=" retention.criticalFiles)
        lines.Push("LogCriticalBytes=" retention.criticalBytes)
        lines.Push("LogCriticalBudgetBytes=" retention.criticalBudgetBytes)
        lines.Push("LogTotalBytes=" retention.totalBytes)
        lines.Push("LogTotalBudgetBytes=" retention.totalBudgetBytes)
        lines.Push("LogPreviousAbnormalProtected=" (retention.previousAbnormalProtected ? "true" : "false"))
        return this._JoinLines(lines)
    }

    static _BuildSanitizedSettings(committed) {
        gamePath := committed.GetImportant("GamePath")
        lines := ["[Hotkeys]"]
        for key, value in committed.GetHotkeys()
            lines.Push(key "=" value)
        lines.Push("")
        lines.Push("[Custom]")
        for key, value in committed.GetCustomSettings()
            lines.Push(key "=" value)
        lines.Push("")
        lines.Push("[Main]")
        safeKeys := ["AutoExit", "AutoOpenSettings", "ExitOnWindowClose", "Frame", "Frame155", "AutoUpdate", "LastDismissedVersion", "LastLaunchedVersion", "UpdateChannel", "UpdateSource", "UseGitHubToken", "AutoRunGame", "AutoStartWithGame", "DismissedChangelogVersion", "DefaultStrongHoldProtocol", "AutoBeginPause", "AutoBeginSpeed", "DebugEnabled"]
        for key in safeKeys
            lines.Push(key "=" committed.GetImportant(key))
        lines.Push("GamePath=" gamePath)
        lines.Push("GitHubToken=<redacted>")
        lines.Push("GitHubTokenProtected=<redacted>")
        return this._JoinLines(lines)
    }

    static _JoinLines(lines) {
        result := ""
        for line in lines
            result .= line "`n"
        return result
    }

    ; 诊断包的环境事实：导出那一刻在跑的全部进程名
    static _BuildProcessListLines() {
        processNames := this._ListRunningProcessNames()
        return ["RunningProcessCount=" processNames.Length
            , "RunningProcesses=" (processNames.Length = 0 ? "(枚举失败)" : this._JoinNameList(processNames))]
    }

    ; 枚举当前所有进程名
    static _ListRunningProcessNames() {
        tempFile := A_Temp "\AFA-processlist-" Random(100000, 999999) ".txt"
        names := Map()
        try {
            RunWait(A_ComSpec " /c tasklist /fo csv /nh > " this._CmdQuote(tempFile), , "Hide")
            if FileExist(tempFile) {
                Loop Read, tempFile {
                    line := Trim(A_LoopReadLine)
                    if (line = "" || SubStr(line, 1, 1) != Chr(34))
                        continue
                    endQuote := InStr(line, Chr(34), , 2)
                    if (endQuote < 2)
                        continue
                    procName := SubStr(line, 2, endQuote - 2)
                    if (procName != "")
                        names[procName] := true
                }
            }
        } catch Error {
        } finally {
            if FileExist(tempFile) {
                try FileDelete(tempFile)
            }
        }
        result := []
        for procName, _ in names
            result.Push(procName)
        return this._SortedNames(result)
    }

    ; 简单插入排序（进程数量级 ~10²，足够；避免依赖任何外部排序工具）
    static _SortedNames(items) {
        sorted := []
        for item in items {
            pos := sorted.Length + 1
            while (pos > 1 && StrCompare(sorted[pos - 1], item) > 0) {
                pos -= 1
            }
            sorted.InsertAt(pos, item)
        }
        return sorted
    }

    static _JoinNameList(items) {
        result := ""
        for item in items
            result .= (result = "" ? "" : " ") item
        return result
    }

    ; cmd 重定向用的引用
    static _CmdQuote(value) {
        return Chr(34) StrReplace(value, Chr(34), "") Chr(34)
    }

    static _PowerShellQuote(value) {
        return "'" StrReplace(value, "'", "''") "'"
    }
}
