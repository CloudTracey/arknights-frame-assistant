; == 更新源仓库 ==
; 承载版本检查的 GitHub/国内源实现与按需日志获取，供 VersionChecker / ChangelogChecker 调用。

class ReleaseRepository {
    ; GitHub API地址（完整列表，含预发布）
    static ApiUrl := "https://api.github.com/repos/CloudTracey/arknights-frame-assistant/releases?per_page=100"

    ; GitHub API地址（仅正式版）
    static StableApiUrl := "https://api.github.com/repos/CloudTracey/arknights-frame-assistant/releases/latest"

    ; 国内源 CDN 基地址（正式版和测试版分别拼接 /stable/... 和 /beta/...）
    static CdnBaseUrl := "https://release.arknightsframeassistant.com"

    ; GitHub 条件请求缓存文件（按接口区分）
    static GithubLatestCacheFile := ""
    static GithubReleasesCacheFile := ""

    ; 检查结果实际来源标识
    static SourceGithub := "github"
    static SourceDomestic := "domestic"

    ; 超时设置（毫秒）
    static TimeoutMs := 5000

    static CheckGithub(localVersion, committed) {
        useGitHubToken := committed.GetImportant("UseGitHubToken")
        updateChannel := committed.GetImportant("UpdateChannel")
        isStable := (updateChannel == "1")

        ; 选择API URL
        if (isStable) {
            apiUrl := this.StableApiUrl
            VersionChecker._Log("更新渠道: 正式版")
        } else {
            apiUrl := this.ApiUrl
            VersionChecker._Log("更新渠道: 测试版")
        }

        VersionChecker._Log("========== 开始版本检查 ==========")
        VersionChecker._Log("Timestamp: " VersionChecker._Timestamp())
        VersionChecker._Log("本地版本: [" localVersion "] 长度: " StrLen(localVersion))
        VersionChecker._Log("API URL: " apiUrl)
        VersionChecker._Log("超时设置: " this.TimeoutMs "ms")
        gitHubToken := ""

        ; 检查本地版本是否有效
        if (localVersion = "") {
            VersionChecker._Log("错误: 本地版本为空!")
            return {status: "check_failed", localVersion: localVersion, remoteVersion: "", downloadUrl: "", message: I18n.T("无法获取本地版本号")}
        }

        ; 是否使用GitHub Token进行更新检查
        if (useGitHubToken == 1) {
            ; 获取Token
            gitHubToken := committed.GetImportant("GitHubToken")
            VersionChecker._Log("GitHub Token长度: " StrLen(gitHubToken))
        }

        cacheFile := isStable ? this.GithubLatestCacheFile : this.GithubReleasesCacheFile
        cached := this._LoadGithubCheckCache(cacheFile)

        ; 构建请求头Map（用于日志）
        headersMap := Map(
            "Accept", "application/vnd.github.v3+json",
            "User-Agent", "ArknightsFrameAssistant/" localVersion
        )
        if (gitHubToken != "")
            headersMap["Authorization"] := "token " gitHubToken
        if (IsObject(cached))
            headersMap["If-None-Match"] := cached.etag

        VersionChecker._LogRequest("VERSION_CHECK_REQUEST", apiUrl, "GET", headersMap)

        try {
            req := VersionChecker._CreateHttpRequest(apiUrl, gitHubToken)
            if (req.error != "") {
                VersionChecker._Log("创建HTTP请求失败: " req.error)
                return {status: "check_failed", localVersion: localVersion, remoteVersion: "", downloadUrl: "", message: I18n.T("网络错误: {1}", req.error)}
            }

            if (IsObject(cached)) {
                try req.http.SetRequestHeader("If-None-Match", cached.etag)
                catch {
                    VersionChecker._Log("设置 If-None-Match 失败，改用普通请求")
                    cached := ""
                }
            }

            VersionChecker._Log("发送请求...")
            req.http.Send()
            checkStart := A_TickCount
            Loop {
                Sleep(50)
                if (req.http.readyState >= 4)
                    break
                if (A_TickCount - checkStart > this.TimeoutMs) {
                    try req.http.Abort()
                    VersionChecker._Log("版本检查超时")
                    return {status: "check_failed", localVersion: localVersion, remoteVersion: "", downloadUrl: "", message: I18n.T("请求超时，请检查网络连接")}
                }
            }
            VersionChecker._Log("请求已发送，等待响应...")

            resp := VersionChecker._GetResponseInfo(req.http)
            VersionChecker._LogResponse("VERSION_CHECK_RESPONSE", resp.statusCode, resp.statusText, resp.headers, resp.body)

            ; 检查HTTP状态
            if (resp.statusCode = 401) {
                VersionChecker._Log("Token无效（401未授权）")
                return {status: "token_invalid", localVersion: localVersion, remoteVersion: "", downloadUrl: "", message: I18n.T("GitHub Token无效，请检查设置")}
            }
            if (resp.statusCode = 403) {
                VersionChecker._Log("检测到API频率限制")
                return {status: "rate_limited", localVersion: localVersion, remoteVersion: "", downloadUrl: "", message: I18n.T("API请求频率超限。请在设置中配置GitHub Token以提高配额"), suggestToken: true}
            }

            prefetchedReleases := []
            if (resp.statusCode = 304) {
                if (!IsObject(cached)) {
                    VersionChecker._Log("收到304但无可用条件缓存")
                    return {status: "check_failed", localVersion: localVersion, remoteVersion: "", downloadUrl: "", message: I18n.T("服务器返回错误: {1} {2}", resp.statusCode, resp.statusText)}
                }
                VersionChecker._Log("GitHub 响应未变化（304），复用上次检查结果")
                remoteVersion := cached.remoteVersion
                downloadUrl := cached.downloadUrl
                expectedHash := cached.expectedHash
            } else if (resp.statusCode = 200) {
                if (isStable) {
                    ; 正式版：/releases/latest 返回单个对象
                    remoteVersion := VersionUtils.ExtractJsonValue(resp.body, "tag_name")
                    downloadUrl := VersionUtils.ExtractJsonValue(resp.body, "browser_download_url")

                    ; 提取 AFA.exe asset 的 SHA-256 摘要（GitHub 格式 sha256:<hex>，剥离前缀；限定 AFA.exe asset，避免多 asset 时命中其他文件）
                    expectedHash := ""
                    if (RegExMatch(resp.body, '"name"\s*:\s*"AFA\.exe".*?"digest"\s*:\s*"sha256:([0-9a-fA-F]{64})"', &hashMatch))
                        expectedHash := hashMatch[1]

                    VersionChecker._Log("解析结果（正式版） - 远程版本: " remoteVersion)
                    VersionChecker._Log("解析结果（正式版） - 下载地址: " downloadUrl)

                    if (remoteVersion = "" || downloadUrl = "") {
                        VersionChecker._Log("无法解析版本信息")
                        return {status: "check_failed", localVersion: localVersion, remoteVersion: "", downloadUrl: "", message: I18n.T("无法解析版本信息")}
                    }

                    this._SaveGithubCheckCache(cacheFile, resp.etag, remoteVersion, downloadUrl, expectedHash)
                } else {
                    ; 测试版：/releases 返回数组，解析所有发布并找到最高版本
                    releases := VersionUtils.ParseReleasesArray(resp.body)
                    nextPageUrl := this._GetNextPageLink(resp.headers)
                    pageCount := 1
                    Loop {
                        if (nextPageUrl = "")
                            break
                        pageCount += 1
                        if (pageCount > 100) {
                            VersionChecker._Log("GitHub releases 分页超过上限")
                            return {status: "check_failed", localVersion: localVersion, remoteVersion: "", downloadUrl: "", message: I18n.T("无法解析版本信息")}
                        }
                        pageResp := this._RequestGithubReleasesPage(nextPageUrl, gitHubToken)
                        if (!pageResp.ok) {
                            VersionChecker._Log("GitHub releases 分页请求失败: " pageResp.statusCode)
                            return {status: "check_failed", localVersion: localVersion, remoteVersion: "", downloadUrl: "", message: I18n.T("无法解析版本信息")}
                        }
                        pageReleases := VersionUtils.ParseReleasesArray(pageResp.body)
                        if (pageReleases.Length = 0) {
                            VersionChecker._Log("GitHub releases 分页内容为空")
                            return {status: "check_failed", localVersion: localVersion, remoteVersion: "", downloadUrl: "", message: I18n.T("无法解析版本信息")}
                        }
                        for release in pageReleases
                            releases.Push(release)
                        nextPageUrl := this._GetNextPageLink(pageResp.headers)
                    }
                    VersionChecker._Log("解析到 " releases.Length " 个发布版本")

                    if (releases.Length = 0) {
                        VersionChecker._Log("无法解析版本信息")
                        return {status: "check_failed", localVersion: localVersion, remoteVersion: "", downloadUrl: "", message: I18n.T("无法解析版本信息")}
                    }

                    ; 找出SemVer最高的版本（包含正式版和预发布版）
                    bestIndex := 1
                    Loop releases.Length - 1 {
                        idx := A_Index + 1
                        if (VersionUtils.CompareVersions(releases[bestIndex].tag_name, releases[idx].tag_name) < 0)
                            bestIndex := idx
                    }
                    bestRelease := releases[bestIndex]

                    remoteVersion := bestRelease.tag_name
                    downloadUrl := bestRelease.downloadUrl
                    expectedHash := bestRelease.HasProp("expectedHash") ? bestRelease.expectedHash : ""
                    VersionChecker._Log("解析结果（测试版） - 最高远程版本: " remoteVersion)
                    VersionChecker._Log("解析结果（测试版） - 下载地址: " downloadUrl)

                    if (remoteVersion = "" || downloadUrl = "") {
                        VersionChecker._Log("无法解析版本信息")
                        return {status: "check_failed", localVersion: localVersion, remoteVersion: "", downloadUrl: "", message: I18n.T("无法解析版本信息")}
                    }

                    this._SaveGithubCheckCache(cacheFile, resp.etag, remoteVersion, downloadUrl, expectedHash)
                    prefetchedReleases := releases
                }
            } else {
                VersionChecker._Log("服务器返回非200状态码: " resp.statusCode)
                return {status: "check_failed", localVersion: localVersion, remoteVersion: "", downloadUrl: "", message: I18n.T("服务器返回错误: {1} {2}", resp.statusCode, resp.statusText)}
            }

            ; 比较版本
            compareResult := VersionUtils.CompareVersions(localVersion, remoteVersion)
            VersionChecker._Log("版本比较结果: " compareResult " (-1=需更新, 0=相同, 1=本地更新)")

            if (compareResult < 0) {
                VersionChecker._Log("发现新版本: " remoteVersion)
                Logger.Info("VersionChecker", "发现新版本：" remoteVersion)
                result := {status: "update_available", localVersion: localVersion, remoteVersion: remoteVersion, downloadUrl: downloadUrl, expectedHash: expectedHash, source: this.SourceGithub}
                if (prefetchedReleases.Length > 0)
                    result.prefetchedReleases := prefetchedReleases
                return result
            } else {
                VersionChecker._Log("已是最新版本")
                Logger.Info("VersionChecker", "已是最新版本")
                return {status: "up_to_date", localVersion: localVersion, remoteVersion: remoteVersion, downloadUrl: ""}
            }
        } catch as err {
            errorInfo := VersionChecker._ParseErrorInfo(err)
            VersionChecker._Log("========== VERSION_CHECK_ERROR ==========")
            VersionChecker._Log("Timestamp: " VersionChecker._Timestamp())
            VersionChecker._Log("ErrorCode: " errorInfo.code)
            VersionChecker._Log("ErrorDesc: " errorInfo.desc)
            VersionChecker._Log("ErrorMessage: " err.Message)

            userMessage := errorInfo.desc
            if (errorInfo.code = "0x80072EE2")
                userMessage := I18n.T("网络请求超时，请检查网络连接后重试。`n`n如果问题持续存在，请尝试配置GitHub Token。")

            return {status: "check_failed", localVersion: localVersion, remoteVersion: "", downloadUrl: "", message: userMessage, errorDetail: "[" errorInfo.code "] " err.Message}
        }
    }

