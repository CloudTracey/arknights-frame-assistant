; == 更新协调器 ==
; 协调更新流程的各个模块；与 UpdateUI 之间只通过更新事件通信。

class Updater {
    ; 每源下载重试次数（降级前）
    static DownloadRetries := 3
    ; 重试间隔（毫秒）
    static DownloadRetryDelay := 1000
    ; 启动延迟检查时间（毫秒）
    static StartupDelay := 100

    ; 初始化：订阅事件
    static Init() {
        ; 订阅应用启动事件（自动检查）
        EventBus.Subscribe("AppStartCompleted", (*) => this.CheckOnStartup())
        ; 订阅手动检查更新事件
        EventBus.Subscribe("UpdateCheckRequested", (*) => this.CheckManual())
        ; 订阅更新确认事件
        EventBus.Subscribe("UpdateConfirmRequested", (data) => this.DownloadWithAltSource(data))
        ; 订阅更新忽略事件
        EventBus.Subscribe("UpdateIgnoreRequested", (data) => this.HandleUpdateIgnored(data))
        ; 订阅下载取消事件
        EventBus.Subscribe("UpdateDownloadCancelRequested", (*) => this.HandleDownloadCancelled())
        ; 订阅手动下载事件
        EventBus.Subscribe("UpdateManualDownloadRequested", (data) => this.HandleManualDownload(data))
    }

    ; 启动时检查（异步）
    static CheckOnStartup() {
        ; 延迟执行，避免阻塞GUI初始化
        SetTimer(() => this._DoCheck(false), -this.StartupDelay)
    }

    ; 手动检查
    static CheckManual() {
        ; 立即执行检查
        this._DoCheck(true)
    }

    ; 内部：执行版本检查
    static _DoCheck(isManual) {
        committed := SettingsService.GetCommitted()
        Logger.Info("Updater", "开始检查更新 manual=" isManual)
        ; 自动检查时，检查是否开启了自动更新
        if (!isManual && committed.GetImportant("AutoUpdate") != "1") {
            return
        }

        ; 执行版本检查
        EventBus.Publish("UpdateCheckStarted", {isManual: isManual})
        checkResult := VersionChecker.Check(committed)
        Logger.Info("Updater", "版本检查结果 status=" checkResult.status)

        ; 处理检查结果
        switch checkResult.status {
            case "up_to_date":
                ; 清除已忽略版本记录（当前已是最新）
                dismissedVersion := SettingsService.GetCommitted().GetImportant("LastDismissedVersion")
                if (dismissedVersion != "") {
                    saveResult := SettingsService.UpdatePersistedValue("LastDismissedVersion", "")
                    if (!saveResult.committed) {
                        Logger.Warn("Updater", "清除已忽略版本记录失败：" saveResult.message)
                        MessageBox.Warning(I18n.T("当前版本已是最新，但忽略版本记录未能清除：`n{1}", saveResult.message), I18n.T("配置未保存"))
                    }
                }

            case "update_available":
                ; 检查是否是已忽略的版本
                lastDismissed := SettingsService.GetCommitted().GetImportant("LastDismissedVersion")
                if (!isManual && lastDismissed == checkResult.remoteVersion) {
                    ; 自动检查时，如果该版本已被忽略，则跳过
                    EventBus.Publish("UpdateCheckCompleted", {isManual: isManual, status: "update_available", localVersion: checkResult.localVersion})
                    return
                }

                ; 发布更新可用事件
                Logger.Info("Updater", "发布更新可用：新版本 " checkResult.remoteVersion "，manual=" isManual)
                EventBus.Publish("UpdateAvailable", {
                    localVersion: checkResult.localVersion,
                    remoteVersion: checkResult.remoteVersion,
                    downloadUrl: checkResult.downloadUrl,
                    expectedHash: checkResult.HasProp("expectedHash") ? checkResult.expectedHash : "",
                    isManual: isManual,
                    changelogBody: checkResult.HasProp("changelogBody") ? checkResult.changelogBody : "",
                    source: checkResult.HasProp("source") ? checkResult.source : "",
                    settingsSnapshot: committed
                })

            case "rate_limited":
                ; 自动检查时静默降级到国内源
                if (!isManual) {
                    fallbackResult := ReleaseRepository.CheckDomestic(checkResult.localVersion, committed)
                    if (fallbackResult.status = "update_available") {
                        Logger.Info("Updater", "自动降级到国内源成功，发现新版本 " fallbackResult.remoteVersion)
                        EventBus.Publish("UpdateAvailable", {
                            localVersion: fallbackResult.localVersion,
                            remoteVersion: fallbackResult.remoteVersion,
                            downloadUrl: fallbackResult.downloadUrl,
                            expectedHash: fallbackResult.HasProp("expectedHash") ? fallbackResult.expectedHash : "",
                            isManual: isManual,
                            changelogBody: fallbackResult.HasProp("changelogBody") ? fallbackResult.changelogBody : "",
                            source: fallbackResult.HasProp("source") ? fallbackResult.source : ReleaseRepository.SourceDomestic,
                            settingsSnapshot: committed
                        })
                        EventBus.Publish("UpdateCheckCompleted", {isManual: isManual, status: "update_available", localVersion: fallbackResult.localVersion})
                        return
                    }
                }

            case "token_invalid":
                ; 自动检查时静默降级到国内源
                if (!isManual) {
                    fallbackResult := ReleaseRepository.CheckDomestic(checkResult.localVersion, committed)
                    if (fallbackResult.status = "update_available") {
                        Logger.Info("Updater", "自动降级到国内源成功，发现新版本 " fallbackResult.remoteVersion)
                        EventBus.Publish("UpdateAvailable", {
                            localVersion: fallbackResult.localVersion,
                            remoteVersion: fallbackResult.remoteVersion,
                            downloadUrl: fallbackResult.downloadUrl,
                            expectedHash: fallbackResult.HasProp("expectedHash") ? fallbackResult.expectedHash : "",
                            isManual: isManual,
                            changelogBody: fallbackResult.HasProp("changelogBody") ? fallbackResult.changelogBody : "",
                            source: fallbackResult.HasProp("source") ? fallbackResult.source : ReleaseRepository.SourceDomestic,
                            settingsSnapshot: committed
                        })
                        EventBus.Publish("UpdateCheckCompleted", {isManual: isManual, status: "update_available", localVersion: fallbackResult.localVersion})
                        return
                    }
                }
        }
        EventBus.Publish("UpdateCheckCompleted", {
            isManual: isManual,
            status: checkResult.status,
            localVersion: checkResult.HasProp("localVersion") ? checkResult.localVersion : "",
            message: checkResult.HasProp("message") ? checkResult.message : "",
            suggestToken: checkResult.HasProp("suggestToken") ? checkResult.suggestToken : false
        })
    }

