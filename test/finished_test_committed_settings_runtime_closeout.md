# 测试清单：运行时读取收口与静态边界

> 对应更改：工单 07。主题初始状态、初始语言、调试控制台、启动收尾检查与诊断导出改为读取 `SettingsService.GetCommitted()` / `CommittedSettings` 的已提交快照；单例提示语言只经配置存储的 `Config.ReadStartupLanguage()` 预读；新增 `tools/config_read_check.py` 阻止普通运行域调用旧配置读取入口，暂时豁免设置窗口组件与设置协调边界。

## 测试环境

| 项目 | 信息 |
|---|---|
| AFA 版本 | `v2.3.5`（当前分支源码运行） |
| AutoHotkey 版本 | `v2.0.26` |
| Windows 版本 | `Windows 11 26H2（build 26300.9974）` |
| 测试日期 | `2026-12-16` |

## 测试前准备

- [x] 完全退出 AFA，备份 `%AppData%\ArknightsFrameAssistant\PC`（至少含 `Settings.ini`、`CustomHotkeys.json` 与需要保留的缓存），测试结束后还原。
- [x] 以管理员权限源码运行当前分支；确认可以查看 `%AppData%\ArknightsFrameAssistant\PC\logs` 下的日志，并准备一个使用后删除的测试 Token（不要把真实 Token 写入清单或反馈）。
- [x] 记录 `Settings.ini` 中 `[Main]` 的 `Language`、`ThemeMode`、`DebugEnabled`、`GitHubTokenProtected`、`GamePath`、`AutoStartWithGame`，以及一组热键绑定和 `ClickDelay` 的当前值，作为已提交基线。
- [x] 实现侧已通过以下静态检查（无需手工重复，仅作为结果记录）：`python -X utf8 tools/test_config_read_check.py`（10 项规则自测）、`python -X utf8 tools/config_read_check.py`、`python -X utf8 tools/layer_check.py --baseline KNOWN_VIOLATIONS`、`python -X utf8 tools/event_contract_check.py`、`python -X utf8 tools/i18n_check.py`。

---

## 单元测试

本次不新增或改动独立控件与配置项，设置窗口控件、配置文件键名与默认值均未变；相关行为由下面的跨模块流程覆盖。

---

## 集成测试

### 流程 1：主题、语言与调试控制台的初始状态及提交生效

> 涉及模块：`main.ahk`、`settings_service.ahk`、`theme.ahk`、`gui.ahk`、`logger.ahk`

- [x] **前置**：完全退出 AFA。备份后把已保存配置设为 `Language=en-US`、`ThemeMode=dark`、`DebugEnabled=1`，保存文件后以管理员权限源码启动 AFA。
- [x] **预期**：界面从一开始就是配置的英文与深色主题（首次显示窗口没有先按默认浅色/中文呈现）；实时调试控制台按已提交 `DebugEnabled=1` 自动打开，日志出现 `[Theme]` 的 `saved=dark`。
- [x] **操作**：退出 AFA，把 `ThemeMode` 改为 `auto`、`Language=auto`、`DebugEnabled=0` 后重新启动；随后打开设置 →「其他设置 → 显示」，把主题选为「浅色」但**不保存**。
- [x] **预期**：启动时界面语言跟随系统、主题按系统自动模式、没有自动打开实时调试控制台；在设置窗口中选「浅色」仍能立即看到主题预览（既有预览行为），但 `Settings.ini` 仍是 `ThemeMode=auto`。
- [x] **操作**：保持设置窗口打开，切到「其他设置 → 日志」，勾选「显示调试日志控制台」但**不点击保存/应用**；回到显示页把语言改为另一种语言（同样不保存）。
- [x] **预期**：控制台不会因草稿勾选而打开；界面语言不会因未保存的下拉选项立即切换；草稿保持未保存状态。
- [x] **操作**：点击「取消」，重新打开设置；确认主题回到已提交的自动模式、语言与控制台勾选回到已提交值，然后退出 AFA。
- [x] **预期**：取消后主题预览结束并显示已提交主题；控制台仍保持取消前状态；重新打开设置时控件值与已提交配置一致，未出现半套设置。