    ; 内部：从国内源（COS+CDN）检查更新
    ; 返回格式与 CheckGithub 一致
    ; 正式版：仅查 /stable；测试版：查 /beta + /stable 取最高版本（与 GitHub 行为对齐）
    static CheckDomestic(localVersion, committed) {
        updateChannel := committed.GetImportant("UpdateChannel")
        isStable := (updateChannel == "1")

        VersionChecker._Log("========== 国内源版本检查 ==========")
        VersionChecker._Log("更新渠道: " (isStable ? "正式版" : "测试版"))
        VersionChecker._Log("本地版本: " localVersion)

        if (localVersion = "") {
            return {status: "check_failed", localVersion: localVersion, remoteVersion: "", downloadUrl: "", message: I18n.T("无法获取本地版本号")}
        }

        ; 正式版：只查 stable
        if (isStable) {
            return this._CheckDomesticChannel(localVersion, "/stable")
        }

        ; 测试版：查 beta 和 stable，取版本号更高者
        betaResult := this._CheckDomesticChannel(localVersion, "/beta")
        stableResult := this._CheckDomesticChannel(localVersion, "/stable")

        ; 两个都失败
        betaFailed := (betaResult.status = "check_failed")
        stableFailed := (stableResult.status = "check_failed")

        if (betaFailed && stableFailed) {
            ; 返回最后一次的错误（优先保留 beta 的错误信息）
            return betaResult
        }

        ; 仅 beta 成功
        if (stableFailed) {
            return betaResult
        }

        ; 仅 stable 成功
        if (betaFailed) {
            return stableResult
        }

        ; 两个都成功 → 取版本号更高者
        if (VersionUtils.CompareVersions(betaResult.remoteVersion, stableResult.remoteVersion) >= 0) {
            VersionChecker._Log("测试版渠道: beta=" betaResult.remoteVersion " >= stable=" stableResult.remoteVersion "，使用 beta")
            return betaResult
        } else {
            VersionChecker._Log("测试版渠道: stable=" stableResult.remoteVersion " > beta=" betaResult.remoteVersion "，使用 stable")
            return stableResult
        }
    }