    ; 下载入口
    static DownloadWithAltSource(params, triedFallback := false) {
        this._TryDownload(params, triedFallback)
    }

    ; 内部：执行单次下载
    static _ExecuteDownloadAttempt(downloadParams) {
        UpdateDownloader.Download(downloadParams)
    }

    ; 内部：带重试的单源下载
    ; reason: 上次失败的简要原因
    static _TryDownload(params, triedFallback, retryCount := 0, reason := "") {
        EventBus.Publish("UpdateDownloadStarted", {retryCount: retryCount, reason: reason})

        ; downloadParams 结构约定：{downloadUrl, expectedHash, localVersion, remoteVersion, ...}
        ; expectedHash：下载文件的期望 SHA-256
        downloadParams := {
            downloadUrl: params.downloadUrl,
            localVersion: params.localVersion,
            remoteVersion: params.remoteVersion,
            expectedHash: params.HasProp("expectedHash") ? params.expectedHash : "",
            onProgress: (data) => EventBus.Publish("UpdateDownloadProgress", {
                downloadedBytes: data.loaded,
                totalBytes: data.total,
                speedBytesPerSec: data.speed
            }),
            onComplete: (result) => this.HandleDownloadSuccess(result),
            onError: (error) => this.HandleDownloadRetryOrFallback(error, params, triedFallback, retryCount),
            onCancel: (info) => this.HandleDownloadCancelComplete()
        }

        SetTimer(() => this._ExecuteDownloadAttempt(downloadParams), -10)
    }

    ; 下载错误处理——重试或降级
    static HandleDownloadRetryOrFallback(error, params, triedFallback, retryCount) {
        Logger.Warn("Updater", "下载失败 retry=" retryCount " fallback=" triedFallback " message=" error.message)
        if (error.HasProp("cancelled") && error.cancelled) {
            return
        }

        ; 同源重试
        if (retryCount < this.DownloadRetries - 1) {
            Sleep(this.DownloadRetryDelay)
            reason := error.HasProp("reason") ? error.reason : error.message
            EventBus.Publish("UpdateDownloadRetryScheduled", {retryCount: retryCount + 1, reason: reason})
            this._TryDownload(params, triedFallback, retryCount + 1, reason)
            return
        }

        ; 同源重试耗尽，尝试降级备选源
        if (!triedFallback) {
            EventBus.Publish("UpdateFallbackNotice")
            fallbackInfo := this._GetFallbackDownloadInfo(params)
            if (fallbackInfo.downloadUrl != "") {
                Logger.Info("Updater", "同源重试耗尽，降级备选源下载")
                fallbackParams := {
                    downloadUrl: fallbackInfo.downloadUrl,
                    localVersion: params.localVersion,
                    remoteVersion: params.remoteVersion,
                    expectedHash: fallbackInfo.expectedHash,
                    source: fallbackInfo.source,
                    settingsSnapshot: params.HasProp("settingsSnapshot") ? params.settingsSnapshot : ""
                }
                this._TryDownload(fallbackParams, true, 0)
                return
            }
        }

        ; 降级也失败，显示错误
        ; 用不含"下载失败:"前缀的原始原因，避免与弹窗标题/前缀重复
        reason := error.HasProp("reason") ? error.reason : error.message
        EventBus.Publish("UpdateDownloadFailed", {reason: reason})
    }

