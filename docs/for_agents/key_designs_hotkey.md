# 关键设计：热键、注入与游戏识别

> AGENTS.md 参考资料分册。AGENTS.md 只保留其中**必须遵守的铁律**（[铁律速查](../../AGENTS.md#铁律速查新代码必须遵守)），本文件保留完整机制、历史与理由。
> 涉及本域改动时读本文件；纯查「能不能这么写」看 AGENTS.md 铁律速查即可。

## 多区服与热路径预算

`GameTarget` 是“目标游戏窗口”的唯一 owner，禁止在热键/监控路径再直接写 `ahk_exe Arknights.exe`（宽松回退集中在 `GameTarget`）。热键触发路径只允许 O(1) 内存查表 + 最多 2 次轻量 Win32 调用（`GetForegroundWindow` / `GetWindowThreadProcessId`）；`ProcessGetPath`、WMI、`RegRead`、`PixelSearch`、文件 IO 一律走定时器慢路径。`GameClientRegistry` 维护 PID→区服缓存并由 `GameMonitor` 的轮询刷新；`GameKeys` 按前台区服取映射，拦截正则为所有已安装区服并集。

### 区服识别要点

- **BILI（哔哩哔哩渠道，serverId=`BILI`）与 CN 共享 company/product（`HyperGryph\Arknights`）→ 注册表根与游戏内按键设置完全相同**，仅安装目录特征（`Arknights bilibili`，布局 `games\Arknights\Arknights.exe`，见 `ServerProfile.ScanPaths`）可与 CN 区分。
- **CN 官服自身也有 `games\Arknights\Arknights.exe` 布局**（如 `E:\Hypergryph Launcher\games\Arknights\Arknights.exe`）。
- **XelLauncher「硬链接共享运行环境」**（`.xel-linked-runtime`，识别优先级最高）：目录形如 `<物理安装父目录>\.xel-linked-runtime\<GameId>\<sharedRootId>\<渠道>\Arknights.exe`，渠道段取自 `GameChannelCatalog.Channel`（`Official`→CN / `Bilibili`→BILI）。硬链接只共享 `Arknights_Data` 下内容一致的资源，`Arknights.exe` 与 SDK/config 等渠道差异文件仍按渠道独立，**故运行目录归属只取决于渠道段，与祖先目录叫什么无关**——只按**固定位置**取段（容器段之后第 3 段），**不做全路径子串匹配**：物理安装为 B服 时其父目录名必然含 `Arknights bilibili`，子串匹配会把官服渠道的运行目录误判成 BILI，而 CN 与 BILI 的 app.info 同为 `HyperGryph/Arknights`，靠 app.info 兜底也区分不了。渠道段缺失或段数不足时返回 `""`，回落既有识别链。
- **传统切服（XelLauncher 关闭硬链接）**：两个渠道共用同一物理安装目录，切服只就地覆盖渠道差异文件、目录名不变（仍是 `Arknights Game`），此时按"安装位置"识别只能得到 CN。`_DetectDeployedChannel` 用**两侧互斥的权威特征文件**回答"当前部署的是哪个渠道"：官服 `hgsdk.dll`；B服 `PCGameSDK.dll` + `BLPlatform64` 目录（**不用**两服共有的 `U8SDK.dll`/`U8CoreUI.dll`/`u8_channel.dll`/`config.ini`）。两侧同时命中（目录被改坏）时不猜测，返回 `""` 交回目录特征判定；该探测**只在目录特征判定为 CN 时**执行，不参与其他区服判定。
- **TC（繁中服，serverId=`TC`）的运营方为 Gryphline，company/product = `Gryphline\Arknights_TC`**（取自游戏本体 `Arknights_Data\app.info`，实测对应 Unity persistentDataPath `AppData\LocalLow\Gryphline\Arknights_TC`）。
  - `Company` **必须**保持 app.info 的拼写 `Gryphline`、不可沿用启动器的全大写——实测本机 `HKCU\Software` 下 `Gryphline`（游戏：`Arknights_TC`/`sdk_data`）与 `GRYPHLINK`（启动器：`Launcher`）两个键**并存**，且注册表查找**精确拼写优先**：`…\GRYPHLINK\Arknights_TC` 读不到、`…\Gryphline\Arknights_TC` 可读，拼错等价于把 TC 判成未安装。
  - TC 客户端未改键前只写 `KEYBOARD_SETTING_DISPLAY_*`、没有 `KEYBOARD_SETTING_V2_*`；`GameKeys` 的已知键回退会读到 DISPLAY 并解析出 0 条映射 → 用默认按键且不弹「读取失败」警告，**属预期**（映射行里这些功能会标 `(默认)`）。
  - 安装布局为 `…\GRYPHLINK\games\Arknights_TC\`。

### 扫描范围限制（所有区服共有）

`_FindServerPath` 不做递归：它从每个固定盘根按 `profile.ScanPaths`（缺省 `<DirectoryHint>\Arknights.exe`）尝试盘根、`YostarGames`/`Hypergryph Launcher`/`GRYPHLINK` 目录及其下的 `games\`；启动器装在更深层级如 `D:\Tools\GRYPHLINK\` 时扫不到。且**整盘有界递归曾在多区服版本试过后回退**：深层路径仍未识别且「识别游戏路径」界面卡死，见 `test/archive/finished_test_multi_server_and_i18n.md` 问题7。该情形靠启动一次游戏由进程路径识别，或手动填「游戏路径」后由启动迁移写入 `GamePath<Id>`。

### Map 枚举顺序陷阱

**AHK v2 `Map` 的 for 枚举顺序是哈希序而非插入序**（实测 `Profiles` 枚举为 `BILI→CN→EN→JP→KR`）：涉及“谁优先命中”的遍历（app.info / 注册表兜底匹配）**必须走 `ServerProfile.Order` 显式顺序**（CN 在 BILI 之前，否则官服 `games\Arknights` 布局会被误判为 B服，issue #329）；切勿依赖 `Map` 插入顺序或用 `for k,v in Profiles` 推导优先级。

### 新增区服需同步

新增区服需同步：`ServerProfile.Profiles` **与 `ServerProfile.Order`**、`Config._DefaultImportant`/`Constants.ImportantNames`（`GamePath<Id>` 持久化键）与四个 locale 表的显示名，并避免在调用点硬编码区服 id 列表（统一用 `ServerProfile.Ids()`）。

## 热键注册与拦截

用 `HotIf(HotkeyContext)` 回调（`core/hotkey/hotkey_service.ahk` 顶部）限制热键作用域：

- 鼠标键/滚轮（LButton/RButton/MButton/XButton1/2/Wheel*）返回 `IsMouseInClient()`（悬停在游戏窗口上才触发，修复窗口外任务栏/桌面点击被吞）。
- 键盘键返回 `WinActive("ahk_exe Arknights.exe")` **或** `IsMouseInClient()`（#213：游戏失焦时鼠标悬停游戏窗口也能操作，动作层负责激活游戏；该失焦悬停路径受「其他设置 → 自定义」分类的开关 `HotkeyService.GetHoverOperate()` 门控，保存/应用后生效，关闭后键盘键仅活动窗口触发，鼠标键/滚轮不受影响）。`_HoverOperate` 缓存只由已提交快照在启动、保存、应用或单键写入 `HoverOperate` 后写入，设置窗口草稿中的勾选不改变它。启动时 `Config.MigrateHoverOperate()` 执行一次性重置：旧版默认开启用户的 `[Custom] HoverOperate` 写回 0，并在 `[OneShot]` 写 `HoverOperateReset=1`；标记存在后不再重置，用户可在「其他设置 → 自定义」分类重新勾选，勾选时先弹一次风险确认（接受后本次运行不再询问；选“否”则本次不开启）。

**动作包装**（#213，`_WrapAction` 于 `_RegisterOne` 注册时套用）：主热键与 OnUp 型动作执行前 `WinActivate` 游戏 + `WinWaitActive`（超时 `HotkeyService.ActivateTimeoutMs`=200ms 则跳过动作，避免按键发往非游戏窗口），激活后不恢复原窗口（焦点留在游戏）。`noActivate=true` 的动作**只执行、不切换焦点**（全局组的开局开关/按住开局暂停/方案切换/游戏音量在失焦悬停时也会触发，但它们不需要游戏前台，抢焦点反而打断用户当前操作）；守卫补发 Up 变体（`ActionUpForward`）与 SwitchKey 切换键**不包装**。

拦截正则通过 `GameKeys.GetInterceptPattern()` 动态生成——从注册表读取所有游戏按键 + `Escape|RButton|MButton`。AFA 热键绑定的按键若匹配拦截正则，不加 `~` 前缀（阻止原键传递到游戏），否则加 `~` 前缀（透传）。**down 与 Up 两个变体的 `~` 必须一致**（非拦截键注册 `~X Up`）：不带 `~` 的 Up 变体是「吞键型」，会让 AHK 把该键的 down 也一并吞掉（详见下节）；拦截键两侧都不带 `~`，由透传层补发。用户自定义游戏按键后，轮询检测到注册表变更自动重建热键，拦截列表随之更新。

**热键分组**：四组热键：CombatHotkeys（常规作战）、QuickHotkeys（快捷操作）、StrongHoldHotkeys（卫戍协议）、GlobalHotkeys（全局）。按标签页启用对应组（常规/快捷页启用 Global+Combat+Quick，卫戍协议页启用 Global+StrongHold）；GlobalHotkeys 是**跨功能页组**——`EnableByTab` 无条件 `EnableGroup(Constants.GlobalHotkeys)`，因此三个功能页下全局热键都生效。全局组当前含三个开局相关热键（`AutoBeginPauseSwitch`/`AutoBeginSpeedSwitch`/`AutoBeginPauseHold`，展示在「特殊操作」页）、方案切换热键（`TogglePlan`）与三个游戏音量热键（`VolumeUp`/`VolumeDown`/`VolumeMute`），全部 `noActivate=true`；方案切换键通过 `PlanToggleRequested` 请求 `HotkeyService` 重建热键组，服务发布带 `source: "hotkey"` 的 `HotkeyGroupChanged` 由 GUI 同步当前页和模式提示，分组重建会清空 `HoldGuard`，方案切换键另以物理松开闩锁防止按住时自动重复切回；「启用/禁用热键」快捷键（SwitchHotkey）同属全局生效，但它存于 `[Custom]` 配置、由 `SetSwitchKey()` 单独注册且不进 `ActiveHotkeys`（热键关闭后仍须可用），因此不放进 Schema。热键、切换键与自定义按键注册只遍历已提交快照；草稿中新增、改绑、删除或切换类型/功能不会触发重新编译或注册，保存/应用成功后才重新注册。专项说明见[游戏音量热键](#游戏音量热键)。自定义按键按「按键类型」并入既有组（global 类型在任一标签下都由 `_EnableCustomGroup("global")` 注册、combat/quick 并入常规组、strongHold 并入卫戍组）；「自定义按键」与「特殊操作」标签页为管理型（切到这两页不切换热键组，`HotkeyService._HandleActiveTabChangeRequested` 对 `other`/`customKeys`/`specialOps` 直接返回，`GuiManager.LastActiveTab` 也不记录它们），因此切到管理页时全局热键保持上一功能页的启用状态。自定义按键**不进** `HotkeySchema.Items`（条数运行时可变），其类型 → 生效组 / 是否受守卫的映射只在 `HotkeySchema.CustomTypeProfiles` 定义。`ActionCallbacks` 数据化（`{Fn, Guarded}`）声明守卫标志，为守卫拦截键注册 Up 变体补发透传。

**保存生命周期**：`SettingsService` 在保存/应用通过全部校验与确认后发布 `HotkeyOff`/`UnsetSwitchKey`（Legacy），并在实际提交前发布 `SettingsSaveStarting`；持久化成功后由设置提交后的应用配置流程显式调用 `HotkeyService.RefreshFromCommitted()`（`EnableByTab` + `SetSwitchKey`，读取新的已提交快照；本轮逐键关闭/注册异常会汇总并在末尾抛出，由设置层记为 `hotkeys` 失败域；提交前 `HotkeyOff` 关闭失败的绑定保留在 `ActiveHotkeys`，提交后由 `RefreshFromCommitted()` 重试，仍失败则汇入该失败域，`HotkeyState` 为否时也清理残留），不再订阅 `SettingsSaved/Applied/Reset`。单键提交不重建热键，只有写入 `SwitchHotkey`/热键键时才执行热键应用配置（避免清掉正在进行的 HoldGuard 状态）；悬停由单独的应用配置调用 `SetHoverOperate`。保存/应用持久化失败时由 `_CommitSubmission` 调 `HotkeyService.RestoreAfterSaveFailure()`，按当前已提交配置重建热键，避免保存失败后热键一直关闭；成功提交后应用配置失败不回滚快照，记为 `hotkeys` 失败域，后续提交重试。`HotkeyState` 为否（用户主动禁用）时只恢复 SwitchHotkey。

## 游戏内嵌网页窗口（附加窗口）

（`core/game/game_client_registry.ahk` + `base/game_target.ahk` + `base/hotkey_schema.ahk` + `core/hotkey/hotkey_service.ahk`）

游戏内的网页界面（罗德岛通讯频道、游戏公告等）由游戏启动的 `PlatformProcess.exe` 承载，窗口挂在游戏窗口下、随主窗口移动，使用上就是游戏 UI 的一部分。`GameClientRegistry` 在仲裁前台客户端时把它纳入模型：

- **归属识别**：按「父进程 PID 属于某个游戏客户端」+「窗口根所有者就是该客户端主窗口」确认归属（`AdditionalWindowGamePid`）；识别不到时行为与未支持前完全一致。
- **前台归属**：识别成功后 `ForegroundPid` 仍记为该客户端，`GameTarget` 继续绑定其主窗口，并登记「附加窗口」（`SetAdditionalSurface`/`AdditionalHwnd`）。进出网页不改变前台客户端，`ForegroundClientChanged` 不抖动；`GameTarget.IsActive()`/`IsForegroundCached()` 保持严格（只认主窗口），自动开局暂停/二倍速与关卡检测在网页前台时按切出处理。

**热键作用域**：`HotkeyContext` 判断当前前台是附加窗口时，只放行 `HotkeySchema` 中标记 `additionalWindow` 的动作所绑定的键（注册时按 `SurfaceKeyName`——去掉 `~`/`$` 行为前缀、保留修饰符——登记到 `HotkeyService.AdditionalSurfaceKeys`；不能按 `PureKeyName` 归并，否则 `F8` 与 `^F8` 会互相放行），其余键不触发、原样透传给网页。**例外**：全局「启用/禁用热键」开关由 `SetSwitchKey` 单独注册、不经过 `_RegisterOne`，`HotkeyService.IsAdditionalSurfaceKey` 额外放行它（按 `SurfaceKeyName` 比对 `_SwitchKey`），否则网页里没法关掉热键。放行键沿用项目原有拦截规则：匹配 `GameKeys.GetInterceptPattern()` 的键（Esc、RButton、MButton 与所有游戏按键）被吞并由动作层合成，未匹配的键透传后叠加动作。

**动作语义**：动作层不感知窗口，`ActionBack` 与游戏主窗口共用同一套 ESC 下发逻辑，返回效果与游戏内原生 Esc 一致（多层级窗口退回上级菜单，最后一层关闭窗口）。标记 `additionalWindow` 的动作在附加窗口执行时**不得激活主窗口**：合成的 Esc 会发给当前前台窗口，一旦先 `WinActivate` 主窗口，Esc 就落到主窗口、页面不返回（已实测）。该限制写在 `_WrapAction` 的激活条件里，不能删除。

**中键与自动滚动**：中键是硬编码拦截键，网页内命中白名单时物理中键被吞，页面不会进入中键自动滚动状态（该状态下 Esc 只会退出滚动而不是返回），返回由动作层合成的 Esc 完成；未绑定任何放行动作时中键不触发，页面原生行为不受影响。

## 游戏音量热键

（`hotkey_schema.ahk` + `constants.ahk` + `hotkey_actions.ahk` + `core/audio/volume_controller.ahk`）

- **元数据**：`HotkeySchema.Items` 中的 `VolumeUp` / `VolumeDown` / `VolumeMute`（`nameKey` 提高音量 / 降低音量 / 静音；`descKey` 三条状态栏说明），`group="global"`，默认 `defaultKey=""`，`guarded=false`、`onUp=false`、`noActivate=true`；`Constants.GlobalHotkeys := HotkeySchema.GetGroupMap("global")`（与开局开关/按住开局暂停同组，见[热键注册与拦截](#热键注册与拦截)）。
- **生效范围**：常规作战、快捷操作、卫戍协议三个功能页都启用（`EnableByTab` 无条件启用 `GlobalHotkeys`）；特殊操作、自定义按键、其他设置为管理页，不切换热键组，音量热键保持上一功能页的启用状态。不做关卡守卫（关卡内外都可调音量）。三个动作均标记 `additionalWindow=true`，在已识别的内嵌网页上沿用同一客户端的音量控制。
- **会话归属**：以 `GameTarget.Pid()` 指向的游戏进程为准。除主进程外，只接收由该游戏直接启动的 `PlatformProcess.exe` 所创建的 `QtWebEngineProcess.exe` 音频会话。网页失焦后会话仍可能存在，不能只看前台窗口。
- **重复扫描**：`_WebSessions` 按游戏 PID、音频进程 PID、设备和会话实例保存上一轮的归属判断，匹配和不匹配都可复用。查询异常不写入本轮缓存。`_Known` 仍只记录成功写入后的音量和静音状态。新会话等原有 500 ms 轮询处理，首次播放前不保证已经静音。
- **归属异常**：共享会话只返回创建者 PID，新增网页匹配不接收这类会话。读取实例标识失败时直接核对进程关系。进程名或父进程查询失败时，跳过无法确认的候选，不缓存失败结果。若实例标识已知且会话曾成功写入，系统查询错误仍按扫描不完整处理。
- **扫描不完整**：按键只更新本轮成功写入的会话，写入失败的条目移除，漏读的会话保留上次回读值。恢复时先和该会话自己的回读值比较，发现手动调整就停止同步，否则补齐尚未跟上目标的会话。
- **音量基准**：没有已知会话时优先选主进程会话，主进程无会话时才用网页会话，同组优先默认设备。已有会话被手动调节时沿用原有偏离判定。
- **冲突校验**：`HotkeyConflictValidator.FindAll()` 把 `Constants.GlobalHotkeys` **同时**并入常规组（Combat+Quick+Global+自定义常规）与卫戍组（StrongHold+Global+自定义卫戍）检查，因此与普通热键、SwitchHotkey、自定义按键的冲突都能报出；同对冲突跨组由 `seen` 去重。
- **按住连续**：提高/降低音量在 schema 中标记 `holdRepeat=true`；`_RegisterOne` 把该标记传给 `_WrapAction(fn, skipHoldGate)`，动作级跳过 HoldGuard 按住去重，由 AHK/系统按键重复连续触发。只影响该动作，不改全局键级的 `HoldGuard` 状态；静音仍保留 HoldGuard 一次按键一步；滚轮每档触发一次。不另设自定义重复时长。
- **媒体键**：不特殊拦截。用户手动把热键绑成 `Volume_Up`/`Volume_Down`/`Volume_Mute` 时仍按现有透传规则（不匹配游戏拦截正则即加 `~`），可能同时改变游戏应用音量与系统主音量并出现系统 OSD——这是已接受的取舍，ToolTip 只反映游戏应用音量。
- **动作与反馈**：`ActionVolumeUp`/`ActionVolumeDown`/`ActionVolumeMute` 调用 `VolumeController.Increase`/`Decrease`/`ToggleMute`，按返回结果映射原生 ToolTip：第 2 号槽位（第 1 号槽位留给 `custom_key_editor` 的坐标拾取提示）；显示前临时切 Per-Monitor v2 DPI 上下文并在 `finally` 恢复，避免多显示器缩放导致位置/尺寸漂移；鼠标位置 +16,+16、屏幕坐标、固定 1.5 秒不跟随；连续触发更新同一 ToolTip 并重置计时（隐藏回调缓存同一函数对象后 `SetTimer(..., -1500)`）。文案映射：`no_session` → 未找到音频会话、`failed` → 控制失败、`partial` → 部分设备失败（三者都不显示百分比/已静音）、`reason=""` 且静音 → 已静音、否则 `游戏音量：{1}%`；音量 0% 且未静音时显示 `游戏音量：0%`（0% 不等于静音）。外部修改取消同步由控制器只写 Info 日志，不弹 ToolTip。
- **热路径边界**：音量热键动作内会做一次 Core Audio 会话扫描（ADR 要求每次操作前即时扫描，才能识别外部修改并按新基准计算），该扫描只发生在动作回调；`HotkeyContext` 的热键上下文判定路径未变，仍保持 O(1) 内存查表 + 最多 2 次轻量 Win32 调用（`GetForegroundWindow`/`GetWindowThreadProcessId`）预算。

## 常规作战关卡守卫与按键透传

常规作战 14 个功能经 `GuardInLevel(actionName, ThisHotkey)` 守卫——关卡内放行、关卡外拦截。拦截时由 `KeyForward` 类透传原键：

- `ForwardOriginalKey()` 补发 key down 并记录 `InterceptedKeys` 标志（带 `~` 前缀的键本就透传不补发；Up 型热键只补发 key up；滚轮发完整事件）。
- `ActionUpForward()` 为 Up 变体回调——**补发 key up**（对未按下的键是无害 no-op）：AHK Send 对物理按住的修饰键会“释放-重注入”，被拦截（无 `~`）的修饰键物理 up 也被吞。
- **Up 变体放行依据**是 `KeyForward.DownHandled`（运行时标记，`GuardInLevel` 在主热键触发时记录，无论守卫放行/拦截）——仅 down 被 AFA 处理过才放行补发 up。该标记只在 `ActionUpForward()` 中清除，即只对**拦截键**闭环；非拦截键（`~` 前缀）的标记会长期留存，其 Up 变体在游戏外也算「启用」。
- **非拦截键的 Up 变体必须带 `~`**：AHK 的防卡键分支规定——down 变体条件不成立、而同键存在**启用中的吞键 Up 变体**时，down 也会被一并吞掉（`hook.cpp` 中 `hotkey_to_fire_upon_release` 分支；Up 变体带 `~` 即 `fire_with_no_suppress`，放行 down）。若漏掉 `~`，该键在非游戏窗口会被钩子静默吞掉：AFA 侧一条日志都没有，用户看到的是「按键在其它窗口失灵」（返回值窗口恢复，因为 down 变体条件重新成立）。
- `SuppressUp` 标志（**键级 Map**，按 pureKey 记录，非全局布尔）防 Send 注入的 up 被钩子重新捕获触发 Up 变体导致无限递归。
- 键名规范化：`PureKeyName` 保留左右修饰键（`<SHIFT`→`lshift`、`>SHIFT`→`rshift`）且统一大小写（防 `a/A` 拼写不一致漏发 Up），`InterceptedKeys` 关闭大小写敏感。
- `_RegisterOne()` 为非滚轮且非 `OnUp` 的动作键注册 `X Up` 变体（类静态方法引用需 `.Bind(KeyForward)`）：拦截键用 `ActionUpForward` 补发 up，其余用 `_WrapUpHold` 结算按住周期，`~` 前缀与 down 变体一致；`OnUp` 动作只把主回调挂在 `X Up` 上，不再注册补发/按住收尾回调；`HotkeyOff()` 按注册串逐条注销。
- 失焦边界（按住修饰键 Alt+Tab 切走再松开）已由 DownHandled 机制解决。
- 守卫判定读 `LevelDetector.IsInLevel()`（无像素检测、无 DPI 切换）。
- 拦截日志用 Info 级别（同一按住周期经 `InterceptedKeys` 去重，避免 key repeat 刷屏）；**滚轮无 down/up 状态不写 `InterceptedKeys`，另按 100ms 时间窗节流 `KeyForward.ShouldLogGuard()`**——无极/高分辨率滚轮每次独立滚动都走拦截路径，若逐条落盘会形成每档位一次文件 IO 的洪峰，刷爆日志轨。
- 位置函数统一用 `SafeWinGetClientPos(&ww,&wh)`（窗口关闭返回 false 而非抛 TargetError）。

## 明日方舟 PC 端按键识别：帧开头状态轮询

游戏在每一画面帧的开头执行一次按键状态轮询，因此按下某键时游戏不会立刻判定为按下，必须按住到下一画面帧的开头才判定为按下；若在同一画面帧内按下又松开，下一帧开头轮询到的是松开状态，本次按下整次丢失。帧时长随游戏实际帧率变化（「自动适配」模式下 AFA 识别游戏内帧率设置与垂直同步：60fps → 单帧约 16ms、120fps → 约 8ms；`Constants.DelayForFrameRate`/`TimingService` 按识别结果换算延迟；手动档位则按所选档位常量），且画面帧率会波动——游戏掉帧时单帧时长同步变长。

**推论（热键/注入层必须遵守）**：AFA 注入某键 down 之后、游戏下一帧轮询之前，不允许任何同键 up 到达游戏（含透传补发），否则注入的按下被整次吞掉。

## Send 的 CapsLock 与修饰键副作用

默认 `SetStoreCapsLockMode On` 下 `Send "{e Down}"` 会临时关闭 CapsLock（发送后恢复）；非 Blind Send 对物理按住的修饰键做“释放-重注入”（默认 Send 等价 `{Blind}{Ctrl up}x{Ctrl down}`；`^space::Send "{Ctrl up}"` 会把物理按住的 Ctrl 压回去）——注入事件被按“小写/无修饰”翻译，大写锁定开启或按住 Shift 时被拦截键的透传输入变成小写（密码输入场景干扰）。

修复：`GameKeys.SendDown/SendUp/Tap` 与 `KeyForward` 透传（Down/Up/滚轮）一律 `Send "{Blind}{...}"`——Blind 不改写 CapsLock、不释放物理按住的修饰键，注入即物理状态忠实镜像。**不用**全局 `SetStoreCapsLockMode False`：影响所有 Send 且不解决 Shift 释放-重注入。

## 注入按下状态标记 `GameKeys.InjectedPressKeys`

（“游戏内技能键 = AFA 热键键名时同帧丢按键”修复）

`GameKeys.SendDown` 记录该键“注入 down 已发、注入 up 未发”（规范化键名→发送时刻，TTL 1s 防动作异常中断后的陈旧标记误抑制后续透传），`SendUp` **先清标记再发送**——注入 up 自身若被钩子捕获触发 Up 变体（SendEvent 降级路径）时标记已清除仍会补发，不会在游戏内卡键。

`KeyForward.ActionUpForward` 检测标记存在即**抑制补发**（物理 up 仍被无 `~` 的 Up 变体吞掉）：注入动作自管该键的完整按下（down→up），补发 up 是与注入 down 同帧的孤儿事件，会让游戏帧轮询只读到 up 使注入按下丢失；未注入的键（SwitchView、关卡外透传）无标记，Up 补发与 DownHandled 失焦卡键修复不受影响。

键名与 `PureKeyName` 同规范（`StrLower(GetKeyName(...))`），CaseSense=false；定义于 `game_keys.ahk`（注入 owner），经 `MarkInjectedPress`/`UnmarkInjectedPress` 供裸 Send 的 ESC 路径（`ActionPressPause`/`_FrameSkip`/`ActionBack`）复用。

## 关卡检测与守卫判定

（`level_detector.ahk` + `core/hotkey/hotkey_actions.ahk`）

关卡检测使用 `LevelDetector` 投票状态机——每 333ms 对 3 个关卡内专属对象（关卡内文本/退出按钮/暂停按钮）做颜色检测，命中 ≥2 个（`VoteThreshold`）置位私有 `InLevel`、<2 复位并发布 `InLevelChanged`。区域用相对比例定位（`LX`/`RX` = 宽度比例、`UY`/`DY` = 高度比例），每个对象可配多个颜色 `{C, V}` 做 OR，**任一颜色命中即算该对象命中**：

| 对象 | 位置 | 颜色 / 容差 |
|------|------|------------|
| `TextInLevel` | 右下角 | 白 `0xFFFFFF` + 浅灰 `0x9B9B9B`，V2；**长或宽 < 1600×900 时容差放宽到 20**（低分辨率文字更模糊） |
| `ExitButton` | 左上角 | 灰阶 `0x868686`/`0x8C8C8C`/`0x555555`/`0x515151`，与其他模式的深红 `0xB72518`/`0xBF2719`/`0x74180F`/`0x6F160F`、黄绿 `0xD0CF67`/`0xD9D86B`/`0x848341`/`0x7E7E3F`，共 12 色 V5 |
| `PauseButton` | 右上角 | 白 `0xFFFFFF` + `0xF5F5F5`，V2 |

**投票而非单点判定是刻意的**：v1.7.2 起默认容差由 3 提到 5/10、关卡内文本识别线加宽，是以误识别率为代价适应更多窗口/屏幕配置——"至少 2 个对象命中"正是挡住单点误识别的那道闸。检测前临时 `SetThreadDpiAwarenessContext(-3)`（`finally` 还原），单拍对每个对象按其区域调用 `SafePixelSearch`（多色 OR 即多次调用，最多 16 次），**不自建抓屏、不做内存扫描**：抓屏内存由 AHK 内部管理，GDI 失败由 `SafePixelSearch` 兜成"未命中"。窗口不存在→复位为不在关卡；窗口未激活→跳过（保持现有状态，回前台自愈）；搜索失败→按未命中处理。

`GuardInLevel` 读 `LevelDetector.IsInLevel()` 判定（无瞬时像素检测）。`ActionCeaseOperations`（放弃行动）只发 `battleLeftPopup`、`ActionBack`（返回上级菜单）只发 ESC——两者功能分离于 v1.6.1；`BackCeaseOperations`（Important 配置项，默认开启）开启后 `ActionBack` 在 ESC 后补发 `battleLeftPopup`，还原旧版"放弃行动"行为；该开关从已提交配置读取，草稿勾选不改变动作。

`InLevelGuard`（Important 配置项，默认关闭）控制 `GuardInLevel` 守卫开关——切换只按 `SettingsService.GetCommitted()` 的已提交值（保存/应用等运行时刷新时同步，草稿勾选不生效）；关闭（`InLevelGuard=0`）后 `LevelDetector` 停止轮询并强制 `InLevel=true`，守卫直接放行（零 I/O）；开启后恢复 333ms 轮询。

### 线程抢占风险（已修复）

`LevelDetector` 的 SetTimer 轮询与热键回调同为 priority 0，AHK 单线程下新线程会中断当前线程（`misc/Threads.htm#Interrupt`）——Poll 的 PixelSearch（每次最多 16 色）会随机插入时序敏感动作的 `USleep` 忙等，拉长实际间隔（5~50ms）导致过帧波动（一次过两帧/不过帧）。

修复：时序敏感动作的 Send/Touch 序列加中断保护（单次 `Tap` 动作无需）——**过帧三件套（16/33/166ms）保留 `Critical`/`Critical "Off"`**（帧数精确性依赖完全不可中断，连热键也不放行）；**暂停选中/技能/撤退、一键技能/撤退、视角切换 v1.9.4 起改用 `Thread "NoTimers"`/`Thread "NoTimers", false`**（只挡定时器轮询，放行其他热键——动作中可即时响应倍速等热键；`Critical` 会连热键一起挡掉，故非过帧动作不再用）；`USleep` 到期时的 overshoot 诊断（`current-target` 换算毫秒，≥1ms 记日志）目前整段注释停用，需要观察中断时再启用。

## GameKeys 类

负责游戏按键的动态识别。核心流程：`Init()` 首次读取注册表并启动 10s 定时器 → `_OnPoll()` 定时比对 hex，有变更则重新解析 JSON → 更新 `_Bindings` → 调用 `HotkeyService.EnableByTab()` 重建热键。每 10 秒轮询注册表检测变更，自动重建热键。

映射选择使用的区服按「前台客户端 → 有对应按键映射的已提交 `PreferredServer` → 有映射的本次运行上次活动区服 → 有映射的已安装区服（按 `ServerProfile.Order`）→ CN」解析；`PreferredServer` 查询 `SettingsService.GetCommitted()`，上次活动区服取 `GameClientRegistry.GetLastActiveServerId()`，可用性均用内存中的 `_ServerBindings.Has()` 判断，失效候选不会截断后续回退。前台切换只更新 `_Bindings` 与注册表的运行记忆，不再把 `LastActiveServer` 写回设置草稿、已提交配置或磁盘。

数据来源：从 `HKCU\Software\HyperGryph\Arknights` 读取 `KEYBOARD_SETTING_V2_h*`（REG_BINARY→hex→JSON），将 Unity KeyId 映射为 AHK 键名（区服差异见[多区服与热路径预算](#多区服与热路径预算)）。**六层 fallback 防御**（精确→小写→numX→alphaX→char*→单字符），读取失败回退默认值并弹警告。

**条目缺失 ≠ 未绑定**：JSON 里 `"keyId":""` 表示游戏内该功能**未绑定任何按键**（游戏在按键冲突确认后会清空原功能的绑定，序列化就是空串），必须保留为空值；只有**条目整个缺失**（旧版客户端/繁服没有该功能）才用 `_Defaults` 补齐。**不能把空 keyId 当缺失去补默认键**：默认键可能已被用户分配给另一个功能，补回去会让 AFA 的注入落到别人的功能上（v2.3.2「出售变刷新」即此因）。无法识别的 keyId 同样按未绑定处理（宁可不动，也不猜一个键发出去）。

`_MergeDefaults()` 返回 `{bindings, defaulted}`，`defaulted` 记录由默认值填充的功能名；`_LogBindings()` 逐项标注 `(默认)` / `(未绑定)`，未绑定项另起一条 Warn（动作层 `SendDown` 遇到未绑定再 Warn 一次，每会话每功能只报一次）。游戏按键设置**不允许同键**：绑定冲突时游戏会清空原功能的绑定（即上面的空 keyId），因此映射表里不会出现两个功能同键，AFA 不需要做同键检测。

**未绑定提示**：`SendDown` 发现目标功能未绑定时，除日志外还在鼠标位置 +16,+16 弹 3 秒 ToolTip（3 号槽位：1 号给自定义按键的坐标拾取、2 号给游戏音量），显示后不跟随鼠标移动，重复触发会重新计时 3 秒；`_ShowUnboundTip()` 与音量提示同样临时切 Per-Monitor v2 DPI 上下文并恢复。文案 `游戏内未绑定【{1}】按键，请在游戏设置中绑定`，`{1}` 取 `_DisplayNames`（gameFunc → 既有热键名文案键，新增功能需同步登记，否则回退显示 function 名）。

`SendDown`/`SendUp`/`Tap(gameFunc)` 三个方法封装了查表+Send 逻辑，接受注册表中的 function 名（如 `"releaseSkill"`），内部转换为用户实际绑定的 AHK 键名，供 `core/hotkey/hotkey_actions.ahk` 调用。`GetInterceptPattern()` 动态生成热键拦截正则。

游戏内绑定的鼠标键（自定义名 `mouseLeft/Right/Middle/Forward/Back` → `LButton/RButton/MButton/XButton2/XButton1`，标准 Unity `Mouse0-4`）同样映射进 `_Bindings` 参与拦截正则。注册表键名前缀匹配 `KEYBOARD_SETTING_V` 应对游戏版本更新。ESC 和 LButton 同样在 Unity 键名映射中（`keyEsc`/`mouseLeft`）；`GetInterceptPattern()` 还会始终附带 `Escape`。

## Send 注入会触发热键

AHK 的 Send 命令注入的按键事件默认会被自身钩子捕获并触发热键。Up 变体回调用 Send 补发 key up 时，若放行条件不含递归抑制，注入的 up 会再次触发 Up 变体 → 无限循环补发 → 系统键盘状态被轰炸、按键完全失灵。

回调内"Send 同键"的机制必须加防递归标志（如 `KeyForward.SuppressUp`，**须键级作用域**——用 `Map(pureKey→true)` 而非全局布尔，全局布尔会在多键同松时让第二个键的物理 Up 落在第一个键补发窗口内被误挡，`HotkeyContext` 条件失败→物理 up 被吞→卡键）。

## AHK 线程优先级 vs Critical/NoTimers

（`core/hotkey/hotkey_actions.ahk`）

AHK 优先级规则是"**新线程优先级低于当前线程才不能中断**"，且低优先级事件按下会被**直接丢弃（not buffered）**而非排队（`misc/Threads.htm#Priority`）——"提高热键优先级、降低定时器优先级"的方案有静默丢键风险（动作快结束时按的低优先级热键会整个丢失），AHK 文档明确 Critical 因能缓冲事件而优于 Priority。

`Thread "NoTimers"` 是"只挡定时器、放行热键"的精确工具（`Thread.htm`："similar to Critical except that it only prevents interruptions from timers"），线程级设置、无需改热键注册。选用原则：需"防定时器轮询抖动、但允许其他热键中断"时用 `Thread "NoTimers"` 代替 Critical；需"完全不可中断"（帧数精确）时保留 Critical。

## 明日方舟按键限制

游戏设置禁止将 Ctrl 绑定为游戏内按键，故 Ctrl 不命中拦截正则——纯 Ctrl 热键的卡键路径无法在真实环境复现/测试。

## 热键冲突实时检测

`HotkeyConflictValidator.FindAll()` 在 CombatHotkeys+QuickHotkeys+GlobalHotkeys 组和 StrongHoldHotkeys+GlobalHotkeys 组内分别检测重复（两功能组之间不互检；全局组因跨两组生效而同时纳入两边，跨组同对冲突由 `seen` 去重）；自定义按键按「按键类型」并入两组（global 始终生效故并入两组，combat/quick 入常规组、strongHold 入卫戍组）。

启动流程在 `HotkeyService.HotkeyOn()` 之后对持久化配置再跑一次同一 `FindAll`（`main.ahk` 的「热键冲突检查」）：发现冲突写 WARN，并在 GUI 就绪后托盘提示「检测到热键冲突，请打开设置检查」。原因是 `EnableByTab` 对重复 `reg` 采用后注册覆盖先前注册（AHK `Hotkey()` 更新已存在的热键），旧配置里全局键与卫戍键同键时运行时只有一个动作生效；启动检查让这类覆盖不再无声，用户可在设置中看到标红并按提示解决。

`GuiManager.RefreshHotkeyConflicts()` 用增量字体更新——仅对新进入冲突的控件使用主题语义色 `cError`、离开冲突的恢复 `cText`，避免全页闪烁。`UpdateSaveButtonState()` 据 `IsModified && !HasHotkeyConflicts` 决定按钮启用。`key_bind.ahk` 的 `NotifyBindingChanged` 发布 `HotkeyBindingsChanged` 触发刷新。切换标签页不丢弃修改，冲突状态跨标签页保持。

## 热键频率阈值

AHK v2 用内置变量 `A_MaxHotkeysPerInterval`（默认 70 热键/2000ms）而非 v1 的 `#MaxHotkeysPerInterval` 指令；被拦截的游戏键每个按键触发 down+up 两个热键，极速连打 WASD 等易超默认值弹警告框，`main.ahk` 已设 200。

**#279 起同时设 `A_HotkeyInterval := 0`**：高分辨率/无级滚轮可轻松超过 200 次/2000ms，触发警告弹窗与系统“嘟嘟”提示音；设 0 的含义是**永久关闭该洪峰告警**（不是调高上限）。已接受的代价：未来若出现“热键自触发循环”将不再有告警兜底，需另行评估热键注册/InputLevel 加固，**不得擅自恢复该告警**。

## FrameSkip 自定义延迟

三档过帧热键（id 16ms/33ms/166ms；默认等待 16/30/165ms）可通过"自定义"分类中的"过帧档位1/2/3" Edit 控件自定义。延迟值存为 `FrameSkip*Delay` 自定义配置项，Action 函数每次从 `SettingsService.GetCommitted().GetCustom()` 读取（O(1) 内存查询，无文件读取）；设置窗口里未保存的延迟不生效，保存/应用后使用新提交值，取消保持原值。`GuiManager` 维护 `FrameSkipLabels` Map，`_UpdateHotkeyControlsFromDraft()` 调用的 `_UpdateFrameSkipLabels()` 在应用成功等用草稿回显控件时动态更新"常规作战"标签页的过帧行文本。

## FileInstall 嵌入资源

编译时通过 `FileInstall` 将 `logo.ico`、`resources/images/TakeOverButton_*.png`（三张代理作战按钮截图）打包进 exe，运行时由 `FileExtractor.EnsureExtracted()` **统一提取到 `%AppData%\ArknightsFrameAssistant\PC\resources\` 子目录**（避免散落根目录）。`logo.ico` 使用文件大小校验（`FileGetSize`）判断是否需要重新提取以防止旧版本残留。新增需要嵌入的资源时遵循此模式，在 `FileExtractor` 类中添加路径和提取逻辑。
