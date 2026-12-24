# 模块职责与启动流程

> 本文件是 AGENTS.md 的参考资料分册：**改某个模块前查这里**，日常任务无需通读。
> 内容与 `src/` 实际结构对齐；仓库目录树见 [CONTRIBUTING.md 的「项目结构」](../../CONTRIBUTING.md#项目结构)（新增/删除/重命名模块时两处同步更新）。

## 启动流程（当前实现）

所有 `.ahk` 只定义、零顶层副作用；`src/main.ahk` 的 `#Include` 仅负责加载定义，启动由 `App.Bootstrap()` 显式执行。

> **本流程用 `StartupMark("…")` 语义标记定位，不写行号**——行号会随任何一处增删而整体错位，而标记串只在阶段含义变化时才动。
> 快速查看当前标记序列：`grep -n 'StartupMark(' src/main.ahk`。

当前启动顺序：

1. **环境初始化**（`App.Bootstrap()` 开头，`StartupMark` **之前**）：`ListLines False`、`KeyHistory 200`、`ProcessSetPriority "High"`、`SendMode "Input"`、`SetKeyDelay -1,-1`、`A_MaxHotkeysPerInterval := 200` 且 `A_HotkeyInterval := 0`（详见 [ahk_v2_pitfalls.md](ahk_v2_pitfalls.md) 的热键频率阈值条）、`SetMouseDelay -1`、`SetWinDelay -1`、`SetDefaultMouseSpeed 0`、`SetTitleMatchMode 3`、`CoordMode "Mouse","Client"`、`timeBeginPeriod(1)`、`OnExit HandleAfaExit`。
   注意：`#Warn All, Off` 抑制了所有 AHK 警告，调试时如遇异常行为需手动排查，不会看到警告输出。
2. **单例识别**（无标记）：`SingleInstance.Acquire()` 失败时，`--game-autostart` 触发则静默退出，手动重复启动则弹窗提示后退出（弹窗早于 `SettingsService.Initialize()`，故先经配置存储的 `Config.ReadStartupLanguage()` 预读语言后 `I18n.Init`）。
3. **提权**（无标记）：非管理员先 `SingleInstance.Release()` 让位互斥体，再以 `*RunAs` + `/restart`（并透传 `--game-autostart`）重启，随后退出本进程。
4. **管理员进程日志** — `StartupMark("日志初始化")`：`Logger.Init()`；记录脚本名与互斥体句柄。
5. **初始化各域** — `StartupMark("模块初始化")`：`Config.InitPath()` → `GameClientRegistry.Init()` → `LogExporter.Init()` → `HotkeyActionsStart()` → `LevelDetector.Init()` → `KeyBinder.Start()` → `HotkeyService.Init()` → `TimingService.Init()` → `VolumeController.Init()` → `VersionChecker.Init()` → `Updater.Init()` → `ChangelogChecker.Init()` → `ChangelogUI.Init()` → `GameLauncher.Init()`。
6. **加载设置** — `StartupMark("设置加载")`：`SettingsService.Initialize()` 加载配置并建立已提交快照；随后注册 Token 日志脱敏与脚本路径（Token、自启提示条件、启动热键冲突检查均取自该快照）；若 `Logger.PreviousAbnormalFile != ""`（上一会话异常退出）则提示导出诊断包。
7. **随游戏自动启动校准** — `StartupMark("随游戏自动启动校准")`：`AppContext.SetStartedByGameAutoStart()` + `GameAutoStartManager.Reconcile()`；关闭该功能时若返回 `shouldExit` 则只清理任务并退出。
8. **资源与游戏按键** — `StartupMark("资源提取")` 起，经 `StartupMark("游戏按键识别")`、`StartupMark("游戏帧率识别")`、`StartupMark("热键注册")`：`FileExtractor.EnsureExtracted()` 提取嵌入资源；`GameKeys.Init()`（读注册表游戏按键 + 启动 10s 轮询定时器，**必须在 `HotkeyOn` 之前**）→ `GameFrameRate.Init()`（读游戏帧率设置 + 启动 10s 轮询定时器，**必须在 `HotkeyOn` 之前**）→ `HotkeyService.HotkeyOn()` 激活热键。
9. **GUI 初始化** — `StartupMark("GUI 初始化")`：发布 `ChangelogShowRequested` → `GuiManager.Start()`（含 Alt+F4 退出热键注册）→ `UpdateUI.Init()`；随游戏自启校准失败的托盘提示在此处（GUI 就绪后）只发一次。
10. **启动收尾** — `StartupMark("启动收尾")` 至 `StartupMark("")`：发布 `AppStartCompleted`（触发自动更新检查与游戏自动启动）→ `GameMonitor.Start()` → 发布 Legacy 事件 `SetSwitchKey`、`GuiUpdateHotkeyControls`、`GuiUpdateImportantControls`、`GuiUpdateCustomControls` 完成 GUI 初始化 → `StartupMark("")` 输出总耗时。

## 模块职责

### 架构分层

四层单向依赖 `bootstrap → ui → core → base`；core 不得引用 ui，base 不得引用 core/ui。静态校验：`python -X utf8 tools/layer_check.py --baseline KNOWN_VIOLATIONS`；旧配置工作副本读写边界：`python -X utf8 tools/config_read_check.py`（仅配置存储与迁移白名单文件豁免，普通运行域只能查询已提交配置，设置窗口只编辑设置草稿）。

### base 层（无依赖）

| 模块 | 职责 |
|------|------|
| `base/config.ahk`（含 `base/constants.ahk`、`base/hotkey_schema.ahk`） | 全局配置管理（`Config` 类；`Constants` 与 `HotkeySchema` 为独立类）。配置持久化到 `%AppData%\ArknightsFrameAssistant\PC\Settings.ini`。Config 用懒加载模式（`_IsLoaded` 标志位）。`ReadStartupLanguage()` 仅供已提交快照建立前的单例提示预读语言；过渡期旧工作副本只由配置存储与设置协调边界内部使用，设置窗口、按键录制和自定义按键编辑已不再读写它，且旧读取/写入入口由 `tools/config_read_check.py` 校验。自定义按键工作副本为 `Array<{Key, Name, Func, Arg, Type}>`，`NormalizeCustomHotkeys(entries)` 无磁盘 IO 地校验内存条目、生成 `Index` 并拷贝，`Type`/`Func` 非法值分别回退 `global`/`click` 并记 Warn（宽容回退，不抛异常）；`GamePath` 迁移不搬运不存在的路径，避免坏路径扩散到 `GamePath<Id>`。`CleanupStaleFiles()` 启动时清理遗留的 INI 临时/备份文件。写入/迁移/Token 的硬约束见 [key_designs_base.md](key_designs_base.md#config-读写分离与工作副本) |
| `base/custom_hotkey_store.ahk` | `CustomHotkeys.json` 唯一 owner（自定义按键独立存储，与 Settings.ini 隔离）。UTF-8 JSON v2、写定式（键序固定 `key/name/func/arg/type`，func=按键功能码、arg=参数文本）+ 字符集白名单 + 严格正则读取；解析失败备份 `.bak` 并回退空列表（v1 脚本格式不迁移，按损坏处理）；写入走临时文件 + `ReplaceFileW` 原子替换；`CleanupStaleFiles()` 启动时清理遗留 JSON 临时文件；清空写空数组不删文件 |
| `base/token_protector.ahk` | GitHub Token 的 Windows DPAPI 加密保护（`TokenProtector` 类）。`Protect()` 用 `CryptProtectData`（CurrentUser）加密并 Base64 编码，返回带 `dpapi:v1:` 前缀的存储值；`Unprotect()` 解密，无前缀值按旧版明文处理（供迁移）。内存缓冲用 `_SecureZero` 清零。由 `config.ahk` 的 `_ReadGitHubToken`/`MigrateGitHubToken`（启动时把旧版明文迁移为加密值）调用，加密值存于 `[Main]` 的 `GitHubTokenProtected` 键 |
| `base/eventbus.ahk` | 发布/订阅事件总线，模块间解耦。事件清单见 [reference.md](reference.md#eventbus-事件清单) |
| `base/file_extractor.ahk` | 管理编译时 `FileInstall` 嵌入资源的运行时提取。`EnsureExtracted()` 将 `logo.ico`（含大小校验防旧版残留）、三张 `TakeOverButton_*.png`（代理作战按钮图像）和关卡检测模板（保留备用，PixelSearch 方案不依赖）统一提取到 `%AppData%\ArknightsFrameAssistant\PC\resources\` |
| `base/display_info.ahk` | 显示信息工具（`DisplayInfo`）：按窗口所在显示器读取当前刷新率（`MonitorFromWindow` → `GetMonitorInfo` → `EnumDisplaySettings`），失败回退主屏 GDI `VREFRESH`；只供游戏帧率识别使用，无状态、无业务 |
| `base/game_target.ahk` | 「当前目标游戏窗口」的唯一 owner：`Hwnd`/`Pid`/`ExePath`/`ServerId`。未绑定客户端实例时宽松回退旧语义 `ahk_exe Arknights.exe`（决策 D2），保证升级零回归、降级不弹窗；**禁止其他模块再直接写 `"ahk_exe Arknights.exe"`**。只持有状态与查询 API，绑定/仲裁由 `core/game/game_client_registry.ahk` 驱动。另持有「附加窗口」（游戏内嵌网页窗口）状态：`SetAdditionalSurface`/`AdditionalHwnd`/`IsAdditionalSurfaceForeground`，同样由注册表驱动，供热键作用域判定；`IsActive()`/`IsForegroundCached()` 只认主窗口 |
| `base/server_profile.ahk` | 区服元数据与识别的唯一 owner（纯数据 + 纯函数，不引用 core/ui、无副作用）。从安装目录/可执行文件推断区服并给出对应 Unity PlayerPrefs 注册表根；`FindInstalledPaths(settings)` 只消费调用方传入的设置快照。多区服细节见 [key_designs_hotkey.md](key_designs_hotkey.md#多区服与热路径预算) |
| `base/unity_player_prefs.ahk` | Unity PlayerPrefs 注册表读取工具（`UnityPlayerPrefs`）：REG_BINARY hex→UTF-8 解码、按前缀枚举值名并在无匹配时回退已知全名；供 `GameKeys` 与游戏帧率识别复用 |
| `base/single_instance.ahk` | 单例识别（命名互斥体 `ArknightsFrameAssistant-Singleton`）。与可执行文件名无关（编译版/未编译版行为一致），不依赖 WMI/COM，启动早期即可安全使用。有意让新进程接管前（托盘重启/提权重启）须先 `Release()`，避免新进程被误判为重复启动 |
| `base/i18n.ahk` + `base/locales/*.ahk` | 国际化核心（`I18n` 类）与五语言资源（`LocaleZhHans`/`LocaleZhHant`/`LocaleJaJP`/`LocaleKoKR`/`LocaleEnUS`）。详见 [i18n.md](i18n.md) |
| `base/metrics.ahk` | UI 度量与字体（`Metrics` 类）：`FontFor(locale)` 返回各语言推荐字体，`TextWidth()` 估算文本像素宽度（供控件宽度按语言自适应） |
| `base/logger.ahk` | 双轨滚动日志 + 实时调试控制台。详见 [key_designs_base.md](key_designs_base.md#logger-日志系统) |
| `base/theme.ahk` | 配色与窗口资源的唯一 owner。详见 [key_designs_ui.md](key_designs_ui.md#主题生命周期与预览) |
| `base/message_box.ahk` | 自定义消息框（`MessageBox` 类），替代原生 `MsgBox`。支持同步/异步模式、按钮组合与按语言自适应的布局（配色由 `Theme` 管理、字体由 `Metrics.FontFor` 提供），窗口通过忙等循环实现同步 |
| `base/touch_injection.ahk` | Windows Touch Injection API 封装（`TouchInjector` 类）。用于暂停选人/技能/撤退等操作的模拟点击，通过 `InitializeTouchInjection`/`InjectTouchInput` 实现，不抢夺鼠标焦点 |
| `base/timing.ahk` | 高精度延迟工具（`USleep`），供 core 层过帧动作用；基于 `QueryPerformanceCounter`/`QueryPerformanceFrequency` |
| `base/key_format.ahk` | 热键键值格式化工具（`KeyFormat`），供 UI 与 core 共用。`VirtualNewkeyFormat` 生成可读显示值 |
| `base/version.ahk` | 版本管理（`Version` 类）：`Version.Number` 是 AFA 版本号唯一来源；同文件承载 Ahk2Exe 编译元数据指令（版本/语言/名称/公司/版权/描述） |
| `base/version_utils.ahk` | 版本/JSON 纯工具（`VersionUtils`），供 updater/changelog 复用：JSON 字符串反转义、版本号比较等 |
| `base/changelog_format.ahk` | 更新公告多语言裁剪（`ChangelogFormat`）。Release body 用 HTML 注释分段（`<!-- afa:lang zh-Hans -->`），渲染时按当前语言裁剪，无标记则回退整篇原文；裁剪前先剥离 GitHub 页面用的 `<details>/<summary>` 折叠标签 |
| `base/tray.ahk` | 托盘提示工具（`ShowTrayTip`/`HideTrayTip`）。包装 AHK 内建 `TrayTip`，避免 core 层散落内建调用；发出前 `Logger.Info` 记录（标题+消息前缀截断），便于核对「没看到提示」是否真的没发出 |
| `base/window.ahk` | 窗口/屏幕工具，供 core 与 UI 复用。`SafeWinGetClientPos()` 窗口不存在时返回 false 而非抛 `TargetError`；安全像素搜索包装（`PixelSearch` 内部 GDI 调用失败会抛 `OSError`） |

### core 层（依赖 base）

| 模块 | 职责 |
|------|------|
| `core/hotkey/game_keys.ahk` | 游戏按键注册表识别 + 注入（`GameKeys` 类）。注册表读取复用 `base/unity_player_prefs.ahk`（hex 解码 + 值名查找）；映射选择的区服按前台客户端 → 有对应映射的已提交 `PreferredServer` → 有映射的 `GameClientRegistry` 本次运行上次活动区服 → 有映射的已安装区服 → CN 解析，失效候选不会截断后续回退，前台切换只更新运行记忆、不写设置。详见 [key_designs_hotkey.md](key_designs_hotkey.md#gamekeys-类) |
| `core/hotkey/hotkey_service.ahk`（`HotkeyService`） | 热键注册/注销/分组切换。热键、切换键、悬停范围与自定义按键只从 `SettingsService.GetCommitted()` 的已提交快照读取，草稿不参与；`RestoreAfterSaveFailure()` 在设置保存/应用/重置失败后按当前已提交配置重建热键（`HotkeyState` 为否时只恢复 SwitchHotkey）；`GlobalHotkeys`（开局开关/按住开局暂停/方案切换/游戏音量）不受标签页影响、每个功能页都启用，其中 `noActivate` 动作经 `_WrapAction` 只执行不抢焦点；管理页不切组。附加窗口（游戏内嵌网页窗口）只放行 `additionalWindow` 动作绑定的键（`AdditionalSurfaceKeys`），其余键不注册仍原样透传。详见 [key_designs_hotkey.md](key_designs_hotkey.md#热键注册与拦截) |
| `core/hotkey/hotkey_actions.ahk`（`HotkeyActions`） | 热键触发后的具体功能实现（`Action*` 函数）。触控注入初始化由 `App.Bootstrap()` 调用 `HotkeyActionsStart()` 完成；所有游戏按键通过 `GameKeys.SendDown`/`SendUp`/`Tap` 发送，不再硬编码。常规作战 14 个功能带关卡守卫（`GuardInLevel`，读 `LevelDetector.IsInLevel()` 判定），拦截时经 `KeyForward` 透传原键；自动暂停/二倍速切换动作直接调用 `SettingsService.ToggleAutoBeginSetting()` 取得结果，并发布 `AutoBeginToggleCompleted` 交给界面层显示托盘提示；游戏音量三动作（`ActionVolumeUp`/`ActionVolumeDown`/`ActionVolumeMute`）调用 `VolumeController` 并以原生 ToolTip 第 2 号槽位反馈（第 1 号槽位由自定义按键编辑器占用；显示前临时切 Per-Monitor v2 DPI 上下文并恢复），不受关卡守卫限制 |
| `core/hotkey/custom_script.ahk`（`CustomScriptEngine`） | 自定义按键功能引擎：「功能码 + 参数」模型（目前仅 `click` 单击，参数为 `(x, y)` 0-1 比例坐标、最多 4 位小数，执行时按当前窗口尺寸换算像素，以 `HotkeyActions._ClickButton` 同款 Send 点击并还原光标）。对外仅 `Validate`/`Reload`/`RunById`/`IsRegistered` 四方法；`Reload(entries)` 只消费已提交快照里的已校验自定义按键条目，解析/编译只在 Reload 慢路径，触发时 O(1) 缓存查表零 IO。功能注册表（Builtins）供扩展：新增功能 = 注册表加一行 + `Validate`/执行路径扩展。执行整体 `Thread "NoTimers"` + `finally` 无条件归位；combat 类型经 `GuardInLevel` 受关卡守卫。`Validate` 返回 `{success, steps: Array<{F, A}>, message}`（message 已本地化可直接弹窗）；**判坐标非法不能用 `x = ""`**——AHK 数值比较会把空串当 0，`(0, 0)` 会被误判，必须用 `IsNumber` |
| `core/hotkey/timing_service.ahk` | 时序服务：`CurrentDelay`/`ClickDelay` 唯一 owner；`Refresh()` 从已提交快照读取 `Frame` 与 `ClickDelay`，草稿修改不生效，成功提交后刷新；`CurrentDelay` 按帧率模式换算——「自动适配」用游戏帧率识别结果（≥120 按 120 档，未识别/失败回退 60fps），手动档位用所选档位常量。详见 [key_designs_base.md](key_designs_base.md#游戏帧率自动识别game_frame_rateahk) |
| `core/settings/settings_service.ahk`（`SettingsService`） | 唯一配置写口。`Initialize()` 启动加载并建立**已提交配置**快照（`GetCommitted()`）；`CreateDraft()` 从已提交快照派生独立**设置草稿**。保存/应用直接接收 `GuiManager` 传来的显式候选草稿，返回 `confirmation_required`/`not_committed`/`committed` 结构化结果；确认节点携带 `confirmation` 与 `pending`，界面以 `ResumeSubmission(pending, accepted)` 继续同一次提交。取消只确认已提交主题清除预览并返回结果；过渡期 `Reset()` 仍保留即时保存旁路（工单 14 改为只改草稿）。`UpdatePersistedValue(key, value)` 保留既有单键原子写入，在保存并恢复调用线程 Critical 状态的短临界区内串行完成旧值读取、写盘、快照替换与 `SettingsChanged` 发布，返回 `success`/`committed`/`status`/`key`/`value`/`message`/`failedDomains` 结构化结果（`failedDomains` 作为运行域投影扩展位），不额外限制单键入口的设置键或取值，失败时保留旧快照；成功后发布的 `SettingsChanged` payload 为 `{key, value, previousValue}`（`previousValue` 为写入前的已提交值）。`ToggleAutoBeginSetting(key)` 在同一短临界区内按已提交快照取反自动暂停/自动二倍速开关并返回结果；所有确认、成功与失败提示都只随结果的 `notices`/`confirmation` 返回，由 `GuiManager` 显示，协调边界自身不弹窗或发托盘提示。保存/应用在 Critical 临界区内克隆候选并捕获基线已提交快照与版本；依次完成服务端热键冲突校验、Token 验证/加密准备、路径检查、自定义按键参数校验、随游戏自动启动预检和确认后，才在再次复核版本并恢复原 Critical 状态的临界区内执行 `_PersistDraft()`、替换快照及落盘。用户拒绝、校验失败、版本过期或持久化失败均返回未提交结果而不改窗口草稿、已提交快照或运行态；提交前自启旧状态取自已提交基线，本次候选开关/路径由 `_BuildAutoStartCandidate(draft)` 显式收集并传给 `_ApplyGameAutoStart(candidate)`。成功后按规范化候选重建快照，并仅为过渡期旧调用方 `Config.ReplaceWorkingCopy(draft)`，窗口回显改用当前已提交快照。`CustomHotkeys.json` 写入失败时回滚 Settings.ini（`Config.RollbackIni`），任何落盘失败都把随游戏自动启动的计划任务恢复到保存前状态（`_RestoreAutoStart`），不留下部分生效结果。保存/应用/重置后通过保留的 `SettingsSaved/Applied/Reset` 观察事实驱动 HotkeyService/TimingService/LevelDetector/GameFrameRate 刷新；设置窗口直接消费命令结果 |
| `core/settings/committed_settings.ahk`（`CommittedSettings`） | 已提交配置的只读快照：持有热键、重要设置、自定义设置和自定义按键的拷贝；`GetValue`/`GetHotkey`/`GetImportant`/`GetCustom`/`GetHotkeys`/`GetImportantSettings`/`GetCustomSettings`/`GetCustomHotkeys` 查询，Map 视图返回克隆，自定义按键拷贝保留已校验的类型/功能与 `Index`。`WithValue`/`WithHotkeys` 返回只替换对应字段的新快照，不修改原实例 |
| `core/settings/settings_draft.ahk`（`SettingsDraft`） | 可复制的**设置草稿**值集：完整持有热键、重要设置、自定义设置和自定义按键的独立副本；`FromCommitted()` 从已提交快照派生，`Clone()` 与 `Get*()` 返回副本，`Set*()`/自定义按键编辑只修改自身。规范化复用 `Config`/`Constants` 既有规则，不写磁盘也不修改已提交快照；`HasUnsavedChanges(committed)` 直接比较草稿与已提交快照（自定义按键忽略 `Index`），是窗口判断脏状态的唯一来源。 |
| `core/settings/hotkey_conflict_validator.ahk` | 热键冲突验证器（`HotkeyConflictValidator` 类）。`FindAll(hotkeys, customSettings, customHotkeys)` 在同时启用的热键组内检测按键重复（自定义按键按「按键类型」并入两组：global 并入两组、combat/quick 并入常规组、strongHold 并入卫戍组；同对冲突跨组去重），返回 `{HasConflicts, Items, ByControl}`。SwitchHotkey 在全部两组中各检测一次；`GlobalHotkeys` 因在三个功能页都生效而同时纳入两组检查。`GetDisplayName(controlName, customHotkeys)` 查找 KeyNames/CustomNames 与调用方传入的自定义行名称用于错误提示，本身不读配置。`FindAllInDraft(draft)` 为自定义按键补齐行号后调用 `FindAll`，供 GUI 实时提示与 SettingsService 提交前阻断校验共享；`main.ahk` 启动检查仍读已提交快照（启动发现冲突写 WARN，GUI 就绪后托盘提示） |
| `core/monitor/level_detector.ahk` | 关卡检测投票状态机（`LevelDetector` 类）：3 个关卡内专属对象颜色投票，≥2 命中置位 `InLevel` 并发布 `InLevelChanged`；守卫开关只按 `SettingsService.GetCommitted()` 的已提交 `InLevelGuard` 同步（初始同步由 `SettingsService.Initialize()` 的运行时刷新触发，草稿不生效），守卫关闭时停轮询并强制 `InLevel=true`。详见 [key_designs_hotkey.md](key_designs_hotkey.md#关卡检测与守卫判定) |
| `core/monitor/game_monitor.ahk`（`GameMonitor` 类） | 三合一游戏状态监控：(1) **自动退出**：所有受管客户端退出时退出 AFA（`AutoExit` 从 `SettingsService.GetCommitted()` 读取，从关到开时重置运行记录，避免历史记录立刻触发退出）；(2) **自动开局暂停**；(3) **自动开局二倍速**——两者共用一套进关检测状态机（17 点黑屏采样 → Loading 三扫描线排除红/蓝进关 → 等待倍速按钮），均从已提交配置读取开关，代理作战识别后取消暂停且不切倍速；另有 **(4) 按住开局暂停**：热键按住期间直接进入「等待倍速按钮」（跳过黑屏/Loading、不判超时），松手经 `HoldGuard.RegisterTail` 撤销、接管前常规路径已在等待则保留，命中时忽略 ② 的开关且代理也保持暂停。主轮询 400ms，进关检测期间 200ms。**「等待倍速按钮」是自排程定时器状态机（30ms/拍；常规路径 8s 硬超时，按住路径以松手为界），不得改回忙等**：忙等会占满主线程、令 `HotIf` 求值排队，最终被系统摘除键盘钩子（所有热键失效）。像素/图像搜索一律走 `Safe*` 包装，检测前临时切 per-monitor DPI 感知并在 `finally` 还原。辅助函数 `LoadingPosition()`/`BlackScreenPoints()`/`StopSearchLoading()`。详见 [key_designs_base.md](key_designs_base.md#游戏状态监控game_monitorahk) |
| `core/monitor/hook_monitor.ahk`（`HookMonitor` 类） | 键盘钩子存活检测：仅游戏前台时每 30ms 采样（无输入 idle>1s 整轮跳过），用 `GetAsyncKeyState` 捕捉热键键的按下沿，再以 `A_TimeIdleKeyboard` 判断该沿是否被钩子同步刷新过；AFA 自己注入的按下（`GameKeys.IsInjectedPressPending`）不计入。连续 2 次 miss 判定「钩子疑似被系统摘除」并 `InstallKeybdHook(true, true)` 重装（两次重装间 5s 冷却），日志为 `[WARN] [HookMonitor] 键盘钩子疑似被系统摘除：键=X`。判读见 [input_stall_diagnosis.md](input_stall_diagnosis.md#第-5-步最后才怀疑-afa-自身) |
| `core/game/game_client_registry.ahk` | 游戏客户端实例注册表：枚举运行中的 `Arknights.exe` 实例、维护 PID→区服缓存、仲裁前台客户端，并发布 `GameClientsChanged`/`ForegroundClientChanged` 事实事件。前台是游戏内嵌网页窗口（`PlatformProcess.exe`）时按父 PID + 根所有者确认归属，把该窗口登记为对应客户端的附加窗口，前台客户端不变。`LastActiveServerId` 是本次运行最近前台区服的唯一 owner（仅内存记忆，不写入配置或磁盘）。枚举/路径查询是慢路径，只允许在定时器或事件线程中调用；**热键路径不得进入本模块的 IO 方法**。带重入保护（刷新可由 GameMonitor 400ms 定时器 / ScheduleRefresh 一次性定时器 / Init 三入口交错调用） |
| `core/game/game_frame_rate.ahk` | 游戏帧率自动识别（`GameFrameRate`）：读取游戏 `common_setting` 的 `fpsStrategy`/`enableVSync`，垂直同步开启时结合游戏窗口所在显示器刷新率算出实际帧率，发布 `GameFrameRateChanged`（失败时 `ok=false`）；仅「自动适配」模式被 `TimingService` 采用。区服按前台客户端 → 运行中客户端（优先运行态上次活动区服）→ 注册表根存在的已提交 `PreferredServer` → 注册表根存在的运行态上次活动区服 → 已安装区服 → CN 选择，失效候选不会阻止回退，保存/应用后触发刷新。游戏未运行/未安装等预期状态用 Info 记录，异常才 Warn。Init 后 10 秒轮询 + 客户端事件触发，热键路径零 IO。详见 [key_designs_base.md](key_designs_base.md#游戏帧率自动识别game_frame_rateahk) |
| `core/audio/volume_controller.ahk`（`VolumeController`） | 「游戏应用音量」唯一 owner：用 Core Audio 按活动播放设备枚举目标客户端主进程及其内嵌网页的音频会话（[归属与基准](key_designs_hotkey.md#游戏音量热键)），逐会话用 `ISimpleAudioVolume` 读写应用音量与静音。对外仅 `Increase()`/`Decrease()`/`ToggleMute()`，返回 `{ok, reason, volume, muted, successCount, totalCount}`，不显示 ToolTip。维护多设备同步状态机：首次成功写入开启同步、仅开启时 500ms 轮询（新会话套用目标值、已知会话偏离判定外部修改并停表、进程退出停表），目标 PID 变化视为切换客户端并以新客户端当前状态为基准；写入以会话为单位（音量+静音都写入且回读落在容差内才算成功，回读值作为已知状态）；无已知会话时优先以主进程为基准，否则只在已知会话中选取基准，失败会话与新会话不参与偏离判断；扫描不完整计入 partial/failed（只有完整扫描零会话才是 no_session），轮询遇扫描错误跳过本轮。无配置项、无 EventBus 事件 |
| `core/launch/game_launcher.ahk` | 随 AFA 自动启动游戏。`OnAppStarted()`/`CheckGamePath()`/`Launch()` 的启动开关、路径与区服选择只读取已提交配置；识别/清理写入经 `SettingsService.UpdatePersistedValue()`，按其 `success`/`message` 记录成功或失败并使用返回的 `value`。`CheckGamePath()` 识别游戏路径，`ProcessGetPath` 失败时降级到 WMI 查询（`_GetProcessPathByWmi`）。**清理必须先于 `GameClientRegistry.Refresh()`/`FindInstalledPaths()`**：清理晚了会拿到旧已提交路径，且已删除的目录会被重新写回。清理的合法性判定须与 `SettingsService` 保存校验**同源**（`FileExist` + `ServerProfile.FromExePath`）——用 `FromExePath` 而非比较文件名，重命名过但仍能识别的安装目录属合法位置，不能误清 |
| `core/launch/game_auto_start.ahk` | 随明日方舟启动自动启动小助手（`GameAutoStartManager` 类）。审核事务临时启用 `SeSecurityPrivilege`，通过 `AuditQuerySystemPolicy` 读取优先，仅在成功审核缺失时调用 `AuditSetSystemPolicy`，复查后恢复令牌权限原状态；错误 1450 按 250/750ms 有限重试。计划任务按动作、参数、工作目录、事件订阅、主体和设置做语义比较，一致时不重写，缺失或漂移时才修复。手动启动执行校准；`--game-autostart` 触发启动在配置开启时跳过校准，配置关闭时尽力删除遗留任务后退出。启动校准失败保留配置和任务，仅在 GUI 就绪后显示一次托盘通知；设置页显式保存仍严格失败且不持久化。`Disable()` 只删除当前用户任务并保留系统审核。任务按 SID 独立命名（`ArknightsFrameAssistant-AutoStartWithGame-{SID}`）。`GetConfiguredGamePaths(settings)` 只消费传入的设置快照，`Reconcile()` 读取已提交配置；保存流程的自启候选值由 `SettingsService` 从本次提交显式传入。 |
| `core/launch/app_context.ahk` | 应用启动上下文：`StartedByGameAutoStart` 唯一 owner，Bootstrap 写入，GameAutoStartManager/LogExporter 读取 |
| `core/updater/` | 自动更新全流程：`release_repository.ahk`（GitHub/国内源检查与 changelog 缓存）→ `version_checker.ahk`（门面：首选源/重试/降级）→ `downloader.ahk` → `self_replacer.ahk` → `updater_manager.ahk`（协调器，事件化）；`github_token_service.ahk` 提供 Token 验证（`Validate()`，超时 5000ms，校验缓存按实际 Token 值匹配）。每次检查/下载使用 `Updater._DoCheck()` 捕获的同一已提交快照贯穿全部重试与降级；检查结果记录实际来源，下载失败后按实际失败源的相反来源回退。更新源、渠道、自动检查开关、Token 使用与忽略版本均读取已提交配置；忽略/清除忽略记录经单键写入。`ui/updater_ui.ahk` 仅通过事件与 Updater 交互。详见 [key_designs_base.md](key_designs_base.md#双源更新与自动降级) |
| `core/updater/changelog_checker.ahk` | 更新公告检查。订阅 `ChangelogShowRequested`，按已提交的 `DismissedChangelogVersion` 判断是否忽略，构建 body（经 `ChangelogFormat.LocalizeBody` 裁剪语言）后发布 `ChangelogAvailable` |
| `core/diagnostics/log_exporter.ahk` | 诊断压缩包导出（`LogExporter` 类）。`CreateArchiveInteractive()` 弹出文件保存对话框，收集所有日志 + 脱敏后的设置文件 + 诊断信息，通过 PowerShell 打包为 ZIP；诊断字段与脱敏设置均取自导出时刻的已提交配置快照，不读窗口草稿。`OpenLogDirectory()` 打开日志目录 |

### ui 层（依赖 core/base）

| 模块 | 职责 |
|------|------|
| `ui/gui.ahk` | 设置窗口 GUI 全部逻辑（标签页切换、控件事件、托盘菜单）。窗口用 `_Draft` 持有独立设置草稿，所有控件初值、编辑、标签页、冲突检测与录制/编辑入口只读写该草稿；打开/再次打开从已提交快照派生，保存/应用/取消/重置直接调用 `SettingsService` 并消费结构化结果，确认与提示由界面用 `MessageBox` 显示；成功后按已提交快照回显规范化值、按草稿与已提交快照的真实差异重算脏状态；单键 `SettingsChanged` 只同步对应字段，路径字段已有未保存草稿时保留草稿与控件。取消/关闭丢弃草稿并清预览。详见 [key_designs_ui.md](key_designs_ui.md) |
| `ui/key_bind.ahk` | 按键绑定捕获（InputHook），处理用户在设置界面的按键录制。录到的热键、切换键和自定义按键 `Key` 经 `GuiManager.GetDraft()` 写入窗口设置草稿，不写已提交配置或旧工作副本；`NotifyBindingChanged` 发布 `HotkeyBindingsChanged` 触发冲突检测刷新 |
| `ui/custom_key_editor.ahk` | 自定义按键编辑窗口 + 坐标拾取。独立顶层 Gui（非 MainGui，KeyBinder 按键录制自动豁免）；单编辑窗口（再次打开直接切换目标行，未保存修改丢弃）；读写都经窗口设置草稿，不访问旧配置工作副本；主窗口 `GuiManager.Hide()` 时先关闭本窗口，缓冲区不能把已取消编辑带入下一次草稿会话；字段：命名 / 按键类型 / 按键功能（目前仅「单击」）/ 坐标（`(x, y)` 单值）；底部「删除」按钮确认后移除该行；打开期间光标在游戏客户区内（无需游戏前台）时 8ms 轮询 ToolTip 显示光标处 0-1 比例坐标，LButton 拾取（无 `~` 吞点击）**整体覆盖**坐标框并激活编辑窗口；保存时校验命名（50 字符、禁引号/反斜杠/控制字符）与「功能 + 坐标」，非法拒绝弹窗 |
| `ui/updater_ui.ahk` | 更新 UI（对话框）。仅通过事件与 Updater 交互，不直接调用其内部方法 |
| `ui/changelog_ui.ahk` | 更新公告展示，订阅 `ChangelogAvailable`；关闭时勾选不再提示后直接调用 `SettingsService.UpdatePersistedValue("DismissedChangelogVersion", …)` 并根据结果在界面层提示保存失败 |
| `ui/status_bar.ahk` | 主窗口底部模拟状态栏（`StatusBarHints`）：左下角主题色指示块 + 说明文本。鼠标悬停在已登记控件上时实时显示该控件功能说明；未悬停时每 `RotateIntervalMs`（默认 10 秒）随机轮播引导文案；首次打开窗口按系统时间显示时段问候语（进程内仅一次）。说明以「中文原文」为键存储，显示时才经 `I18n.T` 翻译（切语言后当前文本也会刷新）；键可带 `{1}` 占位符，`Register` 可传 `argsProvider` 回调实时求值 |