    ; 内部：从国内源指定渠道读取轻量清单；清单缺失或无效时回退旧版 version.json
    static _CheckDomesticChannel(localVersion, channelPath) {
        latestUrl := this.CdnBaseUrl channelPath "/latest.json"
        latest := this._RequestDomesticJson(latestUrl, localVersion)

        if (latest.ok) {
            remoteVersion := VersionUtils.ExtractJsonValue(latest.body, "version")
            downloadUrl := VersionUtils.ExtractJsonValue(latest.body, "downloadUrl")
            expectedHash := VersionUtils.ExtractJsonValue(latest.body, "sha256")
            if (StrLen(remoteVersion) > 0 && StrLen(downloadUrl) > 0 && this._IsValidSha256(expectedHash))
                return this._BuildDomesticCheckResult(localVersion, remoteVersion, downloadUrl, expectedHash)
            VersionChecker._Log("新版清单无效或 sha256 格式错误，回退读取旧版 version.json")
        } else if (!latest.gotResponse) {
            return {status: "check_failed", localVersion: localVersion, remoteVersion: "", downloadUrl: "", message: latest.message}
        } else {
            VersionChecker._Log("新版清单返回非200状态码: " latest.statusCode "，回退读取旧版 version.json")
        }

        legacyUrl := this.CdnBaseUrl channelPath "/version.json"
        legacy := this._RequestDomesticJson(legacyUrl, localVersion)
        if (!legacy.ok) {
            if (!legacy.gotResponse)
                return {status: "check_failed", localVersion: localVersion, remoteVersion: "", downloadUrl: "", message: legacy.message}
            VersionChecker._Log("国内源返回非200状态码: " legacy.statusCode)
            return {status: "check_failed", localVersion: localVersion, remoteVersion: "", downloadUrl: "", message: I18n.T("国内源返回错误: {1}", legacy.statusCode)}
        }

        remoteVersion := VersionUtils.ExtractJsonValue(legacy.body, "version")
        downloadUrl := VersionUtils.ExtractJsonValue(legacy.body, "downloadUrl")
        expectedHash := VersionUtils.ExtractJsonValue(legacy.body, "sha256")
        if (StrLen(remoteVersion) = 0 || StrLen(downloadUrl) = 0) {
            VersionChecker._Log("无法解析国内源 version.json")
            return {status: "check_failed", localVersion: localVersion, remoteVersion: "", downloadUrl: "", message: I18n.T("无法解析版本信息")}
        }

        releases := VersionUtils.ParseReleasesArray(legacy.body)
        result := this._BuildDomesticCheckResult(localVersion, remoteVersion, downloadUrl, expectedHash)
        if (result.status = "update_available" && releases.Length > 0)
            result.prefetchedReleases := releases
        return result
    }

