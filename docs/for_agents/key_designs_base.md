# 关键设计：基础设施（配置、日志、诊断、更新）

> AGENTS.md 参考资料分册。AGENTS.md 只保留必须遵守的铁律，本文件保留完整机制、历史与理由。

## Constants 类

常量定义。`Delay30`~`Delay240` 是手动档位对应的延迟毫秒值（取 `ceil(1000/fps)`，例外：`Delay144=8` 多 1ms 余量）；`DelayForFrameText(frameText)` 是手动档位换算入口，`DelayForFrameRate(fps)` 是自动适配结果的换算入口：<120 取 `ceil(1000/fps)`，≥120 统一用 `Delay120`（给游戏掉帧留容错），`TimingService.GetCurrentDelay()` 依帧率模式选择。`FrameOptions` 是手动档位数组；`FrameAutoValue="auto"` 为自动适配配置值；`FrameTextToOldIndex`/`FrameOldIndexToText` 用于 Frame155 双写与旧版迁移（`auto` 落旧索引 3）。

`ThemeModes` 与 `NormalizeThemeMode()` 是界面主题模式的**唯一合法值集合与规范化规则**（Config/Theme/GuiManager 共用，勿在别处重复定义或再写一份 switch）。

`KeyNames` 是 `Map(热键id, i18n键名)`（由 `HotkeySchema` 生成），显示名经 `I18n.T(nameKey)` 获取——新增热键功能时**必须**在 `HotkeySchema.Items` 中同步添加带 `nameKey` 的条目。

`CustomNames` 对应自定义设置的显示名，新增自定义配置项时也需同步添加，否则设置无法保存；同时需在 `Config._DefaultCustom` 加默认值——老用户已有 INI 缺新键时由 `Config.PrepareStorage()` 调用的 `_BackfillMissingCustomDefaults()`（v1.9.0+）自动补齐，无需手工迁移。

## Logger 日志系统

