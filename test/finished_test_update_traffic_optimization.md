# 测试清单：`update_traffic_optimization`

> 对应更改：更新检查改为轻量版本清单 + 按需更新日志；发布端新增 `latest.json` / 共享 `changelog.json`，客户端按 `remoteVersion` 缓存日志、GitHub 使用 ETag 缓存，并在新清单缺失时回退旧 `version.json`。

## 测试环境

| 项目 | 信息 |
|------|------|
| AFA 版本 | `v2.3.5` |
| AutoHotkey 版本 | `2.0.35` |
| Windows 版本 | `Windows 11（10.0.26300.0）` |
| 测试日期 | `2026-12-26` |

> 测试前请备份 `%AppData%\ArknightsFrameAssistant\PC\` 下的 `changelog.json`、`version_cache.json`、`github_releases_cache.json`；测试会改写或删除这些缓存。涉及“有新版本”“日志获取失败”的用例需要一个高于当前版本的测试数据（测试 CDN 或测试渠道/测试版本）；没有测试环境时可将对应项标记为跳过。

---

## 单元测试

### 功能点：发布端新文件

- [x] **操作**：发布端同步后，在浏览器打开 `https://release.arknightsframeassistant.com/stable/latest.json` 和 `https://release.arknightsframeassistant.com/beta/latest.json`
- [x] **预期**：均返回 200，只含 `version`、`downloadUrl`、`sha256`、`date` 四个字段；`sha256` 为 64 位十六进制；单个体积约 200 B，不再包含 `releases` 或 `body`
- [x] **操作**：打开 `https://release.arknightsframeassistant.com/changelog.json`
- [x] **预期**：只含 `versions` 数组；每条只有 `tag_name`、`date`、`body`；版本条目数与旧 `version.json` 的 `releases` 数一致（当前数据为 63 条）
- [x] **操作**：打开旧的 `https://release.arknightsframeassistant.com/stable/version.json` 与 `beta/version.json`
- [x] **预期**：仍保留旧结构（含 `version`、`downloadUrl`、`sha256`、`body`、`releases`），旧客户端仍可使用；跨频道同步后两个文件的 `sha256` 都不是空串

### 功能点：本地缓存格式

- [x] **操作**：完成下面任一“按需获取日志”场景后，打开 `%AppData%\ArknightsFrameAssistant\PC\changelog.json`
- [x] **预期**：`versions` 中每条只有 `tag_name`、`date`、`body`，没有下载地址等字段
- [x] **操作**：完成 GitHub 源检查后，查看同目录的 `version_cache.json` 与 `github_releases_cache.json`
- [x] **预期**：正式版、测试版各自生成缓存，包含 `etag`、`version`、`downloadUrl`、`expectedHash`；不再使用旧的 `latestVersion` 结构

---

## 集成测试

### 流程：国内源已是最新时只读轻量清单

> 涉及模块：`version_checker`、`release_repository`、`updater_manager`

- [x] **前置**：更新源为国内源、渠道为正式版，当前版本等于 CDN 最新版本；开启自动检查；记录 `changelog.json` 的修改时间
- [x] **操作**：启动 AFA，等待自动检查完成，再点一次“手动检查更新”
- [x] **预期**：两次都提示已是最新、不弹更新窗；日志中的 URL 是 `/stable/latest.json`，`DOMESTIC_CHECK_RESPONSE` 的 `Response body length` 约为 200 而不是约 57,000；没有 `/stable/version.json` 请求，没有 `DOMESTIC_CHANGELOG_RESPONSE`，没有“按需获取更新日志”记录，`changelog.json` 修改时间不变

### 流程：测试版检查两份轻量清单

> 涉及模块：`release_repository`、`version_checker`

- [x] **前置**：渠道为测试版、更新源为国内源、没有可用更新
- [x] **操作**：点“手动检查更新”
- [x] **预期**：日志中依次出现 `/beta/latest.json` 与 `/stable/latest.json` 的响应，`Response body length` 均为百字节级；没有请求旧 `version.json`，没有日志文件下载记录，仍能按版本号更高者判断渠道

### 流程：有新版本且缓存未覆盖时按需获取日志

> 涉及模块：`updater_manager`、`changelog_checker`、`release_repository`、`updater_ui`