    ; 内部：获取备选源的下载信息（重新用备选源检查版本）
    ; 返回 {downloadUrl, expectedHash, source}：备选源下载地址 + 期望 SHA-256 + 实际来源
    static _GetFallbackDownloadInfo(params) {
        committed := params.HasProp("settingsSnapshot") ? params.settingsSnapshot : ""
        if !IsObject(committed)
            committed := SettingsService.GetCommitted()
        failedSource := params.HasProp("source") ? params.source : ""
        if (failedSource = ReleaseRepository.SourceGithub)
            fallbackFromGithub := false
        else if (failedSource = ReleaseRepository.SourceDomestic)
            fallbackFromGithub := true
        else
            fallbackFromGithub := (committed.GetImportant("UpdateSource") != "2")

        localVersion := params.localVersion
        fallbackSource := fallbackFromGithub ? ReleaseRepository.SourceGithub : ReleaseRepository.SourceDomestic
        Logger.Info("Updater", "下载失败，降级到：" (fallbackFromGithub ? "GitHub" : "国内源"))
        fallbackResult := fallbackFromGithub
            ? ReleaseRepository.CheckGithub(localVersion, committed)
            : ReleaseRepository.CheckDomestic(localVersion, committed)

        if (fallbackResult.status = "update_available" || fallbackResult.status = "up_to_date") {
            fallbackUrl := fallbackResult.HasProp("downloadUrl") ? fallbackResult.downloadUrl : ""
            Logger.Info("Updater", "备选源检查成功 status=" fallbackResult.status "，downloadUrl=" fallbackUrl)
            return {
                downloadUrl: fallbackUrl,
                expectedHash: fallbackResult.HasProp("expectedHash") ? fallbackResult.expectedHash : "",
                source: fallbackSource
            }
        }
        Logger.Warn("Updater", "备选源检查失败 status=" fallbackResult.status)
        return {downloadUrl: "", expectedHash: "", source: ""}
    }

    ; 下载成功处理
    static HandleDownloadSuccess(result) {
        Logger.Info("Updater", "更新下载完成，准备执行自替换")
        EventBus.Publish("UpdateDownloadCompleted", {tempFile: result.tempFile})
        ; 执行自替换
        this.ExecuteSelfReplacement(result)
    }

    ; 处理下载取消
    static HandleDownloadCancelled() {
        ; 取消下载器
        UpdateDownloader.Cancel()
    }

    ; 处理下载取消完成
    static HandleDownloadCancelComplete() {
        Logger.Info("Updater", "用户取消更新下载")
        EventBus.Publish("UpdateDownloadCancelled")
    }

    ; 执行自替换
    static ExecuteSelfReplacement(downloadResult) {
        replaceResult := SelfReplacer.ExecuteReplacement({
            newFilePath: downloadResult.tempFile,
            backupOldVersion: true
        })

        if (!replaceResult.success) {
            Logger.Error("Updater", "自替换启动失败：" replaceResult.error)
            MessageBox.Error(I18n.T("启动更新失败：`n{1}", replaceResult.error), I18n.T("更新失败"))
        } else {
            Logger.Info("Updater", "自替换已启动，即将退出程序")
        }
    }

    ; 处理忽略此版本
    static HandleUpdateIgnored(data) {
        Logger.Info("Updater", "用户忽略版本 " data.remoteVersion " 的更新提示")
        ; 记录忽略的版本号
        saveResult := SettingsService.UpdatePersistedValue("LastDismissedVersion", data.remoteVersion)

        ; 显示提示
        if (saveResult.status = SettingsService.STATUS_COMMITTED_WITH_FAILURES)
            return
        else if (saveResult.success)
            MessageBox.Info(I18n.T("已忽略版本 {1} 的更新提示。`n`n下次自动检查更新时将不再提示此版本。", data.remoteVersion), I18n.T("已忽略"))
        else
            MessageBox.Warning(I18n.T("已关闭本次更新提示，但忽略状态未能写入配置：`n{1}", saveResult.message), I18n.T("配置未保存"))
    }

    ; 处理手动下载
    static HandleManualDownload(data) {
        url := (data != "" && data.HasProp("url") && data.url != "") ? data.url : "https://www.bilibili.com/opus/1178139405104185363"
        Run(url)
    }
}