    ; 内部：请求国内源 JSON，返回结构化结果（不包含版本语义）
    static _RequestDomesticJson(url, localVersion) {
        headersMap := Map(
            "Accept", "application/json",
            "User-Agent", "ArknightsFrameAssistant/" localVersion
        )
        VersionChecker._Log("URL: " url)
        VersionChecker._LogRequest("DOMESTIC_CHECK_REQUEST", url, "GET", headersMap)

        result := {ok: false, gotResponse: false, statusCode: 0, body: "", message: ""}

        try {
            req := VersionChecker._CreateHttpRequest(url, "", "application/json")
            if (req.error != "") {
                VersionChecker._Log("国内源HTTP请求创建失败: " req.error)
                result.message := I18n.T("网络错误: {1}", req.error)
                return result
            }

            req.http.Send()
            checkStart := A_TickCount
            Loop {
                Sleep(50)
                if (req.http.readyState >= 4)
                    break
                if (A_TickCount - checkStart > this.TimeoutMs) {
                    try req.http.Abort()
                    VersionChecker._Log("国内源版本检查超时")
                    result.message := I18n.T("请求超时，请检查网络连接")
                    return result
                }
            }

            resp := VersionChecker._GetResponseInfo(req.http)
            VersionChecker._LogResponse("DOMESTIC_CHECK_RESPONSE", resp.statusCode, resp.statusText, resp.headers, resp.body)
            result.gotResponse := true
            result.statusCode := resp.statusCode
            result.body := resp.body

            if (resp.statusCode = 200) {
                result.ok := true
            } else {
                result.message := I18n.T("国内源返回错误: {1}", resp.statusCode)
            }
            return result
        } catch as err {
            errorInfo := VersionChecker._ParseErrorInfo(err)
            VersionChecker._Log("国内源检查异常: " errorInfo.desc)
            result.message := I18n.T("国内源检查失败: {1}", errorInfo.desc)
            return result
        }
    }