- [x] **前置**：测试 CDN/测试渠道存在高于当前版本的版本；删除本地 `changelog.json`；更新源为国内源
- [x] **操作**：点“手动检查更新”，观察更新弹窗和日志
- [x] **预期**：检查先只请求轻量清单；确认有新版本后日志出现一次“按需获取更新日志，来源=domestic”，随后出现一次 `DOMESTIC_CHANGELOG_RESPONSE`；更新弹窗的只读文本框显示高于本地版本的更新内容；`changelog.json` 重新生成并包含该远程版本
- [x] **操作**：点“否”关闭弹窗；再次点“手动检查更新”
- [x] **预期**：更新弹窗仍显示相同日志，但不再出现新的“按需获取更新日志”或 `DOMESTIC_CHANGELOG_RESPONSE`，`changelog.json` 修改时间不变
- [x] **操作**：在弹窗点“忽略此版本”；确认自动检查开启，重启 AFA（必要时把 `DismissedChangelogVersion` 设为当前值以排除公告窗干扰）
- [x] **预期**：启动自动检查不弹“发现新版本”，也没有新的按需日志获取记录；手动检查仍能弹出更新窗并使用已缓存日志

### 流程：首次安装或缓存缺失时启动不自动拉公告

> 涉及模块：`changelog_checker`、`gui`、`changelog_ui`

- [x] **前置**：当前已是最新版本；关闭 AFA；删除 `changelog.json`；确认 `DismissedChangelogVersion` 不等于当前版本；保持自动检查开启
- [x] **操作**：启动 AFA
- [x] **预期**：不自动弹“更新公告”窗；没有“按需获取更新日志”/`DOMESTIC_CHANGELOG_RESPONSE` 记录；自动检查仍只请求轻量清单
- [x] **操作**：在设置页关于页点击“更新公告”
- [x] **预期**：此时才出现一次按需获取日志；随后弹出公告窗并显示完整历史内容；`changelog.json` 被重新创建
- [x] **操作**：不勾选“直到下次更新前不再弹出”，关闭公告窗后重启 AFA
- [x] **预期**：启动时直接用缓存弹出公告窗，不再发起日志请求
- [x] **操作**：关闭公告窗时勾选“直到下次更新前不再弹出”，再次重启
- [x] **预期**：不再自动弹公告窗（既有忽略逻辑不变）
- [x] **异常**：删除 `changelog.json` 并断开网络后点“更新公告” → **预期**：提示“暂无更新公告，请先连接网络检查更新。”，AFA 不报错、不弹空公告窗

### 流程：新清单缺失或无效时回退旧 version.json

> 涉及模块：`release_repository`、`changelog_checker`

- [x] **前置**：测试 CDN 存在旧 `version.json`、但 `/stable/latest.json` 返回 404（或内容缺字段/sha256 不是 64 位十六进制）
- [x] **操作**：用国内源点“手动检查更新”
- [x] **预期**：日志出现“新版清单返回非200状态码: 404，回退读取旧版 version.json”或“新版清单无效或 sha256 格式错误，回退读取旧版 version.json”；版本检查仍正常完成，不会报检查失败
- [x] **预期**：如旧文件中有新版本，更新弹窗仍显示日志，且不需要再单独请求 `/changelog.json`（直接复用回退响应）

### 流程：日志获取失败不影响更新

> 涉及模块：`changelog_checker`、`updater_ui`

- [x] **前置**：新版清单可正常判断存在新版本，但让测试 CDN 的 `/changelog.json` 返回错误或断网；同时使备源也不可用
- [x] **操作**：点“手动检查更新”观察更新弹窗
- [x] **预期**：仍弹出“发现新版本”窗并可点“是”进入下载；没有日志文本框，不弹额外错误框，AFA 不崩溃
- [x] **操作**：恢复日志源后再次检查
- [x] **预期**：重新按需获取一次日志并显示；恢复前的失败没有留下“已覆盖”缓存
- [x] **操作**：如无可用测试源，可标记跳过此项

### 流程：GitHub 正式版 ETag 缓存

> 涉及模块：`release_repository`、`version_checker`

- [x] **前置**：更新源改为 GitHub、渠道为正式版，可正常访问 GitHub API；关闭 AFA，备份并删除 `version_cache.json`
- [x] **操作**：启动后手动检查一次，再检查一次
- [x] **预期**：第一次日志中请求 `/releases/latest`，响应正文约 4,050 B，不出现“按需获取更新日志”和全量 releases 请求（可用网络工具确认）
- [x] **预期**：第二次 `VERSION_CHECK_RESPONSE` 显示 `Status: 304`、`Response body length=0`，仍能正常判定已是最新，且没有日志请求
- [x] **异常**：删除 `version_cache.json` 后下一条请求应重新变为 200 并恢复更新检查