### 流程 2：保存/应用后主题、语言与调试控制台按新快照刷新

> 涉及模块：`settings_service.ahk`、`theme.ahk`、`logger.ahk`、`gui.ahk`

- [x] **前置**：AFA 已加载并显示设置窗口；已提交 `ThemeMode=dark`、`Language=zh-Hans`、`DebugEnabled=0`。记录基线。
- [x] **操作**：在设置中把主题改为「浅色」、语言改为 `en-US`，勾选「显示调试日志控制台」但**不保存**——此时只应看到主题预览变化。
- [x] **预期**：窗口立即预览浅色；调试控制台仍未打开；界面语言仍为中文，`Settings.ini` 三项仍是基线值。
- [x] **操作**：点击「应用设置」并等待成功提示，窗口保持打开。
- [x] **预期**：控制台按新值打开；界面按新语言重建并保持浅色主题；`Settings.ini` 中三项已更新为保存后的规范值；重新切换页签/打开设置控件显示一致，没有回退到旧主题或旧语言。
- [x] **操作**：完全退出并重启 AFA。
- [x] **预期**：启动后的初始主题、初始语言与控制台状态与刚提交的值一致，说明初始状态来自已提交配置而非旧的 INI 直读逻辑。
- [x] **操作**：再把主题改为「深色」、取消勾选控制台，点击「保存并关闭」；再次重启后检查。
- [x] **预期**：窗口关闭且保存成功；重启后直接以深色启动、控制台保持关闭；已提交配置与磁盘值一致。

### 流程 3：单例提示语言在快照建立前只经配置存储预读

> 涉及模块：`main.ahk`、`base/config.ahk`、`base/i18n.ahk`、`message_box.ahk`

- [x] **前置**：完全退出 AFA。备份后把 `Settings.ini` 的 `[Main] Language` 设为 `ja-JP`（或 `en-US`、`ko-KR` 等非当前系统默认语言），启动第一个 AFA 实例并保持运行（无需打开设置窗口）。
- [x] **操作**：再次从源码启动 AFA，观察第二个实例的重复启动提示；记录提示标题与正文语言，然后正常关闭提示。
- [x] **预期**：第二个实例弹出「已有 AFA 实例正在运行」的提示，标题与正文使用配置中指定的语言（`ja-JP` 时为日文），随后该实例退出；第一个实例继续正常运行、设置与界面不受影响。
- [x] **操作**：再次以 `--game-autostart` 参数启动第二个实例（可由计划任务或命令行传入）。
- [x] **预期**：与既有行为一致：检测到已有实例时静默退出，不弹任何提示；第一个实例保持运行。
- [x] **操作**：退出所有 AFA，把 `Language` 恢复为原值并重启 AFA；再重复一次单例冲突启动，确认提示回到原语言。
- [x] **预期**：预读使用当前配置存储中的语言；恢复后提示语言随之恢复，未损坏配置文件、未依赖已建立的内存快照或窗口草稿。

### 流程 4：启动收尾检查（Token 脱敏、热键冲突、自启提示）使用已提交配置

> 涉及模块：`main.ahk`、`settings_service.ahk`、`committed_settings.ahk`、`hotkey_conflict_validator.ahk`、`logger.ahk`、`base/config.ahk`

