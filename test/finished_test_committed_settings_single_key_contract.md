# 测试清单：单键写入行为与界面反馈

> 对应更改：工单 08。后台单键写入继续经设置协调边界集中处理并保持原有设置键与取值行为；自动开局开关由设置协调边界按已提交值取反并返回结构化结果，托盘与公告失败提示留在界面层。

## 测试环境

| 项目 | 信息 |
|------|------|
| AFA 版本 | `v2.3.5`（当前分支源码运行） |
| AutoHotkey 版本 | `v2.0.26` |
| Windows 版本 | `Windows 11 26H2（build 26300.9974）` |
| 测试日期 | `2026-12-16` |

## 测试前准备

- [x] 完整退出 AFA，备份 `%AppData%\ArknightsFrameAssistant\PC`（至少含 `Settings.ini`、`CustomHotkeys.json`、`changelog.json` 与更新缓存）；测试结束后还原。
- [x] 以管理员权限源码运行当前分支，能够查看 `%AppData%\ArknightsFrameAssistant\PC\logs\afa-*.log` 或实时调试日志控制台。
- [x] 准备基线并保存、完全退出再启动：`AutoBeginPause=0`、`AutoBeginSpeed=0`、`AutoStartWithGame=0`，`GamePath` 为一条已保存的有效国服路径，并给「自动暂停开关」「自动二倍速开关」各绑定一个互不冲突的临时热键。
- [x] 实现侧已通过静态门禁（无需手工重复）：`python -X utf8 tools/layer_check.py --baseline KNOWN_VIOLATIONS`、`tools/event_contract_check.py`、`tools/config_read_check.py`、`tools/test_config_read_check.py`（12 项）、`tools/i18n_check.py`。

---

## 单元测试

本次未新增或改动独立控件、配置项。按已确认的范围决定，单键写入不设额外的设置键白名单或取值校验，因此没有边界输入单测；以下为正常流程与写入失败的回归验证。

---

## 集成测试

### 流程 1：自动开局热键仍按已提交值取反并同步界面（含失败）

> 涉及模块：`hotkey_actions.ahk`、`settings_service.ahk`、`committed_settings.ahk`、`gui.ahk`

- [x] **前置**：已提交 `AutoBeginPause=0`、`AutoBeginSpeed=0`；已绑定两个切换热键；打开设置并停留在「特殊操作」页；记录 `AutoOpenSettings` 的已提交值。
- [x] **操作**：在窗口中勾选「启用开局自动暂停」（草稿变为 `1`，不保存），再把「其他设置」中的「启动时打开设置窗口」改反（同样不保存）。回到游戏前台按一次自动暂停切换热键。
- [x] **预期**：`Settings.ini` 的 `AutoBeginPause=1`、`AutoOpenSettings` 不变；托盘提示「已开启开局自动暂停」；窗口复选框仍为勾选；「启动时打开设置窗口」的未保存草稿保留。
- [x] **操作**：再按一次自动暂停切换热键；再对「自动二倍速」切换热键重复一次开、关切换（可先在草稿取消/勾选它，制造相反草稿）。
- [x] **预期**：每次都按当前**已提交值**取反（0→1→0），不是按草稿取反；托盘分别出现对应的「已开启/已关闭开局自动暂停」「已开启/已关闭开局自动二倍速」；该字段控件与磁盘同步，其他未保存字段仍保留。点击「取消」后草稿丢弃、窗口值回到磁盘值。
- [x] **操作（写入失败）**：已提交 `AutoBeginPause=0`，用独立 PowerShell 锁住 `Settings.ini`：`$h = [IO.File]::Open("$env:APPDATA\ArknightsFrameAssistant\PC\Settings.ini",'Open','ReadWrite','None')`；按一次自动暂停切换热键。
- [x] **预期**：不出现「已开启开局自动暂停」托盘提示；日志有 WARN「单键设置写入失败：配置文件写入失败…」；`Settings.ini` 与已提交值仍为 `0`，复选框仍未勾选。解锁后再按一次：写入 `1`（证明失败没有把已提交基准改成 1→会误写 0），托盘正常提示。
### 流程 2：忽略更新与自动清除忽略记录仍可用并区分写入失败

> 涉及模块：`updater_manager.ahk`、`settings_service.ahk`、`committed_settings.ahk`、`gui.ahk`

- [x] **前置（可用的新版本）**：存在高于当前版本的可用更新。打开设置并保留一个无关草稿，点击「手动检查更新」，在新版本提示中点击「忽略此版本」。
- [x] **预期**：仍弹出既有「已忽略」提示；`Settings.ini` 的 `LastDismissedVersion` 等于该远程版本标签，已提交配置同步更新，无关草稿未被提交；下一次自动检查不再提示该版本，手动检查仍可看到。
- [x] **操作（忽略时写入失败）**：保持有可用更新，锁住 `Settings.ini` 后再次点击「忽略此版本」。
- [x] **预期**：仍弹出既有警告「已关闭本次更新提示，但忽略状态未能写入配置…」；日志有写入失败 WARN；磁盘、已提交的 `LastDismissedVersion`、其他设置与草稿均未改变。解锁。
- [x] **前置（已是最新）**：退出 AFA，把 `Settings.ini` 的 `LastDismissedVersion` 设为一个有效的旧忽略值（如 `v0.0.0-test`），保持 `AutoUpdate=1`，启动并打开设置，保留一个无关草稿，点击「手动检查更新」等待「已是最新」结果。
- [x] **预期**：`Settings.ini` 的 `LastDismissedVersion` 被清空，日志无失败；无关草稿仍保留，其他配置未变。
- [x] **操作（清除时写入失败）**：再次设置非空 `LastDismissedVersion` 并重启；锁住 `Settings.ini` 后触发一次已是最新的检查，确认提示后解锁。
- [x] **预期**：仍弹出既有「当前版本已是最新，但忽略版本记录未能清除…」警告；磁盘值保持非空，已提交快照未变。