### 流程：GitHub 测试版 ETag 缓存

> 涉及模块：`release_repository`、`version_checker`

- [x] **前置**：渠道改为测试版、更新源为 GitHub；关闭 AFA，备份并删除 `github_releases_cache.json`
- [x] **操作**：启动后手动检查一次，再检查一次
- [x] **预期**：第一次请求 `/releases?per_page=100`，日志显示“解析到 63 个发布版本”（数量以当前数据为准）；检查结果与之前一样取最高 SemVer
- [x] **预期**：第二次 `VERSION_CHECK_RESPONSE` 为 304、正文长度 0，不再全量读取 releases；本地 `changelog.json` 不会因为这次已最新的检查而被改写
- [x] **预期**：如本次检查发现新版本，更新弹窗才使用这次响应中的日志并保存缓存（不重复请求）

---

## 回归测试

### 功能：日志展示与筛选

- [x] 验证：有更新时弹窗只显示高于本地版本的日志；`## YYYY-MM-DD` 标题替换、多语言裁剪、版本降序和分隔线与修改前一致
- [x] 验证：日志为空或获取失败时更新弹窗保持原有的紧凑布局与按钮位置，不出现空白 Edit 区

### 功能：更新提示与忽略逻辑

- [x] 验证：开启“自动检查更新”时启动只检查一次；关闭后启动不自动检查；手动检查始终可用
- [x] 验证：点“忽略此版本”后自动检查不再提示，手动检查仍可提示；版本已是最新时既有的清除忽略记录逻辑仍正常
- [x] 验证：设置页“手动检查更新”按钮在检查中禁用、结束后恢复

### 功能：兼容与既有链路

- [x] 验证：旧 `version.json` 仍有完整字段，旧客户端或无新清单时仍可检查更新
- [x] 验证：有新版且日志正常时点“是”仍能进入下载流程（可只验证到开始下载，不强制完成自替换）
- [x] 验证：本改动未改变 gzip/请求压缩设置、未新增配置项或界面控件

---

## 测试结果

- [x] 全部通过
- [ ] 存在问题（详见下方问题反馈）

## 问题反馈

### 问题1：[问题描述]
- [ ] 已解决

---

## 追加测试

> 对应更改：GitHub releases 按 `Link` 响应头的 `rel="next"` 分页读取，修复超过 100 条 Release 时公告与测试版版本检查被截断的问题。

### 流程：GitHub 公告跨页读取

> 涉及模块：`release_repository`、`changelog_checker`

- [x] **前置**：准备测试用 GitHub API 源（mock 或测试 fork），临时使 `/releases?per_page=50` 第一页返回 50 条且带 `Link: <...&page=2>; rel="next"`，第二页返回剩余版本；删除本地 `changelog.json`
- [x] **操作**：更新源选 GitHub，点“关于 → 更新公告”
- [x] **预期**：日志出现两页的 `GITHUB_RELEASES_RESPONSE`，第二页地址来自 `Link` 头；公告包含两页全部版本，无重复且包含最早的版本
- [x] **异常**：让第二页返回错误或空正文后再点“更新公告” → **预期**：日志显示分页请求失败，不把第一页当成完整结果；如果备源也失败，`changelog.json` 不会被写入残缺列表

### 流程：GitHub 测试版检查跨页取最高 SemVer

> 涉及模块：`release_repository`、`version_checker`

- [x] **前置**：使用上述分页测试源；渠道为测试版、更新源为 GitHub；删除 `github_releases_cache.json`；测试数据的第一页不含全局最高版本，第二页包含更高 SemVer
- [x] **操作**：点“手动检查更新”
- [x] **预期**：日志“解析到 N 个发布版本”的 N 为两页总数；选中的最高 SemVer 来自第二页，更新提示的版本、下载地址与哈希正确
- [x] **异常**：让第二页请求失败 → **预期**：本次检查按现有重试/降级流程处理，不会只用第一页的部分数据判定“已是最新”
- [x] **操作**：第一次成功后再次手动检查，GitHub 返回 304
- [x] **预期**：复用上次跨页聚合出的最高版本结果，不重新逐页读取；日志仍显示 304 和正文长度 0

### 回归：单页返回不受影响

- [x] **前置**：正常 GitHub API（当前 63 条 Release，无下一页）
- [x] **操作**：分别做 GitHub 正式版检查、测试版检查与查看更新公告
- [x] **预期**：没有 `Link rel="next"` 时只请求一页，检查结果、ETag 304 与公告内容均和修改前一致