双轨滚动存储，普通日志（`afa-*.log`）保留 15 MiB，关键日志 WARN/ERROR（`critical-*.log`）单独保留 5 MiB，总容量 20 MiB，存储于 `%AppData%\ArknightsFrameAssistant\PC\logs\`。按会话隔离（文件名含时间戳+PID+tick，即 `afa-{timestamp}-{pid}-{tick}.log`），支持 7 天过期清理和容量驱动的分段轮换。`RegisterSecret(value)` 注册敏感值，`_BuildLine` 自动调用 `Redact` 脱敏。启动时检测上一会话是否异常退出（无 Shutdown 标记的上一会话日志文件受保护不被清理），并挂全局未处理异常回调。所有模块通过 `Logger.Info`/`Warn`/`Error`/`Debug`/`Exception` 写日志。

**级别选择**：`Warn`/`Error` 会连同最近 100 行上下文一起抄进 critical 文件，因此只有「需要排查的故障」才用它们；**系统版本低于属性的官方支持起点、系统未提供可选能力（如视觉主题）等可预期回退一律用 `Info`**（见 `Theme._SupportsDwmAttribute`/`Theme._IsDwmProbeOnLegacySystem` 与 `Theme._InfoOnce`），否则每次触发都会成倍放大 critical 文件，真正的问题被淹没；游戏未运行/未安装同样按预期状态处理（`GameFrameRate` 的 `expected` 标记、`SafePixelSearch` 的 60 秒节流）。

**退出回调有顺序依赖**：`Theme.Stop` 以 `OnExit(callback, -1)` 注册（优先级更低，先执行），`main.ahk` 的 `HandleAfaExit`/`Logger.HandleExit` 负责写 `[Shutdown]` 标记——若把写标记的回调排到 `Theme.Stop` 之前，标记会在主题清理前落盘，异常退出检测（下一会话据此判定上次是否正常退出）就失去意义。

**DEBUG 不落盘**（v2.1.1+）：`Logger.Debug` 只走 `OutputDebug` 与实时调试控制台，不写日志文件、也不进 `RecentLines`（因此不会出现在 WARN/ERROR 的 critical 上下文里）；`DebugEnabled`（Important）仅控制实时调试控制台显示。需要留在日志文件里的信息（动作执行、透传配对、识别判定、更新报文等）一律用 `Info`/`Warn`/`Error` 记录，`Debug` 只留给"盯着控制台时才关心"的高频明细。

透传日志按键按下→松开配对合并为一条；高频源（LevelDetector 每 20 次轮询、滚轮 100ms）均已有节流。所有日志通过 `OutputDebug` 同步输出到 DebugView。容量清理依赖缓存指标（`CachedOrdinaryFiles`/`CachedOrdinaryBytes` 等），每 64 次写入或有容量压力时触发。

## 实时调试控制台（logger.ahk）

`SetConsoleEnabled` 经 `AllocConsole` 创建「AFA 调试日志」窗口。

输出**必须用 `WriteConsoleW` DllCall 直接写入**——`FileOpen("CONOUT$")`+`WriteLine` 因 File 对象内部缓冲、控制台不关闭不刷新而空屏。`SetConsoleTextAttribute` 按级别着色（ERROR红/WARN黄/DEBUG灰/INFO白）；打开时显示亮蓝横幅并回放 `RecentLines` 最近日志。

安全措施：X 按钮置灰、`SetConsoleCtrlHandler(NULL, TRUE)` 忽略 Ctrl+C/Break、`SetConsoleMode` 清除 `ENABLE_QUICK_EDIT_MODE(0x0040)` 并置 `ENABLE_EXTENDED_FLAGS(0x0080)`（否则点击控制台进入选择态、阻塞进程控制台 I/O 卡死 AFA）。

`AllocConsole` 失败（进程已有控制台，如从终端启动）→ 静默降级并**复位 `ConsoleEnabled=false`**（避免 `CloseConsole` 误 `FreeConsole` 脱离调用方终端）。`ConsoleTipShown` 内存标志控"当次会话仅首次"提示。

`DebugEnabled`（Important）经 `SettingsService.Initialize()` 接线**仅控制控制台**（`SetConsoleEnabled`，单源，勿重读 INI 造成双源）；`version_checker` 无 `IsDebugLogging()`/`DebugMode` 门控，`_Log` 直接写 `Logger.Info`——报文级日志要留在文件里就不能用 `Debug`。

## 配置存储、已提交配置与设置草稿

`base/config.ahk` 的 `Config` 只承担设置文件编解码、默认值、迁移、规范化与原子写入，不再持有全局配置工作副本。启动时 `SettingsService.Initialize()` 完成迁移与默认值准备后，调用 `Config.LoadSettings()` 取得一次性的显式值集并建立初始**已提交配置**；普通运行域不得调用该加载入口，只能查询已提交快照。`Config.SaveAllToIni(settings)` 与 `_PersistSingleValue(key, value)` 只接收调用方显式值，不再回写任何全局副本；旧 `Get*`/`Set*`/`Read*`、`All*`、`ReplaceWorkingCopy`、`SaveToIni` 与自定义按键工作副本 API 均已删除。`ReadStartupLanguage()` 仅供已提交快照建立前的单例提示预读。

**已提交配置**由 `SettingsService` 持有的 `CommittedSettings` 只读快照承载，包含热键、重要设置、自定义设置和自定义按键的深拷贝。`Initialize()` 在加载与迁移完成后建立初始快照；保存/应用成功后再按规范化后的值整体重建，校验或持久化失败不改动。`SettingsService` 每次替换快照时推进内部版本；保存/应用在 Critical 临界区内捕获草稿副本、基线快照与版本，确认后续行及最终提交前都校验版本；最终版本复核、持久化与快照换入在同一 Critical 临界区串行完成，拒绝确认期间或提交中被后台单键写入更新后的旧提交覆盖。单键写入只用 `WithValue()` 替换本次实际写入的键（`Frame`/`Frame155` 成对同步）；按键重置只修改窗口设置草稿，不替换已提交快照，未提交的窗口草稿不会进入快照。自动暂停与自动二倍速切换由 `SettingsService.ToggleAutoBeginSetting()` 按快照当前值取反并持久化，不接受调用方基准。快照只提供查询与只读拷贝（`GetHotkeys()`/`GetCustomSettings()` 返回克隆 Map），更新方法返回新实例。热键、时序、游戏监控、关卡守卫、更新与公告、游戏启动与随游戏自启、游戏按键映射和帧率识别均以只读快照为唯一运行来源；具体包括热键注册、切换键、失焦悬停、自定义按键编译执行、帧率与点击/过帧延迟、`BackCeaseOperations`、自动退出、自动开局暂停、自动开局二倍速、`InLevelGuard`、更新源/渠道/自动检查开关、Token 使用与校验、忽略的更新/公告版本、游戏路径/启动开关以及首选区服。主题初始模式、初始语言与调试控制台、启动时的 Token 日志脱敏/自启提示/热键冲突检查、诊断导出也读取同一快照。草稿写入不改变这些运行行为，成功保存/应用或单键写入后才按新值生效。

**设置草稿**由 `core/settings/settings_draft.ahk` 的 `SettingsDraft` 承载，覆盖热键、重要、自定义与自定义按键四组值。`SettingsService.CreateDraft()` 从当前已提交快照建立完整独立副本；`Clone()` 与 `GetHotkeys()`/`GetImportantSettings()`/`GetCustomSettings()`/`GetCustomHotkeys()` 均返回克隆，草稿编辑只改自身字段，规范化复用既有 `Config`/`Constants` 规则。`HasUnsavedChanges(committed)` 直接比较四组值与当前已提交快照（自定义按键忽略 `Index`），是窗口脏状态的唯一来源；`ValuesEqual()` 统一转字符串并区分大小写，兼容控件数值类型与已提交字符串的差异。`GuiManager._Draft` 是窗口会话持有的草稿：窗口创建/再次打开时从最新已提交快照派生（关闭后的窗口没有活跃草稿），所有控件初值、普通编辑、标签页设置、按键录制（`KeyBinder`）、自定义按键编辑（`CustomKeyEditor`）与热键冲突检测都只读写这份草稿；`Theme.Preview()` 仍只做临时显示预览。`GetDraft()` 仅在窗口需要刷新控件视图时返回当前草稿，不写已提交配置、磁盘或运行态。

保存/应用由设置窗口把 `this.GetDraft()` 直接传给 `SettingsService.Save(draft)`/`Apply(draft)`，不再通过命令事件；服务在短 Critical 临界区内克隆候选并捕获基线已提交快照与版本。返回 `confirmation_required` 时界面显示 `notices`，用 `MessageBox.Confirm` 收集选择后以 `ResumeSubmission(pending, accepted)` 继续同一次提交。提交依次执行服务端热键冲突校验、Token 验证与加密准备、路径检查、自定义按键参数校验、随游戏自动启动预检与确认，再进入 `_PersistDraft`；Token 验证失败、失效路径清理、启用随游戏自动启动审核提醒都只返回确认数据，用户拒绝或校验失败返回 `{success: false, status: "not_committed" | "confirmation_required", notices, ...}`，不改写窗口草稿（包括控件仍显示待提交值）、已提交快照、磁盘或运行态。成功后按规范化候选重建已提交快照，随后逐域执行显式运行态应用配置：全部生效返回 `success: true, status: "committed"` 与原有成功 `completionNotice`；任一域抛出异常则返回 `success: false, status: "committed_with_failures"`、`committed` 为新快照、`failedDomains: [{domain, label, message}, ...]` 与“设置已保存/应用，但部分功能未生效”的警告 `completionNotice`，不回滚磁盘或已提交快照。界面先显示结果中的前置 `notices`，再按当前已提交快照重建草稿和控件回显、重新按真实差异计算脏状态并处理保存隐藏/应用保留窗口，最后显示 `completionNotice`；部分失败时也不显示笼统成功，窗口自身回显/重建异常并入 `settings_window` 失败域。`Config.SaveAllToIni(settings)` 只接收显式值集；提交成功后只替换 `SettingsService` 持有的已提交快照，不再向 `Config` 同步任何内存副本。

**单键写入**：`SettingsService.UpdatePersistedValue(key, value)` 保留原有配置键写入与原子写盘流程，并返回包含 `success`/`committed`/`status`/`key`/`value`/`message`/`failedDomains` 的结构化结果。该入口进入时保存当前线程的 Critical 状态，在 `Critical("On")` 短临界区内从读取 `previousValue` 开始依次完成写盘、`_Committed` 更新并发布 `SettingsChanged`（窗口据此同步草稿，保持快照与事件顺序），退出时恢复原状态后显式执行运行态应用配置；`Config` 的写盘入口（`SaveAllToIni`/`_PersistSingleValue`）与 `CustomHotkeyStore.Save` 都保存并恢复调用前的 Critical 状态，保证嵌套调用不会提前解除保护。单键提交的 `status` 为 `committed`（全部应用配置生效）或 `committed_with_failures`（已提交但有失败域）；`committed` 表示已落盘并替换快照，`success` 仅在全部应用配置生效时为真，`failedDomains` 与保存/应用同形；应用配置失败不回滚快照与磁盘。单键入口只接受已知设置键（`Config.IsKnownSettingKey`），未知键返回 `not_written` 与“未知配置键：…”提示；不增加额外的取值格式校验，调用方只传既有设置键及其值。成功后仅用 `WithValue()` 替换已提交快照，并发布带 `key`/`value`/`previousValue` 的 `SettingsChanged`（`previousValue` 取写入前的已提交值，供窗口判断路径字段在写入前是否已有未保存草稿）；持久化失败不改已提交快照且不发布事件。应用配置完成后发布 `SettingsRuntimeApplyCompleted`（payload `{success, failedDomains}`），`failedDomains` 非空时由界面显示应用配置失败警告、自动开局开关的托盘正常反馈不再显示。设置窗口打开时由 `_OnSettingsChanged` 把普通字段的新已提交值写回草稿与控件；路径字段若写入前草稿值已不同于 `previousValue` 则保留草稿与控件，仅将已提交快照作为新的比较基线并重算脏状态；用户显式点击「识别游戏路径」并收到 `GamePathDetected` 时例外，用最新已提交路径覆盖窗口全部路径字段草稿（`GamePath` 已提交为空时使用识别路径），其他未保存草稿不受影响；窗口关闭时不保留草稿。自动开局开关由 `SettingsService.ToggleAutoBeginSetting()` 在与单键入口相同的短临界区内按当前已提交快照取反并返回结果，热键动作仅在全部应用配置成功时发布正常反馈；公告界面直接调用单键入口并在未写入时提示。单键入口与设置协调边界自身均不弹窗、不发托盘提示；保存/应用/取消/重置由 `GuiManager` 直接调用并显示返回结果中的确认与提示。

**提交后的运行态应用配置**：`SettingsService._ApplyRuntimeSettings(domains)` 按固定顺序逐域调用并捕获异常，默认域为 `theme → console → language → frame_rate → timing → hover → hotkeys → level_guard → game_state`，每个失败域记录 `{domain, label, message}` 并调用 `Logger.Exception()` 写入日志（含错误/文件/行号/堆栈），其余域继续执行；界面提示只列本地化失败域名称，原始异常文本仅写日志。`Logger.SetConsoleEnabled` 后核对实际控制台状态与输出句柄，无有效句柄时 `SetConsoleEnabled` 会复位控制台状态并按失败处理；`I18n.SetLocale` 返回 false 也按失败处理。启动只执行 `theme → console → language → timing → hover → level_guard` 子集；单键提交只应用与该键相关的运行域：`ThemeMode → theme`、`DebugEnabled → console`、`Language → language`、`PreferredServer → frame_rate → timing`、`Frame`/`Frame155`/`ClickDelay → timing`、`HoverOperate → hover`、`SwitchHotkey`/热键键 → `hotkeys`、`InLevelGuard → level_guard`、`AutoExit → game_state`，其余键不执行运行域应用配置，不触碰未保存主题预览、HoldGuard、注册表轮询与游戏运行记录；保存/应用执行默认全集；重置只修改窗口草稿，不执行运行态应用配置，也不结束主题预览。`HotkeyService.RefreshFromCommitted()` 汇总本轮关闭/注册热键与切换键的逐键异常，任一失败即抛出并保留其他键生效，供设置层记为 `hotkeys` 失败域。`GameFrameRate.Refresh()` 的预期回退（`expected=true`，游戏未运行/未安装等）继续发布 `ok=false` 供时序回退 60fps，不记为应用配置失败；其余识别失败或抛出异常通过 `LastRefreshError` 交给 `frame_rate` 应用配置层抛出汇总。`Theme.Refresh()` 在刷新期内把核心主题状态故障（系统应用主题读取、高对比度查询、主题画刷创建失败）记录到 `LastRefreshError`，`theme` 应用配置在 `Theme.Confirm()` 后检查并抛出；其余控件视觉样式、DWM、绘制等局部降级仍只记日志（`_WarnOnce`/`_InfoOnce`），不算应用配置失败。运行域不再订阅 `SettingsChanged`/旧 `SettingsSaved`/`SettingsApplied`/`SettingsReset` 来刷新缓存，`HotkeyService.RefreshFromCommitted()`、`TimingService.Refresh()`、`LevelDetector.SyncGuardSetting()`、`GameFrameRate.Refresh()` 全部由应用配置直接调用；`SettingsChanged` 只负责通知界面同步草稿，`SettingsRuntimeApplyCompleted` 只负责把单键应用配置完成事实（含 `success`/`failedDomains`）交给界面提示，`LocaleChanged` 只保留界面标题/状态栏提示，语言切换后的窗口重建由界面在提交结果后显式执行。下一次启动始终读取已提交的磁盘值，后续保存/应用仍执行全集、相关单键提交仍执行对应应用配置以重试失败域。

取消和关闭只丢弃窗口草稿并恢复主题预览，不再重载配置文件或刷新运行态：`SettingsService.Cancel()` 调用 `Theme.Confirm(已提交的 ThemeMode)` 并返回结构化结果；`GuiManager` 直接据结果用已提交快照刷新控件视图并隐藏窗口，`Hide()` 清空 `_Draft`。再次打开必然重新从最新已提交快照派生，旧草稿不会残留。

普通运行域不得读取配置存储加载入口或直接读 INI，只能查询 `SettingsService.GetCommitted()` 返回的已提交快照。热键注册、切换键、失焦悬停、自定义按键编译执行、帧率/点击/过帧延迟、自动退出、自动开局暂停/二倍速、关卡守卫开关、更新相关模块、游戏启动/路径识别/随游戏自启、游戏按键映射、帧率识别的区服选择、主题初始状态、调试控制台、启动收尾检查与诊断导出均按此读取。`Theme.Init()` 不再自行读配置，初始 `SavedMode` 由 `SettingsService.Initialize()` 在快照建立后传入 `Theme.Confirm()`；启动早期单例冲突提示早于快照，只经配置存储的 `Config.ReadStartupLanguage()` 预读语言。`Config.LoadSettings()` 只由设置协调边界在启动时调用一次建立初始快照，不再用于取消设置。

`Config.NormalizeCustomHotkeys(entries)` 是自定义按键类型/功能宽容校验与 `Index` 生成的唯一内存入口；建立已提交快照时经它生成已校验拷贝，运行时不再重读 `CustomHotkeys.json`。

`CommittedSettings.GetHotkeys()`/`GetImportantSettings()`/`GetCustomSettings()` 返回快照 Map 的拷贝供遍历——注意热键值仍是"真实键值"（`RealNewkeyFormat`），而 GUI 显示的是 `VirtualNewkeyFormat` 后的可读值。

**写入一律原子替换**：`SaveAllToIni`/`_PersistSingleValue`/`_WriteIniEntriesAtomic` 都先在**同目录临时副本**中完成全部写入，再用 `_CommitIniTemp`（`ReplaceFileW` + `REPLACEFILE_WRITE_THROUGH`，目标不存在时退化为 `FileMove`）替换正式文件；其中只有 `_WriteIniEntriesAtomic` 在写入前执行 `FileSetAttrib("-R")` 清除 `FileCopy` 继承的只读属性，`SaveAllToIni` 的完整保存路径没有这一步。失败路径的 `finally` 负责删除临时文件并复位 `IniFile`。原配置在提交前始终不变。

异常退出可能留下 `Settings.ini.bak-<tick>-<rand>`、`Settings.ini.tmp-<tick>-<rand>` 与 `CustomHotkeys.json.tmp-<tick>-<rand>`；`SettingsService.Initialize()` 启动时调用 `Config.CleanupStaleFiles()` / `CustomHotkeyStore.CleanupStaleFiles()` 按该命名模式清理（`CustomHotkeys.json.bak` 是损坏文件备份，不清理）。

**保存失败可回滚**：`SaveAllToIni(settings)` 通过 `ReplaceFileW` 的备份参数原子保留提交前的 Settings.ini，`SettingsService` 在 `CustomHotkeys.json` 也写成功后才删除该备份（`Config.DiscardIniBackup`）；后者写入失败时用备份原子替换回去（`Config.RollbackIni`），因此两个文件要么一起更新、要么都保持原状。回滚本身失败时保留备份并记录路径，提示用户配置可能已被部分修改。

计划任务不在文件事务内：保存前由 `SettingsService._SnapshotAutoStartState()` 从**已提交配置**读取开关与路径，自启应用后任何失败都用 `_RestoreAutoStart()` 把任务恢复到该状态；恢复任务走 `EnsureTask` 而不走 `Apply`，因为待恢复的路径可能刚被用户确认清除或游戏已卸载，不能再做存在性校验。待应用的自启开关与路径由 `_BuildAutoStartCandidate(draft)` 从本次提交的候选草稿显式收集并传给 `_ApplyGameAutoStart(candidate)`，其中路径经 `GameAutoStartManager.NormalizeConfiguredGamePaths()` 规范化、去重；`GameAutoStartManager.GetConfiguredGamePaths(settings)` 只消费调用方传入的设置快照，启动校准 `Reconcile()` 传入 `SettingsService.GetCommitted()`。任务恢复失败时提示用户重启 AFA，启动校准会再次对齐。

所有已配置的游戏路径（`GamePath` 与 `GamePath<Id>`）在写入 INI 前由 `SettingsService._NormalizeDraftGamePaths(draft)` 只规范化为候选草稿中的绝对长路径（与「随游戏自动启动」是否开启无关）；任务订阅仍会内部规范化并去重。保存/应用成功后 GUI 用提交结果里的已提交快照重建草稿并刷新全部控件，所以规范化路径（以及已确认清空的失效路径）会回显并成为新基线；保存失败时窗口正在编辑的草稿、磁盘与已提交配置都保持提交前状态。取消/关闭后再次打开从最新已提交配置派生；后台单键写入改变已提交快照时也按真实差异重算脏状态；`SettingsChanged` 过程中路径字段已有未保存草稿时保留草稿与控件，不被单次清理空值覆盖；但用户显式点击「识别游戏路径」并收到 `GamePathDetected` 时，界面用最新已提交路径覆盖全部路径字段草稿（`GamePath` 已提交为空时使用识别路径），其他未保存草稿保留。保存时提交当前草稿中的路径，取消则丢弃草稿并回到最新已提交值。

`Config.LoadSettings()` 读取热键串值时统一过 `_NormalizeHotkeyValue`；`SettingsDraft.SetHotkey`/`SetCustom` 复用同一规则——关键值形态一致，GUI 经 `VirtualNewkeyFormat` 显示且不会显示大写主键。加载与 `SettingsDraft.SetImportant` 都复用 `Constants.NormalizeThemeMode`，单键写盘也走同一规范化入口。

首次运行由 `_EnsureConfigFileExists()` 全量写入三组默认值（跳过 `GitHubToken`）；已存在的文件由 `_BackfillMissingCustomDefaults()` 只补缺失的 `[Custom]` 键——用哨兵值区分"键不存在"与"键存在但值为空"（`; __AFA_MISSING_KEY__`），避免把用户显式清空的配置重新写成默认值。

一次性迁移 `Config.MigrateHoverOperate()` 在 `Config.PrepareStorage()` 之后、`Config.LoadSettings()` 之前执行：旧版默认开启的失焦悬停热键会在升级后的首次启动写回 `[Custom] HoverOperate=0`，并在 `[OneShot]` 写 `HoverOperateReset=1`，两者经 `_WriteIniEntriesAtomic()` 原子替换。标记存在后不再重置；全新安装首启也写标记；写入失败时不写标记，下次启动自动重试，本次保持原值并告警。

**帧率双写**：`Frame155`（文本值，可为 `auto`）与 `Frame`（旧版索引 1~7）由 `SaveAllToIni` 在写盘时同步，`SettingsDraft.SetImportant` 在草稿中成对更新；`_PersistSingleValue` 只在 `key="Frame"` 时同时写两键（`key="Frame155"` 只写 `Frame155`）。调用方不要手动双写。`SaveAllToIni(settings)` 以显式值集中的 `Frame` 文本值写两个键，避免把旧索引/文本写错键。读取顺序 Frame155 → 旧索引转换 → 默认值（`_ResolveFrame`，默认 `auto`）。该值现在只表示帧率模式：`auto` 使用自动适配，其余为手动档位；老用户已有的手动值不会被自动改写，可自行切到「自动适配」。

`TrackChange()` 在检测控件变更时只把新值写入窗口设置草稿（确保切换标签页后编辑不丢失），不写配置存储或已提交快照。`SettingsDraft.SetImportant("Frame", value)` 在草稿内自动同步 `Frame155`，调用方无需手动双写。

`UpdateSource`（`"1"` = 国内源默认，`"2"` = GitHub）为 v1.5.6+ 新增的 Important 配置项。三组默认值仍分别来自 `_DefaultHotkeys`/`_DefaultImportant`/`_DefaultCustom`；启动加载时 `Config.LoadSettings()` 用这些默认值补齐显式值集，再由 `SettingsService` 纳入初始已提交快照。

`Settings.ini` 的键大小写规范化**只作用于热键串取值**（`[Hotkeys]` 全部键 + `[Custom] SwitchHotkey`）：单个 ASCII 大写字母主键规范化为小写并于启动加载时原子写回（如 `A→a`、`+C→+c`），命名键（`Space`/`CapsLock`/`F1`）保持既有拼写，`CustomHotkeys.json` 不改。`VirtualNewkeyFormat` 只负责可读显示，必须保留修饰键间的 `+` 分隔符。

## 单例互斥体（single_instance.ahk）

命名互斥体 `ArknightsFrameAssistant-Singleton`，`Acquire()` 成功即本进程为唯一实例。判定规则：`CreateMutexW` 返回 NULL（如跨完整性级别被拒）或 `GetLastError = 183`（`ERROR_ALREADY_EXISTS`）都视为"已有实例"——`GetLastError` **必须紧跟 `CreateMutexW` 读取**（中间插入任何 API 调用都会覆盖它）。`DllCall` 拿到的句柄不会被 AHK 自动回收，`Release()` 里显式 `CloseHandle` 并清零（幂等）。

**有意把控制权交给新进程前必须先 `Release()`**（托盘「重启AFA」的 `Reload()`、非管理员 `*RunAs` 提权重启两条路径）：新进程会在旧进程尚未退出时启动并重新 `Acquire()`，不释放就会被误判为重复启动而弹窗退出。

日志时机：`Release()` 由 `Bootstrap` 在最早期调用，早于 `Logger.Init()`（此时无文件可写，冲突提示只能走 `OutputDebug`），因此只在 `Release` 路径记 `Logger.Info`；提权路径若 Logger 仍未初始化会安全降级到 DebugView。

## State 类已删除
原运行时字段已收归唯一 owner：`CurrentDelay`/`ClickDelay` → `TimingService`；`InLevel` → `LevelDetector.IsInLevel()`；`GameHasStarted`/`ReadyForPause`/`BlackScreenDetected` → `GameMonitor` 私有；`HoverOperate` → `HotkeyService`；`StartedByGameAutoStart` → `AppContext`；`GuiWindowName` 删除。

## EventBus 事件命名约定（新代码必须遵守）

命令用 `XxxRequested`，事实用 `XxxChanged`/`XxxStarted`/`XxxCompleted`/`XxxAvailable`；每个事件只有一个发布者，payload 字段以代码内事件声明为准。少数旧名事件（如 `GuiUpdate*`、`HotkeyOff`、`SetSwitchKey`/`UnsetSwitchKey`、`KeyBindFocusCancel`）为兼容遗留，新代码不应继续使用。事件清单见 [reference.md](reference.md#eventbus-事件清单)。

## 游戏状态监控（game_monitor.ahk）

三合一监控，主轮询 `CheckGameStatus()` 启动时 200ms、检测到黑屏后 100ms、等待结束/超时复位为 400ms：

**① 自动退出**：`AutoExit` 为 `1` 时，所有受管客户端都退出（`GameClientRegistry.HasClients()`；枚举失败再兜底 `GameTarget.ProcessExists()`，避免误退出）且 `_GameHasStarted` 为真才 `ExitApp`。`AutoExit` 从 `SettingsService.GetCommitted()` 的已提交快照读取，不读 INI 也不读窗口草稿——草稿里改了未保存/应用不影响它；且从关到开的那一刻要重置 `_GameHasStarted`，否则应用设置后会立刻因"游戏曾运行过"的历史记录触发自动退出。

**② 自动开局暂停 / ③ 自动开局二倍速**：两者共用同一套进关检测状态机（黑屏 → Loading → 倍速按钮），任一开启即进入检测。**④ 按住开局暂停**（热键 `AutoBeginPauseHold`）复用同一套状态机的**后半段**：按下即直接进入「等待倍速按钮」（跳过黑屏/Loading），松手撤销。

- **配置来源**：主轮询、`ActionBeginPause` 与命中倍速按钮后的处理都从 `SettingsService.GetCommitted()` 读取当前快照（主轮询一次取快照后在同一轮复用）；草稿不生效，自动暂停/自动二倍速切换热键的单键写入成功后，监控下一轮即按新的已提交值判断。
- **黑屏**：17 点全屏采样（四角/四边/内部/中心各 5%、25%、50%、75%、95% 比例），纯黑 `0x000000` 容差 10，**允许 1 个点不命中**（游戏鼠标会遮住一个点），连续 4 个不命中即提前放弃。命中后挂一个 8 秒一次性超时（`_ScheduleTimeout(-8000)`）并把轮询压到 100ms。
- **Loading**：三条水平扫描线（右下 Loading 文字 / 底部中央 / 屏幕居中）先在第一扫描线（右下 Loading 文字）排除红 `0xA60000`、蓝 `0x0070a3` 两种进关按钮（命中即放弃本次检测），再要求三线全白 `0xFFFFFF`（容差 0）→ 进入等待倍速按钮阶段，延迟 2 秒调度 `ActionBeginPause`。
- **等待倍速按钮**：`ActionBeginPause` 起一个 `PauseWaitIntervalMs`(30ms) 的自排程定时器状态机，硬超时 `PauseWaitTimeoutMs`(8000ms)。**这里原本是 `while(true)` 忙等**（无 Sleep、无超时）：忙等期间主线程被占满、`HotIf` 求值全部排队，系统据此累计低级钩子超时并最终静默摘除键盘钩子（表现为所有热键失效）——改成"每拍只做一次小区域 `PixelSearch` 后立即返回"正是为了把主线程让出去。常规路径每拍遇到三种情况都会结束等待：游戏窗口消失、游戏已切出前台（与 `CheckGameStatus` 的前置条件一致，继续等等于对着遮挡窗口做像素判断，既可能凭空注入一次暂停也白占主线程）、超时。
- **按住开局暂停（Hold 路径）**：`HotkeyActions.ActionBeginPauseHold` 按下 → `GameMonitor.BeginPauseHold()`：置 `_ReadyForPause` 并起同一套状态机（不做黑屏/Loading 前置；`_HoldNoDeadline` 期间**不判超时**，以松手为界），松手经 `HoldGuard.RegisterTail` → `EndPauseHold()`。三条必须保持的语义：① 松手时若接管前常规路径**本就在等待**（`_HoldKeepNormalWait`），保留它继续等，否则立即 `_ResetPauseWait()` 取消；② 命中时 `forcedPause` 生效——忽略 ② 的开关、且**代理指挥也保持暂停**（常规路径此时会取消暂停）；③ 每拍用 `HoldGuard.IsHolding()` 兜底：按下与松开几乎同时到达时收尾回调来不及注册，靠按住周期状态取消，避免识别无限跑。绑定为滚轮时没有松开事件，改走"按一次触发 + 常规 8s 超时收尾"（`BeginPauseHold(false)`）。
- **代理指挥识别**：命中倍速按钮后先按需暂停，再**后置**做代理识别（`TakeOver1/2/3.png` + `*90` 容差；右侧边缘命中 **且**"手"图标也命中才算代理）——后置是为了压低暂停延迟。判为代理则取消暂停（**按住触发时例外：保持暂停**）；自动二倍速在非代理时盲切一次倍速（进关默认 1 倍速），代理作战沿用游戏自动节奏不干预。
- 所有像素/图像搜索走 `Safe*` 包装（窗口/桌面不可用时按未命中，不抛 `OSError`）。像素检测前临时 `SetThreadDpiAwarenessContext(-3)`，**必须在 `finally` 里还原**原上下文（该切换只为本段像素检测服务，不影响 GUI 主窗口的 DPI 基准）。

## 游戏帧率自动识别（game_frame_rate.ahk）

`GameFrameRate` 是「游戏内帧率」的唯一来源：启动时识别一次，之后由 `ForegroundClientChanged`/`GameClientsChanged` 事件、设置保存/应用成功与 10 秒轮询（与 GameKeys 一致）触发重算，结果变化才发布 `GameFrameRateChanged`。

- **启用条件**：`TimingService.Refresh()` 从 `SettingsService.GetCommitted().GetImportant("Frame")` 判断，`auto`（GUI「自动适配」）时才使用本模块的识别结果；手动档位时按所选档位用 `Constants.DelayForFrameText()` 换算，本模块仍会照常识别与记录日志（不改变手动延迟）。点击延迟同样从已提交配置的 `ClickDelay` 刷新；草稿中的帧率或延迟修改不触发 `Refresh()`。
- **数据来源**：游戏 Unity PlayerPrefs 的 `common_setting_*`（REG_BINARY，hex→UTF-8 JSON）中的 `fpsStrategy`（0/1/2 → 30/60/120fps）与 `enableVSync`（1 开启）。已知全名 `common_setting_h2012961537` 优先，其后按前缀枚举其余候选并逐个校验字段（值名后缀可能随游戏版本变化）；只比较这两个字段（值里还有音量等无关字段，不能比较原始 hex）。
- **垂直同步开启**（`enableVSync=1`）时忽略 `fpsStrategy`，按游戏窗口所在显示器的当前刷新率取实际帧率：`DisplayInfo.GetRefreshRate(hwnd)` 走 `MonitorFromWindow` → `GetMonitorInfo` → `EnumDisplaySettings`（`dmDisplayFrequency`），失败回退主屏 `GetDeviceCaps(VREFRESH)`；多显示器/虚拟显示器环境必须按窗口取，不能取主屏或 WMI。
- **区服**：跟随当前客户端——前台客户端 → 运行中客户端（优先本次运行上次活动区服）→ 可用的已提交 `PreferredServer` → 可用的本次运行上次活动区服 → 已安装区服（按 `ServerProfile.Order` 找存在注册表根者）→ CN；首选/上次活动区服在注册表根不存在时不会截断后续回退；切换客户端后重算，保存/应用后立即 `Refresh()`。上次活动区服由 `GameClientRegistry.LastActiveServerId` 在进程内记忆（`GetLastActiveServerId()` 读取），不写入设置草稿、已提交配置或磁盘；旧 `[Main] LastActiveServer` 键仅为配置兼容保留，运行时不再读写。`GameKeys` 的映射选择同样以前台客户端 → 有对应按键映射的首选区服 → 有映射的上次活动区服 → 有映射的已安装区服（按 `ServerProfile.Order`）→ CN 解析，不因失效的首选区服直接退到 CN。
- **失败回退**：任何一次识别失败都发布 `ok=false`；「自动适配」模式下 `TimingService` 立即回退 60fps（`Delay60`），成功后自动恢复。日志只在结果变化时记录一次；**游戏未运行/未安装（拿不到窗口或注册表根）属预期状态**，用 `Info` 记录（不写入 critical 日志），只有 `common_setting` 值缺失、字段非法、刷新率读取失败等异常才用 `Warn`。
- **GUI**：常规作战/快捷操作/卫戍协议/自定义按键页显示「游戏内帧率」下拉框，首项为「自动适配」（默认）并带两条模式提示；识别结果除日志外不在界面展示。

## 双源更新与自动降级

更新系统支持 GitHub API 和国内源（腾讯云 COS+CDN）两源，`UpdateSource` 选首选源，失败自动降级备选源（`token_invalid`/`rate_limited` 静默降级）。版本检查只读取轻量版本清单：国内源用 `/stable/latest.json`、`/beta/latest.json`（`version`/`downloadUrl`/`sha256`/`date`），缺失或无效时回退旧版 `version.json`；GitHub 正式版用 `/releases/latest`，测试版用 `/releases?per_page=100`，并按 `Link` 响应头的 `rel="next"` 逐页取完所有 releases 后找最高 SemVer（任一页失败则本次检查失败，不使用部分结果）。旧 `version.json`（含全量 `releases`）继续保留给旧客户端。日志只在更新弹窗将展示或用户点开公告且缓存未覆盖目标版本时按需获取，来源跟随实际更新源（失败换另一源），不再随每次检查下载；GitHub 日志同样逐页读取。发布 Action（`.github/workflows/release-sync.yml`）自动同步 exe、旧 `version.json`、轻量清单与全渠道共用的 `/changelog.json` 到 COS。

GitHub 两个检查路径都用 `ETag`/`If-None-Match` 条件请求：正式版与测试版分别把 ETag 和上次检查结果缓存在 `version_cache.json`、`github_releases_cache.json`；内容未变化时服务端返回 304 并复用上次结果，有新内容时才读正文。测试版在 200 时按 `Link` 的 `rel="next"` 读完全部分页后再选最高 SemVer，304 则复用上次跨页聚合的结果。GitHub 测试版 200 响应中的全量 releases 不直接落盘；只有本次结果确实要展示更新弹窗时，才随检查结果交给 `ChangelogChecker` 写入本地公告缓存并复用，已是最新或因忽略版本不展示时丢弃。

更新检查、更新源/渠道选择、自动检查开关、GitHub Token 使用与验证、忽略更新/公告版本均从 `SettingsService.GetCommitted()` 读取。`GitHubTokenService` 的验证缓存绑定实际验证通过的 Token 值（`IsValidated(token)`），草稿 Token 的验证结果不会被误用于旧 Token，网络请求只使用本次检查的已提交 Token 或设置保存时显式传入的待校验 Token。自动检查发现已是最新时清除忽略记录、用户忽略版本经 `SettingsService.UpdatePersistedValue()` 单键写入，关闭公告由 `ChangelogUI` 直接调用同一命令并在失败时提示；写入失败不改动已提交快照。保存/应用后，下一次检查或公告判断使用新的已提交值。

单次更新检查固定使用 `Updater._DoCheck()` 开始时捕获的已提交快照：该快照贯穿 `VersionChecker.Check()`、Token 验证、每个源的重试、`rate_limited`/`token_invalid` 静默降级，传入 `ReleaseRepository.CheckGithub(localVersion, committed)` / `CheckDomestic(localVersion, committed)`，请求不再在重试间隔中混读新提交的渠道或 Token。检查结果带实际提供更新的 `source`（`github`/`domestic`），并随 `UpdateAvailable` 携带本次设置快照到下载流程；下载重试耗尽时 `_GetFallbackDownloadInfo()` 按**实际失败来源**选择另一源，并用同一快照执行备选源检查，所以首选源失败后由备选源提供的下载，若备选源也失败会真正回退回首选源。

**v1.8.1+ 双源 SHA-256 下载校验**：`expectedHash` 从版本检查结果一路透传到 `downloader`，下载完成后用 `_GetFileSha256`（分块流式 `CryptHashData`）校验，不匹配则删除文件并弹窗中止（防篡改）。GitHub 源从 asset 的 `digest` 字段（`sha256:<hex>`，正则限定 `"name":"AFA.exe"` asset）提取；国内源从 `latest.json`（回退时 `version.json`）的 `sha256` 字段提取。`version.json` 的 `sha256` 由发布 Action 计算写入；新版轻量清单的 `sha256` 必须是 64 位十六进制，否则视为无效并回退旧 `version.json`。跨频道同步 `latest.json`/`version.json` 时，其他频道的 `sha256` 取对应 release asset 的 `digest`，不能用空值覆盖。

## 更新渠道

`UpdateChannel` 设置为 1（正式版）或 2（测试版），版本检查器据此选择检查 stable releases 还是包含 pre-release。GUI 通过下拉框切换，默认正式版。

## 配置文件

INI 格式，四个 Section：`[Hotkeys]`、`[Main]`、`[Custom]`、`[OneShot]`。`[OneShot]` 只存一次性动作标记（每个动作一个键，值为 `1`），不属于用户设置，保存流程不得删除该 section。`GitHubToken` 使用 Windows DPAPI（`token_protector.ahk` 的 `TokenProtector` 类）按当前 Windows 用户加密，加密值存于 `[Main]` 的 `GitHubTokenProtected` 键（带 `dpapi:v1:` 前缀），读取经 `_ReadGitHubToken()` 解密。旧版明文 `GitHubToken` 键在启动时自动迁移为加密格式并删除明文（迁移失败会保留原配置并提示恢复写入权限）。

**迁移与解密失败的两条硬约束**：① 迁移必须"先 `IniWrite` 加密值 → 回读校验一致 → 再 `IniDelete` 明文"，中途失败不得丢数据；② `TokenStorageStatus = "decrypt_failed"` 时**禁止用空值覆盖**仍可能可恢复的原加密配置——`PrepareGitHubTokenForStorage` 负责拦截，`SaveAllToIni` 与 `_PersistSingleValue("GitHubToken", …)` 都经它获得同一保护，缺一处就会让用户一保存就永久失去 Token。状态取值 `ok`/`migration_failed`/`cleanup_failed`/`decrypt_failed`，提示文案由 `GetTokenStorageWarning()` 给出。

## 数据文件

`%AppData%\ArknightsFrameAssistant\PC\changelog.json` 存最近一次按需获取的完整发布内容（`versions` 数组，只留 `tag_name`/`date`/`body`）；由 `ChangelogChecker.SaveCachedReleases()` 写入、`ChangelogChecker` 读取。更新弹窗需要且缓存未覆盖 `remoteVersion` 时、以及用户点“更新公告”且缓存未覆盖当前版本时才会联网获取（GitHub 按需 `/releases`，国内源 `/changelog.json`，失败换源），以 `remoteVersion` 是否在缓存中判定覆盖，同版本事后修订不刷新。启动自动公告只展示覆盖当前版本的缓存，不联网；缓存缺失或不覆盖时不自动拉取、不自动弹窗，用户点开“更新公告”才按需获取。日志获取失败不阻断更新提示与下载。

## 随游戏自动启动（game_auto_start.ahk）

机制：开启 Windows **进程创建成功审核**（子类别 GUID `{0CCE922B-…}`）+ 注册按安全日志事件触发的计划任务，事件 4688 命中 `NewProcessName` 时以 `--game-autostart` 拉起 AFA。以下五条是"改了就不工作"的点：

- **事件订阅必须同时匹配当前用户 SID 与 SYSTEM SID**（`S-1-5-18`）：启动器可能在系统上下文拉起游戏，此时 4688 的 `SubjectUserSid` 是 SYSTEM，只匹配当前用户则任务永不命中。
- **路径要注册三个变体**：配置路径 / 盘符真实路径 / NT 设备路径。`GetFullPathNameW`、`GetLongPathNameW` **都不解析 reparse point**（junction/符号链接），而 4688 的 `NewProcessName` 是内核解析后的路径——故 `_ResolveFinalPath` 用 `GetFinalPathNameByHandleW`（`CreateFileW` 不带 `OPEN_REPARSE_POINT` 才解析到最终目标；`dwFlags=2` 取 NT 形式）。变体按原样去重，**大小写差异保留为独立变体**以覆盖事件记录的差异。
- **多路径必须在同一个 `Select` 内用 `or` 连接**，保持 `Triggers.Count == 1`（多 trigger 语义不同）。
- **仅错误 1450（`ERROR_NO_SYSTEM_RESOURCES`）做 250/750ms 两次退避重试**；审核在短事务内完成并在 `finally` 恢复令牌权限原状态。
- **`Disable()` 只删计划任务，不关审核**（有意保留）；任务按 SID 独立命名；主体用 SAM 兼容账户名（SID 仅用于事件过滤与任务隔离），注册用 `6=TASK_CREATE_OR_UPDATE` + `3=TASK_LOGON_INTERACTIVE_TOKEN` 且**不传用户名密码**。任务语义一致时不重写。
- **校准比较主体时以任务 XML（`Definition.XmlText`）中 `<UserId>` 的 SID 为准**：COM `Principal.UserId` 读回的是不带计算机名的裸用户名，用户名与计算机名相同时 `LookupAccountNameW` 会把它解析成机器域 SID（`SidTypeDomain`），导致每次启动都误报 `principal_user` 漂移并重写任务。XML 取不到 SID 时才回退到按账户名解析，回退路径对裸用户名先查 `计算机名\用户名`、查不到再查原名（兼容域账户），两次都只接受 `SidTypeUser`。

## cmd `chcp 65001` 批处理陷阱

（`self_replacer.ahk`）

cmd 按当前控制台代码页解析批处理文件，中文 Windows 默认 GBK。在**批处理内部**执行 `chcp 65001` 会触发 cmd 重读文件并**错位解析中文行**，报 "is not recognized" 乱码错误（如 `'�我'`）。**触发需同时满足**：行以多字节中文字符结尾（cmd 会把行尾换行符吞进上一个多字节字符）。

已实测规避方式：每行以 ASCII 结尾（如 `...`，与 `正在等待程序关闭...` 风格一致）、中文块前插 ASCII 分隔行、或把中文内容合并成单行。

彻底修复需权衡：在 cmd 命令行前置 chcp（`cmd /c "chcp 65001 >nul & call 批处理"`）会引入 `cmd /c "..." & ...` 命令行签名、增加杀软误报风险（反误报优化所忌）；批处理改 GBK 编码则 update 日志变 GBK（LogExporter 按 UTF-8 读取会乱码）。因此保留 `Run batchFile` + 内部 chcp，用 ASCII 行尾规避。

## GitHub Action 发布同步

`.github/workflows/release-sync.yml` 监听 Release 发布事件，将 `AFA.exe`、旧 `version.json`、轻量清单 `stable/latest.json`/`beta/latest.json` 与全渠道共用的 `changelog.json` 上传到 COS，并刷新这些路径的 CDN 缓存。`.github/scripts/build_version_json.py` 构建含全量 releases 历史的旧 `version.json`、只含版本字段的轻量清单（紧凑 JSON）和只含 `tag_name`/`date`/`body` 的共享日志，处理首次初始化（COS 上无文件时自动创建），支持 stable/beta 双通道独立 `version.json`。Action 需要 5 个 GitHub Secrets（`COS_SECRET_ID`/`COS_SECRET_KEY`/`COS_BUCKET`/`COS_REGION`/`CDN_DOMAIN`）。`release-sync.yml` 不在 `.gitignore` 中，会被 git 跟踪。发布时对 `AFA.exe` 计算 sha256 写入 `version.json`（`--sha256` 参数）；**GitHub Actions step outputs 大小写敏感**——输出键名须用小写 `sha256`，否则引用为空。发布脚本收集的 GitHub release assets 需带 `name` 与 `digest`，供跨频道同步时写入 `sha256`；`github_releases` 数据不可用而走 COS 回退时，合并当前/另一频道旧 `version.json` 与旧共享日志，不能缩小已有历史。