    ; 内部：用已解析的远程版本信息完成比较
    static _BuildDomesticCheckResult(localVersion, remoteVersion, downloadUrl, expectedHash) {
        VersionChecker._Log("解析结果 - 远程版本: " remoteVersion)
        VersionChecker._Log("解析结果 - 下载地址: " downloadUrl)

        if (StrLen(remoteVersion) = 0 || StrLen(downloadUrl) = 0) {
            VersionChecker._Log("无法解析国内源 version.json")
            return {status: "check_failed", localVersion: localVersion, remoteVersion: "", downloadUrl: "", message: I18n.T("无法解析版本信息")}
        }

        compareResult := VersionUtils.CompareVersions(localVersion, remoteVersion)
        VersionChecker._Log("版本比较结果: " compareResult)

        if (compareResult < 0) {
            VersionChecker._Log("国内源发现新版本: " remoteVersion)
            Logger.Info("VersionChecker", "国内源发现新版本：" remoteVersion)
            return {status: "update_available", localVersion: localVersion, remoteVersion: remoteVersion, downloadUrl: downloadUrl, expectedHash: expectedHash, source: this.SourceDomestic}
        } else {
            VersionChecker._Log("已是最新版本（国内源）")
            Logger.Info("VersionChecker", "已是最新版本（国内源）")
            return {status: "up_to_date", localVersion: localVersion, remoteVersion: remoteVersion, downloadUrl: ""}
        }
    }