- [x] **前置**：AFA 完全退出，备份配置。准备一个稍后从配置中清除的测试 Token；先通过设置窗口保存/应用使 Token 进入已提交配置并成功落盘（如为无效 Token，按既有提示选择仍然保存），记录 Token 的原文以便在日志中搜索。
- [x] **操作**：保持设置窗口中的 Token 输入框为已提交值，完全退出并重启 AFA；然后查看本次 `logs\afa-*.log` 和 `logs\critical-*.log`，全程搜索测试 Token 原文；再生成一次日志压缩包，在解压后的全部文件与 `settings-sanitized.ini` 中搜索 Token 原文。
- [x] **预期**：所有普通日志、关联 critical 日志和诊断包中都不出现测试 Token 原文（日志中为 `<REDACTED>`，脱敏设置中为 `GitHubToken=<redacted>` / `GitHubTokenProtected=<redacted>`）；启动时按已提交 Token 注册了脱敏密钥，未因设置窗口草稿或未提交值改变脱敏行为。
- [x] **操作**：退出 AFA，备份后手工把 `Settings.ini` 中两个实际会同时生效的热键键值改为相同按键（例如两个当前启用分组的绑定都设为 `F9`；注意不要选到切换键与同一组导致无法保留旧值），保存后启动 AFA，观察日志与托盘提示。
- [x] **预期**：启动时仍能检测到冲突，日志出现「启动时检测到热键冲突」的 WARN 并记录冲突处数；GUI 就绪后出现「检测到热键冲突，请打开设置检查」的托盘提示；该检查使用刚加载的已提交快照，不依赖设置窗口打开或重新读取 `CustomHotkeys.json`。
- [ ] 「跳过」 **操作**：恢复热键配置；把 `AutoStartWithGame=1` 保存后，在可安全构造启动校准失败的环境下（例如使计划任务操作无法成功）重启 AFA，观察 GUI 就绪后是否出现一次自启校准失败托盘提示；若无法安全构造，标记「跳过」并写明原因，不要标为通过。
- [ ] 「跳过」**预期**：校准失败且由用户手动启动时出现一次托盘提示；由 `--game-autostart` 触发时不重复提示。启动收尾读取的是已提交 `AutoStartWithGame`，不读取窗口草稿。
- [x] **操作**：清理测试 Token 与测试热键/自启配置，恢复测试前备份。

### 流程 5：诊断导出读取已提交快照而不是窗口草稿

> 涉及模块：`core/diagnostics/log_exporter.ahk`、`settings_service.ahk`、`committed_settings.ahk`、`gui.ahk`

- [x] **前置**：AFA 已启动并已提交一组基线（例如 `GamePath` 指向一个存在的旧路径、`ClickDelay=50`、`Frame=auto`、`HoverOperate=0`、某个热键为原绑定）。打开设置窗口，记录 `Settings.ini` 中这些值。
- [x] **操作**：保持设置窗口打开，把「其他设置 → 自定义」的点击延迟改为 `77`，在「常规作战」把帧率改为某个手动档位（如 `120`），改录一个热键为另一个未占用键，并在「启动与退出」把「随 AFA 启动游戏路径」输入框改为另一条不存在的路径（均**不保存、不应用**）；切换到「其他设置 → 日志」，点击「生成日志压缩包」，保存 ZIP 到桌面临时位置并解压。
- [x] **预期**：`settings-sanitized.ini` 的 `[Custom] ClickDelay=50`、`[Main] Frame=auto`、`[Hotkeys]` 中原热键仍是旧值；`diagnostics.txt` 的 `GamePathConfigured` / `GameFileExists` 仍按旧已提交路径计算（路径存在时 `GameFileExists=true`），不是输入框中草稿路径的结果；未保存的点击延迟/帧率/热键/路径草稿均未进入诊断设置。
- [x] **操作**：点击「应用设置」让上述修改成功提交（路径改为有效路径；无效路径按既有确认流程处理），再按同样步骤导出一次诊断包。
- [x] **预期**：新诊断包中的 `ClickDelay=77`、`Frame` 为新档位、热键为新绑定、`GamePathConfigured`/`GameFileExists` 均与新的已提交值一致，`GamePath`若为无效路径则被清除；说明导出使用的是导出时刻最新已提交快照，而不是只读一次启动值或窗口草稿。
- [x] **操作**：再修改一个无关草稿（如点击延迟改回 `50`）不保存，点击「取消」；再次导出诊断包查看。
- [x] **预期**：导出显示取消后的已提交值（`ClickDelay=77`），不是已丢弃的草稿；压缩包可正常打开，`diagnostics.txt` 中 `GitHubToken=<redacted>`、`GitHubTokenProtected=<redacted>`，不含 Token 明文或完整敏感值。
- [x] **操作**：关闭设置窗口后从托盘再次打开并导出，确认没有因窗口重建或取消导致诊断导出报错。
- [x] **预期**：导出正常完成并提示成功；`diagnostics.txt`、`settings-sanitized.ini` 与日志目录结构、文件名与既有行为一致。

