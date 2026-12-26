; == 更新公告检查器 ==

class ChangelogChecker {
    static ChangelogFile := ""

    ; 订阅启动时的公告展示请求；同时初始化缓存文件路径
    static Init() {
        this.ChangelogFile := A_AppData "\ArknightsFrameAssistant\PC\changelog.json"
        EventBus.Subscribe("ChangelogShowRequested", (*) => this.CheckAndShow())
    }

    ; 启动时只展示已缓存且覆盖当前版本的公告，不发起日志请求
    static CheckAndShow() {
        currentVersion := Version.Get()
        dismissedVersion := SettingsService.GetCommitted().GetImportant("DismissedChangelogVersion")

        if (dismissedVersion = currentVersion) {
            Logger.Info("Changelog", "已忽略当前版本 " currentVersion " 的公告，跳过")
            return
        }

        releases := this._LoadCachedReleases()
        if (!this._HasVersion(releases, currentVersion)) {
            Logger.Info("Changelog", "公告缓存不存在或未覆盖当前版本 " currentVersion "，跳过启动公告")
            return
        }

        body := this._BuildBody(releases)
        if (body = "")
            return

        Logger.Info("Changelog", "发布更新公告，当前版本 " currentVersion)
        EventBus.Publish("ChangelogAvailable", {version: currentVersion, body: body})
    }

    ; 更新弹窗按需日志：只返回高于本地版本的更新内容
    static GetUpdateChangelogBody(localVersion, remoteVersion, source, committed, prefetchedReleases := "") {
        releases := this._GetReleasesForVersion(remoteVersion, source, committed, prefetchedReleases)
        if (releases.Length = 0)
            return ""
        if (!this._HasVersion(releases, remoteVersion)) {
            Logger.Warn("Changelog", "更新日志未覆盖远程版本 " remoteVersion "，本次不展示")
            return ""
        }
        return this._BuildBody(releases, localVersion)
    }

    ; 关于页“更新公告”：缓存已覆盖当前版本则复用，否则按首选源按需获取
    static GetCurrentVersionBody() {
        currentVersion := Version.Get()
        releases := this._LoadCachedReleases()
        if (this._HasVersion(releases, currentVersion))
            return this._BuildBody(releases)

        fetched := this._GetReleasesForVersion(currentVersion, "", SettingsService.GetCommitted())
        if (fetched.Length > 0)
            return this._BuildBody(fetched)

        return this._BuildBody(releases)
    }

    ; 供网络层保存已获取到的发布内容（仅保留公告渲染字段）
    static SaveCachedReleases(releases) {
        if (StrLen(this.ChangelogFile) = 0)
            return
        try {
            SplitPath(this.ChangelogFile, , &cacheDir)
            if (!DirExist(cacheDir))
                DirCreate(cacheDir)

            json := '{"versions":['
            firstAdded := false
            for release in releases {
                if (!release.HasProp("tag_name") || StrLen(release.tag_name) = 0)
                    continue
                body := release.HasProp("body") ? release.body : ""
                date := release.HasProp("date") ? release.date : ""
                if (firstAdded)
                    json .= ","
                json .= '{"tag_name":"' VersionUtils.EscapeJsonString(release.tag_name)
                    . '","date":"' VersionUtils.EscapeJsonString(date)
                    . '","body":"' VersionUtils.EscapeJsonString(body) '"}'
                firstAdded := true
            }
            json .= ']}'

            if (FileExist(this.ChangelogFile))
                FileDelete(this.ChangelogFile)
            FileAppend(json, this.ChangelogFile, "UTF-8")
        } catch as err {
            Logger.Warn("Changelog", "保存更新公告缓存失败：" err.Message)
        }
    }

    ; 内部：缓存已覆盖目标版本就直接返回，否则按来源顺序按需获取
    static _GetReleasesForVersion(targetVersion, preferredSource, committed, prefetchedReleases := "") {
        releases := this._LoadCachedReleases()
        if (this._HasVersion(releases, targetVersion))
            return releases

        if (IsObject(prefetchedReleases) && prefetchedReleases.Length > 0 && this._HasVersion(prefetchedReleases, targetVersion)) {
            Logger.Info("Changelog", "复用本次检查已获取的日志，版本 " targetVersion)
            this.SaveCachedReleases(prefetchedReleases)
            return prefetchedReleases
        }

        Logger.Info("Changelog", "日志缓存未覆盖版本 " targetVersion "，按需获取")
        return this._FetchAndStore(targetVersion, preferredSource, committed)
    }

    ; 内部：先尝试首选来源，失败或未覆盖目标版本时再尝试另一来源
    static _FetchAndStore(targetVersion, preferredSource, committed) {
        source := preferredSource
        if (source != ReleaseRepository.SourceGithub && source != ReleaseRepository.SourceDomestic)
            source := (committed.GetImportant("UpdateSource") == "2") ? ReleaseRepository.SourceGithub : ReleaseRepository.SourceDomestic

        sources := [source]
        sources.Push((source = ReleaseRepository.SourceGithub) ? ReleaseRepository.SourceDomestic : ReleaseRepository.SourceGithub)

        fallbackReleases := []
        for candidate in sources {
            Logger.Info("Changelog", "按需获取更新日志，来源=" candidate)
            fetched := ReleaseRepository.FetchChangelog(candidate, committed)
            if (fetched.Length = 0) {
                Logger.Warn("Changelog", "更新日志获取失败，来源=" candidate)
                continue
            }

            this.SaveCachedReleases(fetched)
            if (StrLen(targetVersion) = 0 || this._HasVersion(fetched, targetVersion))
                return fetched
            fallbackReleases := fetched
        }
        return fallbackReleases
    }

    ; 内部：读取 changelog.json
    static _LoadCachedReleases() {
        if (StrLen(this.ChangelogFile) = 0 || !FileExist(this.ChangelogFile))
            return []
        try {
            return VersionUtils.ParseReleasesArray(FileRead(this.ChangelogFile, "UTF-8"))
        } catch {
            return []
        }
    }

    ; 内部：缓存是否包含指定版本（空正文的版本也算已覆盖）
    static _HasVersion(releases, version) {
        if (StrLen(version) = 0)
            return false
        for release in releases {
            if (release.HasProp("tag_name") && release.tag_name = version)
                return true
        }
        return false
    }

    ; 内部：按版本降序拼接公告文本；localVersion 为空时展示全部历史
    static _BuildBody(releases, localVersion := "") {
        pending := []
        for release in releases {
            if (release.body = "")
                continue
            if (StrLen(localVersion) > 0 && VersionUtils.CompareVersions(localVersion, release.tag_name) >= 0)
                continue
            pending.Push(release)
        }

        if (pending.Length = 0)
            return ""

        ; 降序排列（最高版本在前）
        Loop pending.Length - 1 {
            Loop pending.Length - A_Index {
                if (VersionUtils.CompareVersions(pending[A_Index].tag_name, pending[A_Index + 1].tag_name) < 0) {
                    temp := pending[A_Index]
                    pending[A_Index] := pending[A_Index + 1]
                    pending[A_Index + 1] := temp
                }
            }
        }

        result := ""
        for i, entry in pending {
            localizedBody := ChangelogFormat.LocalizeBody(entry.body)
            dateHeaderPattern := "m)^## (\d{4}-\d{2}-\d{2})"
            cleanBody := RegExReplace(localizedBody, dateHeaderPattern, "## " entry.tag_name " ($1)")
            if (i > 1)
                result .= "`r`n`r`n---`r`n`r`n"
            result .= cleanBody
        }
        return result
    }
}