    ; 内部：按更新源获取完整更新日志；来源由 ChangelogChecker 按需调用
    static FetchChangelog(source, committed) {
        if (source = this.SourceGithub) {
            gitHubToken := ""
            if (committed.GetImportant("UseGitHubToken") == 1)
                gitHubToken := committed.GetImportant("GitHubToken")
            return this._FetchAllReleases(gitHubToken)
        }
        if (source = this.SourceDomestic)
            return this._FetchDomesticChangelog()
        return []
    }

    ; 内部：GitHub /releases 全量（含正文），仅在需要日志时请求
    static _FetchAllReleases(token := "") {
        releases := []
        url := this.ApiUrl
        pageCount := 0
        Loop {
            pageCount += 1
            if (pageCount > 100) {
                VersionChecker._Log("GitHub releases 分页超过上限")
                return []
            }

            resp := this._RequestGithubReleasesPage(url, token)
            if (!resp.ok)
                return []

            pageReleases := VersionUtils.ParseReleasesArray(resp.body)
            if (pageCount > 1 && pageReleases.Length = 0)
                return []
            for release in pageReleases
                releases.Push(release)

            url := this._GetNextPageLink(resp.headers)
            if (url = "")
                break
        }
        return releases
    }

    ; 内部：请求 GitHub releases 的某一页
    static _RequestGithubReleasesPage(url, token := "") {
        try {
            req := VersionChecker._CreateHttpRequest(url, token)
            if (req.error != "") {
                VersionChecker._Log("GitHub releases 请求创建失败: " req.error)
                return {ok: false, statusCode: 0, statusText: "", headers: "", body: ""}
            }

            req.http.Send()
            start := A_TickCount
            Loop {
                Sleep(50)
                if (req.http.readyState >= 4)
                    break
                if (A_TickCount - start > this.TimeoutMs) {
                    try req.http.Abort()
                    VersionChecker._Log("GitHub releases 请求超时")
                    return {ok: false, statusCode: 0, statusText: "", headers: "", body: ""}
                }
            }

            resp := VersionChecker._GetResponseInfo(req.http)
            VersionChecker._LogResponse("GITHUB_RELEASES_RESPONSE", resp.statusCode, resp.statusText, resp.headers, resp.body)
            resp.ok := (resp.statusCode = 200)
            return resp
        } catch as err {
            VersionChecker._Log("GitHub releases 请求异常: " err.Message)
            return {ok: false, statusCode: 0, statusText: "", headers: "", body: ""}
        }
    }

    ; 内部：从 GitHub 的 Link 响应头读取下一页地址
    static _GetNextPageLink(headers) {
        if RegExMatch(headers, 'i)<([^>]+)>\s*;\s*rel="next"', &nextMatch)
            return nextMatch[1]
        return ""
    }