### 流程 6：旧运行域不再读取窗口草稿（草稿隔离回归）

> 涉及模块：`settings_service.ahk`、`committed_settings.ahk`、`theme.ahk`、`core/diagnostics/log_exporter.ahk`、`main.ahk`

- [x] **操作**：打开设置窗口，更改一个普通设置（例如 `ClickDelay` 或 `InLevelGuard`）但不保存；在「其他设置 → 显示」切换一个主题预览，再切回原主题；随后按已提交值运行热键/等待监控动作（可结合工单 02–06 的现成流程），观察运行行为。
- [x] **预期**：未保存的普通设置不改变运行行为；主题预览是唯一的临时显示例外。取消后主题预览结束并恢复已提交显示；重新打开设置看到已提交值。
- [x] **操作**：保存/应用设置后再次触发对应的运行行为与诊断导出，并重启 AFA 复测。
- [x] **预期**：提交成功后新值在对应运行域立即生效并可跨重启保持；启动、保存、应用、取消、重置、单键写入没有因本次读取收口出现回归。
- [ ] 「跳过」**操作**（静态护栏人工检查，可选）：在临时副本/工作区备份后，往一个非白名单的普通运行文件（如 `src/lib/core/diagnostics/log_exporter.ahk`）临时加入一行 `Config.GetImportant("DebugEnabled")`，运行 `python -X utf8 tools/config_read_check.py`；确认报告该文件的具体行号后撤销这行临时改动并重新运行通过。
- [ ] 「跳过」**预期**：检查器退出码为 1 并输出 `FAIL: config read boundary check found 1 violation(s)` 与对应文件行；对 `src/lib/base/config.ahk` 内部读取不报错，对白名单内的设置窗口/设置协调边界文件不报错。撤销后应为 `PASS: config read boundary check passed`。

---

## 回归测试

- [x] 主题预览（未保存时即时重绘）、取消恢复已提交主题、保存/应用后重建界面与窗口、按键重置不结束主题预览等原有行为不回归。
- [x] 语言 `auto` 跟随系统、保存后切换语言并重建界面、取消后不会把未保存语言带入运行态；语言资源表与界面文字未被本次改动修改。
- [x] 调试控制台 `DebugEnabled=0/1` 的启动与切换、控制台打开失败降级、快捷键提示与关闭流程不回归；普通日志（非 Debug）落盘与 critical 上下文行为不变。
- [x] 热键冲突检测的实时标红（使用窗口草稿）与启动时 WARN/托盘提示（使用已提交配置）均正常，冲突集合与 `GetDisplayName` 不因读取来源改变而错乱。
- [x] 诊断导出中的日志脱敏、用户目录替换、进程列表、日志保留统计、`GamePath` 字段、`GitHubToken` 遮盖与 ZIP 打包成功/失败提示保持原有行为。
- [x] `Settings.ini` 格式、默认值、迁移（帧率、Token 加密、热键大小写、路径、悬停开关）、保存失败回滚与单键写入既有流程不回归。

---

## 测试结果

- [x] 全部通过
- [ ] 存在问题（详见下方问题反馈）

## 问题反馈

### 问题1：[问题描述]
- [ ] 已解决

### 问题2：[问题描述]
- [ ] 已解决