### 流程 3：关闭更新公告的忽略写入仍生效，失败提示由公告界面显示

> 涉及模块：`changelog_ui.ahk`、`settings_service.ahk`、`committed_settings.ahk`

- [x] **前置**：退出 AFA，备份后使 `changelog.json` 可生成公告且 `DismissedChangelogVersion` 不等于当前版本；启动后出现公告窗口，记下当前 `Settings.ini` 的 `DismissedChangelogVersion`。
- [x] **操作**：只关闭公告且**不**勾选「直到下次更新前不再弹出」。
- [x] **预期**：`DismissedChangelogVersion` 不变，无警告；下次启动仍会显示公告。
- [x] **操作**：再次显示公告后勾选「直到下次更新前不再弹出」并点「确定」。
- [x] **预期**：公告关闭并成功写入当前版本（日志无失败）；`Settings.ini` 与已提交配置的 `DismissedChangelogVersion` 均为当前版本；重启不再显示当前版本公告，其他设置不变。
- [x] **操作（写入失败）**：恢复一个不等于当前版本的 `DismissedChangelogVersion` 并重启；用 PowerShell 锁住 `Settings.ini`，在公告中勾选不再弹出并点「确定」，看到提示后解锁。
- [x] **预期**：公告仍关闭，但由公告界面弹出既有警告「更新公告已关闭，但忽略状态未能保存…」；日志有 WARN；磁盘与已提交值仍为旧版本，解锁后重启公告会再次出现；其他设置未变。

### 流程 4：游戏路径识别、失效路径清理与草稿保护

> 涉及模块：`game_launcher.ahk`、`settings_service.ahk`、`server_profile.ahk`、`gui.ahk`

- [x] **前置**：`AutoStartWithGame=0`，至少有一个真实有效区服路径可被识别；打开设置并保留一个无关草稿（例如改反「启动时打开设置窗口」）；记录 `Settings.ini` 中所有 `GamePath*`。
- [x] **操作**：点击「识别游戏路径」。
- [x] **预期**：日志出现识别到的区服路径（无失败 WARN）；对应 `GamePath<Id>` 写入磁盘并成为已提交值；「已识别区服路径」总览刷新；无关草稿未被提交、仍保留。
- [x] **操作（失效路径清理）**：在 AFA 运行时把某个已保存的区服 `Arknights.exe` 改名或删除（保留其它可识别路径），再次点击「识别游戏路径」。
- [x] **预期**：该失效 `GamePath<Id>` 经单键写入被清空，磁盘与已提交值一致；总览中该条消失；日志出现已清除记录与识别结果；无关草稿仍保留。
- [x] **操作（失败不改草稿）**：把已提交 `GamePath` 设为空（可先保存），打开设置并在「随AFA启动游戏路径」输入框输入一个用户想填的路径（**不保存**）；启动游戏（或保留已安装路径），用 PowerShell 锁住 `Settings.ini` 后点击「识别游戏路径」。
- [x] **预期**：日志有「保存识别到的游戏路径失败…」WARN，没有对应的成功识别日志；输入框仍保留用户输入的路径（不会因失败的 `GamePathDetected.path=""` 被清空或写入工作草稿）；其他草稿字段、磁盘与已提交值不变。解锁并点击「取消」丢弃草稿。
---

## 回归测试

- [x] 自动暂停/二倍速切换热键、托盘开启/关闭提示、设置窗口复选框同步与未保存脏状态保持原样；热键仍不读取窗口草稿。对照 `test/finished_test_committed_settings_auto_begin.md`。
- [x] 忽略更新版本、已是最新时清除忽略记录、关闭公告忽略当前版本及失败提示保持原样；对照 `test/finished_test_committed_settings_updates_paths_gamekeys.md` 的流程 3。
- [x] 游戏路径识别、多区服路径写入、失效路径清理、路径总览刷新及旧版通用 `GamePath`/未知区服路径回退保持可达；对照同清单流程 4 与 `test/finished_test_committed_settings_runtime_closeout.md`。
- [x] 写入失败（锁 `Settings.ini`）后磁盘、已提交快照、其他窗口草稿和下一次合法操作均不受污染；成功写入只提交指定键，不带入无关草稿。
- [x] 配置文件格式、默认值、语言文案结构与既有保存/应用/取消/重置流程未回归；`Settings.ini` 无多余键，`CustomHotkeys.json` 不被单键写入触碰。

---

## 测试结果

- [x] 全部通过
- [ ] 存在问题（详见下方问题反馈）

## 问题反馈

### 问题1：[问题描述]
- [ ] 已解决

### 问题2：[问题描述]
- [ ] 已解决