    ; 内部：国内源共享日志文件
    static _FetchDomesticChangelog() {
        url := this.CdnBaseUrl "/changelog.json"
        VersionChecker._Log("国内源日志 URL: " url)
        try {
            req := VersionChecker._CreateHttpRequest(url, "", "application/json")
            if (req.error != "") {
                VersionChecker._Log("国内源日志HTTP请求创建失败: " req.error)
                return []
            }

            req.http.Send()
            start := A_TickCount
            Loop {
                Sleep(50)
                if (req.http.readyState >= 4)
                    break
                if (A_TickCount - start > this.TimeoutMs) {
                    try req.http.Abort()
                    VersionChecker._Log("国内源日志请求超时")
                    return []
                }
            }

            resp := VersionChecker._GetResponseInfo(req.http)
            VersionChecker._LogResponse("DOMESTIC_CHANGELOG_RESPONSE", resp.statusCode, resp.statusText, resp.headers, resp.body)
            if (resp.statusCode != 200) {
                VersionChecker._Log("国内源日志返回非200状态码: " resp.statusCode)
                return []
            }

            return VersionUtils.ParseReleasesArray(resp.body)
        } catch as err {
            VersionChecker._Log("国内源日志获取异常: " err.Message)
            return []
        }
    }

    ; 内部：读取 GitHub 条件请求缓存
    static _LoadGithubCheckCache(cacheFile) {
        if (StrLen(cacheFile) = 0 || !FileExist(cacheFile))
            return ""
        try {
            content := FileRead(cacheFile, "UTF-8")
            etag := this._ExtractJsonStringField(content, "etag")
            remoteVersion := this._ExtractJsonStringField(content, "version")
            downloadUrl := this._ExtractJsonStringField(content, "downloadUrl")
            expectedHash := this._ExtractJsonStringField(content, "expectedHash")
            if (StrLen(etag) = 0 || StrLen(remoteVersion) = 0 || StrLen(downloadUrl) = 0)
                return ""
            return {etag: etag, remoteVersion: remoteVersion, downloadUrl: downloadUrl, expectedHash: expectedHash}
        } catch {
            return ""
        }
    }

    ; 内部：保存 GitHub 条件请求缓存
    static _SaveGithubCheckCache(cacheFile, etag, remoteVersion, downloadUrl, expectedHash) {
        if (StrLen(cacheFile) = 0 || StrLen(etag) = 0)
            return
        try {
            SplitPath(cacheFile, , &cacheDir)
            if (!DirExist(cacheDir))
                DirCreate(cacheDir)

            json := '{"etag":"' VersionUtils.EscapeJsonString(etag) '","version":"' VersionUtils.EscapeJsonString(remoteVersion) '","downloadUrl":"' VersionUtils.EscapeJsonString(downloadUrl) '","expectedHash":"' VersionUtils.EscapeJsonString(expectedHash) '"}'

            if (FileExist(cacheFile))
                FileDelete(cacheFile)
            FileAppend(json, cacheFile, "UTF-8")
        } catch as err {
            Logger.Warn("VersionChecker", "保存 GitHub 条件请求缓存失败：" err.Message)
        }
    }

    ; 内部：从缓存 JSON 里读取可含转义字符的字符串字段
    static _ExtractJsonStringField(json, key) {
        q := Chr(34)
        escapedKey := VersionUtils.EscapeRegex(key)
        pattern := q escapedKey q "\s*:\s*" q
        if (!RegExMatch(json, pattern, &match))
            return ""
        quotePos := match.Pos[0] + StrLen(match[0]) - 1
        return VersionUtils.UnescapeJsonString(VersionUtils.ExtractJsonStringValue(json, quotePos))
    }

    ; 内部：轻量清单的 SHA-256 必须是 64 位十六进制
    static _IsValidSha256(value) {
        return RegExMatch(value, "^[0-9a-fA-F]{64}$") > 0
    }
}
