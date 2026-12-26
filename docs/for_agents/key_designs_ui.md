# 关键设计：GUI 与主题

> AGENTS.md 参考资料分册。AGENTS.md 只保留必须遵守的铁律，本文件保留完整机制、历史与理由。

## 布局链与几何契约（gui.ahk `_CreateControls`）

手工硬编码布局，控件的 `y+NN` 相对"**前一个控件的底部**"（不是 `Section`）——因此**创建顺序本身就是布局契约**，插行/换序会让后续所有行的位置漂移。

关键数字与规则：

- **列栅格**：绑定的 Edit 固定在 `colX+155`（左列 155 / 右列 `ColWidth`+155 = 515），标签右缘固定 `colX+135` 右对齐、宽出向左延伸。
- **帧率行**标签按**实测宽度**重定宽（`Max(90, 实测宽)` 且 `+2px` 安全余量），右缘仍固定 135——en/ko 等长文案不换行。下拉框首项为本地化的「自动适配」（配置值 `auto`，默认），其后为 30 / 60 / 90 / 120 / 144 / 165 / 180 / 240+ 手动档位；索引 1 表示自动，`_FrameTextToIndex`/`_FrameIndexToText` 负责两者转换。
- **自动暂停开关 / 二倍速开关**（已迁至「特殊操作」页）：复选框 `x` `GuiXMargin`，行文本左对齐同列，按键 Edit 用 `x+20` 紧随文本右侧（随各语言文本长度自然右移，不再固定列）。
- **关卡守卫开关**：上移占原「开局自动暂停」行位，左缘沿用该行旧列 `auxRowX`(404)，并用 `Min(auxRowX, 708 - 实测宽)` 钳制，防超长文案越出右缘；快捷操作页的「放弃行动」复选框同列同位（`auxRowY` 由 `GuiFrame` 的 y 推出）。
- **特殊操作页**：单列三区共 8 行，首行 `y48`，行距 33；三处「横线 + 文本」分区头（开局暂停 / 开局二倍速 / 游戏音量控制）与「其他设置」页同款（`x` `GuiXMargin` `w` `GuiWidth-60` `h1 BackgroundBorder Center Section` + `xs+40 y+-9 Center cMuted` 文本，靠 `_SetOverlayZ(txt, 0)` 让文本截断线身）；下一区横线在上一区末行下方 48px。「游戏音量控制」区为三行单列快捷键输入框（提高游戏音量 / 降低游戏音量 / 静音，控制变量名 `vVolumeUp` / `vVolumeDown` / `vVolumeMute`），不设滑条或当前音量文本。
- **帧率区与重置按键分离**：帧率分割线、「游戏内帧率」下拉框、两条垂直同步提示归入 `FrameRateControls`，只在常规作战 / 快捷操作 / 卫戍协议 / 自定义按键四个标签页显示；特殊操作页与其他设置页隐藏该组，但底部「重置按键」按钮（`NotOtherControls`）在特殊操作页保留。窗口高度与底部按钮位置仍由 `_BottomBaseY`（帧率提示语底部）决定，帧率区只是不显示、不移除。
- **帧率提示语的定位锚点是「关卡守卫」复选框**（本行最后一个控件）：提示语依次以 `y+15`/`y+8` 相对它定位，第二条提示语的底部被取为所有页面的底部基准 `_BottomBaseY`，进而决定窗口高度与底部按钮位置。
- 「游戏路径」行标签上限 `zhW+29`（中文基准宽 +29px），**不得越过 `x131` 分隔线**；各语言的标签/编辑框列位置一致。
- 提示文本右缘固定在内容区右缘 `x690`，宽度不随语言变化（超宽裁剪，须按语言人工验证）。
- 卫戍协议页分两列用 **`Floor` 而非 `Ceil`**：奇数项时右列要比左列**多**一行，否则末行提示语会与左列末行重叠。自定义按键页固定 12 行预建（两列 × 6，AHK 控件无法运行时创建/销毁）。
- 三个标签页末尾各有一行 **零高度的"空白占位"控件**（`y+-10 h0`）：它本身不显示，作用是充当下一行（底部提示语）的定位锚点——**不要当作垃圾代码删除**。同理，行内 `y+NN` 依赖的行序也不能随意调换。
- **标签页设置的两个 Hidden 表单变量（`vTabOrder`/`vHiddenTabs`）必须放在布局链之外**，否则破坏"自定义"页左列 `y+10` 的相对定位。
- 顶部标签创建期按**实际可见数**等分（`LayoutTopTabs()`）而不是固定 `TabWidth`，否则首显前窗口宽度按 `TabWidth × 标签数` 计算会导致顶部溢出、整窗变宽。

## 标签页管理器的重绘与命中规则

- **必须 `Redraw()`**：AHK 是延迟重绘，可见标签数变化后不加会在旧宽度上绘制，出现错位/缺字残影。
- **指示线的位置与宽度只在 `_UpdateTopTabBar` 中按等分布局（`GuiWidth / 可见标签数`）无条件重设并重绘**，标签本身由 `LayoutTopTabs` 用同一套数学定位。**不要用标签控件 `GetPos()` 取指示线坐标**：窗口在 DPI 缩放不同的显示器间移动时，`GetPos` 与 `Move` 的缩放基准可能不一致，`GetPos` 的返回值会被 `Move` 再缩放一次，表现为指示线右移且比标签宽（系统 DPI 150% + 显示器 175% 时恰好放大 7/6）。
- 位置/尺寸相同就不要 `Move`；可见性相同就不要赋值；标签文字先算后比、不同才赋值；`SetFont` 只在颜色与 `TabFontState` 记录不一致时执行——这些都是为了压掉闪烁。`TabFontState` 必须是**空 Map 起步**，保证首次 `_SetTabFontOnce` 总会 `SetFont`（键缺失视为无记录）。
- 眼睛图标码点与"闭眼字形不可用"见 [Segoe MDL2 Assets 图标码点](#segoe-mdl2-assets-图标码点)。
- `RegisterTabManagerMouseHandlers` **须同时监听 `WM_LBUTTONDOWN`(0x0201) 与 `WM_LBUTTONDBLCLK`(0x0203)**：窗口类带 `CS_DBLCLKS` 时双击的第二次按下发 0x0203，只听 0x0201 会漏掉该次点击。
- 行内偏移：拖动手柄 `+9`、标签 `+40`、眼睛图标 `+201`；行的 Z 序为 背景 < 高亮 < 文字与命中控件（只调 Z 序，不动 HWND/位置/尺寸，拖动与眼睛点击依赖它们）。
- 统计可见功能标签数（判断能否隐藏）**须读 `tabItem.Visible`（工作态）而非 `IsTabVisible()`（已应用快照）**，否则未应用时的保护不生效；`MouseGetPos` 返回**物理像素**，行坐标是**逻辑像素**，拖拽换算不可省。

**`_ShowControls` 组成员关系**：自定义按键的 12 行控件**不进** `_ShowControls` 组（行显隐只由 `_RefreshCustomHotkeyRows` 按条目数控制，进组会被全量置可见、切页时闪一下），且该刷新方法**必须受当前标签页门控**——它挂在 `_UpdateTabUI` 末尾对每个标签页都执行，无条件置可见会让行在 `_HideAllControls` 之后又被显示（控件串页）。

## 脏状态与窗口重建

`GuiManager` 持有窗口会话的 `_Draft`（`SettingsDraft`）和 `IsModified` 标志，不维护独立的初始值副本。窗口创建或从关闭态再次打开时由 `SettingsService.CreateDraft()` 从最新**已提交配置**派生草稿，`_CreateControls`、`_Update*FromDraft`、`_RefreshCustomHotkeyRows`、`_RefreshServerPathsText` 与冲突标红都只读这份草稿；`Hide()` 清空 `_Draft`，下次 `Show()` 重新派生。普通控件 `TrackChange(key)` 将帧率/主题/语言等显示值转换为配置值后写入草稿的 `SetImportant`/`SetCustom`，热键与 SwitchHotkey 由 `KeyBinder.EndChange` 直接写草稿，自定义按键增删改与 `CustomKeyEditor` 也只写草稿。每次写入后调用 `_ReevaluateModifiedState()`，用 `SettingsDraft.HasUnsavedChanges(SettingsService.GetCommitted())` 比较全部热键、重要设置、自定义设置与自定义按键（忽略自定义按键的 `Index`），再决定 `IsModified`、按钮与提示状态。

保存/应用按钮直接把当前草稿引用传给 `SettingsService.Save(draft)`/`Apply(draft)`（服务在 Critical 临界区内克隆候选并捕获基线版本）并消费结构化结果；返回 `confirmation_required` 时 `_SubmitSettings` 先显示 `notices`，用 `MessageBox.Confirm` 收集确认，再由 `SettingsService.ResumeSubmission()` 继续同一次提交。成功后 `GuiManager` 先显示结果中的前置 `notices`，再从当前已提交快照重建 `_Draft`（`SettingsService.CreateDraft()`）并刷新控件，按草稿与已提交快照的真实差异重算脏状态，规范化后的值自然成为新基线；随后保存隐藏窗口、应用保留窗口。保存成功及失败/警告的 `completionNotice` 仍用消息框显示；应用成功不弹窗，而由界面在底部按键冲突提示位置显示绿色“设置已应用”（有未保存修改、冲突或关闭窗口即让位/清除）。`status` 为 `committed` 或 `committed_with_failures` 都按已提交处理；后者 `completionNotice` 是“设置已保存/应用，但部分功能未生效”的警告，仍回显新快照并保持保存隐藏/应用保留窗口，但不再显示普通成功提示；`_ApplyCommittedSettings()` 抛出异常时界面把 `settings_window` 失败域并入结果。失败（未提交）时窗口继续保留原草稿与主题预览。**语言切换会重建窗口**：界面在提交前记录 `I18n.GetCurrent()`，提交成功后按当前语言是否变化显式进入 `_ApplyCommittedSettings` 的 `_LanguageChanged` 分支，不只在 `LocaleChanged` 事件回调里置标志；重建后的 `Init()` 从已提交快照建立草稿，`_ReevaluateModifiedState()` 重新确认无差异，因此不会残留脏标志；应用成功切语言重建后由 `Show()` 保持窗口可见。取消由 `_CancelSettings` 直接调用协调边界，按结果重建视图、重算并隐藏；再次打开总是从最新已提交配置派生。

**重建期间到达的监控事件不得写旧控件**：`Rebuild()` 在销毁旧主窗口**之前**必须把 `ServerPathsText`/`RunningClientsText` 等单控件引用置空。`GameMonitor` 的 `ForegroundClientChanged`/`GameClientsChanged` 可能在 `Init()` 完成前插进来，此时字段仍指向已销毁的控件，写入会抛 `The control is destroyed.`（日志表现为 `[EventBus] 事件回调异常`）。置空后刷新函数按空值跳过；新建控件本就会按当前数据重新生成文本，不会丢内容。

**`SettingsChanged` 下发的单键变更必须同步草稿与控件**：该事件由 `SettingsService.UpdatePersistedValue` 在写盘与替换已提交快照的同一短 `Critical` 临界区内发布，payload 为 `{key, value, previousValue}`（`previousValue` 是写入前的已提交值）。窗口收到的事件与快照、`previousValue` 顺序一致；提交后的显式应用配置流程完成后通过 `SettingsRuntimeApplyCompleted`（payload `{success, failedDomains}`）通知界面提示，空失败列表不弹窗，不改变草稿同步顺序。窗口有活动草稿时，一般字段只把该键的新已提交值写进草稿的对应 `SetHotkey`/`SetCustom`/`SetImportant`，再 `_ApplySettingsChanged` 写回对应控件，其他字段草稿保持；随后 `_ReevaluateModifiedState()` 按新的已提交快照重新计算脏状态。路径字段（`GamePath` 及各 `GamePath<Id>`）例外：若写入前草稿值已不同于 `previousValue`（该路径字段已有未保存草稿），保留草稿与控件，只让新的已提交快照成为比较基线并重算脏状态；后台清理的空值或识别过程中的新路径都不能覆盖它。**用户显式点击「识别游戏路径」并收到 `GamePathDetected` 时，界面例外地用最新已提交路径覆盖全部路径字段草稿**；`GamePath` 已提交为空时使用事件携带的识别路径，其他非路径草稿保持不变并重新计算脏状态。窗口关闭（`_Draft` 为空）时忽略草稿同步，下次打开从已提交配置派生；`SettingsRuntimeApplyCompleted` 事件仍由 `GuiManager` 处理并显示“设置已保存，但部分功能未生效”的警告。单键写入未提交时不发布事件，因此草稿、控件、脏状态和其他编辑均不变。自动开局开关切换完成后，`GuiManager` 订阅 `AutoBeginToggleCompleted` 仅在全部应用配置成功时显示开启/关闭托盘提示；单键路径不弹窗；保存/应用/取消/重置由界面直接调用并显示返回结果中的确认与提示，协调边界自身不弹窗或发托盘提示。

## GUI 脏值对比

`UpdateSaveButtonState()` 根据 `IsModified` 和 `HasHotkeyConflicts` 决定保存/应用按钮状态。底部提示文本（`HintUnsaved`）按冲突（红色“存在按键冲突”）> 未保存（红色“修改尚未保存或应用”）> 已应用（绿色“设置已应用”）的优先级显示；应用成功标记在进入未保存状态、关闭/隐藏窗口或再次打开窗口时清除（`Hide()` 与 `Show()` 都重置），避免与后续修改混淆。`Show()` 在 `MainGui.Show()` **之前**先重算脏状态与冲突提示，`Hide()` 在隐藏窗口前立即清除提示文本与可见性并强制重绘（`RedrawWindow`，避免重开首帧残留上次的提示文字）。`RefreshHotkeyConflicts()` 调用 `HotkeyConflictValidator` 进行增量字体标红（仅更新冲突状态变化的控件，使用 `_PrevConflictedControls` 做 diff）。

`SwitchTab()` 只从草稿刷新控件，保留草稿修改及主题预览；显式取消/关闭时 `_CancelSettings` 直接调用 `SettingsService.Cancel()`，由该方法调用 `Theme.Confirm()` 清除预览并返回结果，窗口用已提交配置刷新控件视图后隐藏并丢弃草稿，不重载配置文件、不刷新运行态。`Hide()` 同时关闭 `CustomKeyEditor`，让它缓冲的编辑无法在窗口隐藏后写入新草稿。`_OnResetHotkeysClick` 先由界面弹确认，再调用 `SettingsService.ResetDraftHotkeys(this.GetDraft())` 只把当前草稿中的非自定义热键与 `SwitchHotkey` 恢复默认值；其他草稿改动保留，控件从草稿回显并刷新冲突标红，再重新评估真实差异；不写盘、不改变已提交配置或运行态。

**自定义按键页**：行控件命名 `CustomHotkey{i}Key/Gear`（删除功能在编辑窗口内），行数据与冲突检测使用的数据只读窗口草稿，`TrackChange` 对 `CustomHotkey*Key` 委托 `TrackCustomHotkeysChange`。

新增可修改控件时需在草稿中提供对应字段，并在控件事件中调用 `TrackChange`；不要再访问配置存储或维护独立初始值快照。

## 主题生命周期与预览

（`theme.ahk` + `settings_service.ahk`）

`[Main] ThemeMode=auto|light|dark` 默认 auto；`SettingsService.Initialize()` 仅在缺键时原子补回 auto，已有非法值按 auto 读取、正常保存时规范化；INI 行位置不固定，节名必须是 Main。

**规范化单一入口**：规则与合法值集合只在 `Constants.NormalizeThemeMode`/`Constants.ThemeModes`（Config 读写与 Theme 均调用它，base 内不得反向引用 Theme）。

`Theme.Preview` 仅更新显示，保存成功与取消经 `Theme.Confirm` 同步；预览优先于已保存模式，按键重置及切页不结束预览。

**主题随主提交落盘**：`ThemeMode` 与其余设置一起由 `SaveAllToIni(settings)` 提交，不再单独延后；`CustomHotkeys.json` 写入失败时随 Settings.ini 一起回滚，避免主题先于其他设置生效。`Theme.Confirm` 在启动/保存/应用成功后的主题域应用与取消恢复时调用，预览编辑不调用。

颜色变化**预览（未保存）时只重绘**，不重建窗口、不重建热键组；保存/应用仍走常规设置流程（显式热键应用配置 `HotkeyService.RefreshFromCommitted()` 对保存/应用都无条件 `EnableByTab()` 重建热键，与主题是否变化无关）。单键写入只应用与该键相关的运行域（例如 `ThemeMode` 才应用主题、`SwitchHotkey`/热键键才重建热键）；无关键不会清掉未保存的主题预览或 HoldGuard 状态，而 `ThemeMode` 会经主题域提交当前已提交模式，热键键会经 `HotkeyOff` 重建热键并清掉 `HoldGuard`。

### Theme 类 API

`base/theme.ahk` 的 `Theme` 类是配色与窗口资源的唯一 owner：

- `Init()` 只初始化主题状态与消息回调，不读取配置；初始 `SavedMode` 由 `SettingsService.Initialize()` 在已提交快照建立后经 `Theme.Confirm()` 注入。`Color(role)` 返回语义色（如 `cError`/`cSuccess`/`cText`）。
- `Resolve(saved, preview, appsUseLightTheme, highContrast)` 决定实际模式（预览优先于已保存、高对比度优先）；`Normalize()` 是 `Constants.NormalizeThemeMode` 的薄封装。
- 控件经 `Theme.Add(gui, kind, options)` / `Theme.SetFont` 登记；窗口经 `Theme.Attach(gui)` 登记、`Theme.Destroy(gui)` 注销。
- `Preview(mode)` 只更新显示，`Confirm(mode)` 同步已保存模式。
- 标题栏经 `SetWindowAttribute()`（`DwmSetWindowAttribute`）设置，属性版本门槛见 [`docs/win_docs/theme_api_compatibility.md`](../win_docs/theme_api_compatibility.md)。

## 深色绘制与 Win32 边界

（`theme.ahk`）

系统跟随读 `AppsUseLightTheme`，`WM_SETTINGCHANGE`/`WM_THEMECHANGED`/`WM_SYSCOLORCHANGE` 通知用一次性计时器合并，高对比度优先；DWM 必须检查 HRESULT（负值即失败），不能只依赖 try，属性版本门槛、结构体与释放关系见 [`docs/win_docs/theme_api_compatibility.md`](../win_docs/theme_api_compatibility.md)。

Edit 仅接管深色非客户区边框，保留原生光标、选区与滚动；浅色和高对比度交还原生绘制，带滚动条 Edit 保留系统视觉主题。

主窗口保留 `WS_EX_COMPOSITED`：重叠控件必须维护背景→高亮→文字的 Z 序，顶部与左侧强调线、「其他设置」分类的横线标题对（`sep*` + `sep*Txt`）与状态栏指示块（`SepLine`，与末尾 1×1 空白占位重叠）经 `_SetOverlayZ` 置顶；透明 Text 的 `BackgroundTrans` 与 `WS_EX_TRANSPARENT` 配合。窗口标题栏仅由 Theme 管理。

## 主题日志与验证

Theme 生命周期与低频模式变化使用现有 Logger；绘制故障按操作去重并延后写入（`_WarnOnce` 入队 + 一次性定时器 flush），不逐帧或逐次鼠标移动记录；**可预期的降级用 `_InfoOnce`**（系统版本不支持的可选 DWM 属性、系统未提供 Button 视觉主题），只有需要排查的故障才用 `_WarnOnce`（会写 critical 文件）；`Refresh()` 刷新期内只把核心主题状态故障（系统应用主题读取、高对比度查询、主题画刷创建失败）存入 `Theme.LastRefreshError` 供 `theme` 应用配置检查判定失败，控件样式、DWM、绘制等局部降级仍只记日志。主题逻辑改动须验证 `Theme.Resolve`/`Normalize` 与 `Constants.NormalizeThemeMode` 的判定一致（纯逻辑，不建窗、不读注册表），通过不等同于 GUI 验收。

`SafeWinGetClientPos(&ww,&wh)` 窗口不存在时返回 false（不抛 `TargetError`）；`SafePixelSearch`/`SafeImageSearch` 的坐标固定相对游戏窗口客户区：每次搜索按 `GameTarget.WinTitle()` 取该窗口客户区左上角换算为屏幕坐标，调用期间切到 `CoordMode "Pixel","Screen"`（`finally` 还原），命中坐标减回客户区坐标。坐标基准不取当前前台窗口，轮询中途切到其他窗口不会改变搜索位置。两个包装把 `PixelSearch`/`ImageSearch` 内部的 GDI `OSError`（搜索区域落在可见桌面外、副屏拔掉、窗口移出屏幕、锁屏/RDP 断开）按"未命中"处理并 **60 秒节流**记 Warn——失败时单次轮询会产生十余个搜索调用，逐次记 Warn 会刷屏、并反复把最近日志抄进 critical 文件。`ImageSearch` 在 AHK v2 无独立 Options 参数，容差/缩放前缀拼在 `ImageFile` 字符串内（如 `"*90 " path`），`ValueError`（图库加载失败）同样按未命中处理，资源缺失不应弹框打断监控。

## key_bind.ahk 的 WM_LBUTTONDOWN 处理

`OnMessage(0x0201, WM_LBUTTONDOWN)` 是进程级回调，会在所有 GUI 的 Edit 控件点击时触发。为防止非设置窗口的 Edit 控件误触发按键录制，回调开头有父窗口检查：`if (KeyBinder.ControlObj.Gui.Hwnd != GuiManager.MainGui.Hwnd) return`。

新增 Edit 控件且不需要按键录制功能时，确保其父窗口不是 `GuiManager.MainGui`。点击非 Edit 区域时自动聚焦取消按钮（`GuiManager.FocusCancelButton()`），取消普通 Edit 控件的选中状态。

## Alt+F4 始终退出

通过 `GuiManager.Start()` 中的 `HotIf` + `Hotkey("!F4", ...)` 动态注册拦截设置窗口的 Alt+F4，始终彻底退出 AFA。标题栏 X 按钮仍由 `ExitOnWindowClose` 设置控制（关闭窗口 or 退出）。

## AHK v2 GUI 布局要点

`xs`/`ys` 引用**最近**的 `Section`（叠加布局中会追到前一个分类的 Section 导致偏移，每组首控件应用绝对坐标如 `x160 y45`）。Text 的 `Center` 仅水平居中，文字要填满控件需去掉固定高度自适应（`hp`）而非依赖 Center。

## 自定义按键编辑窗口（custom_key_editor.ahk）

独立顶层 `Gui`（**不是** `MainGui`）——`KeyBinder` 的 WM_LBUTTONDOWN 父窗口检查据此自动豁免按键录制。单编辑窗口：再次打开直接切换目标行，未保存的修改丢弃。

**打开期间常驻一个 8ms 拾取轮询**（`SetTimer` + `ToolTip` 显示光标处 0-1 比例坐标）与一个 `HotIf` 条件的 `LButton` 热键（无 `~`，条件命中即吞掉该次点击完成拾取，未命中则正常透传；**不要求游戏前台**，条件只对 LButton 按压求值，不在热键判定热路径预算内）。两条身份约束：`HotIf` 条件对象与 `SetTimer` 的函数对象都必须是**唯一实例**（静态属性缓存），否则注销不到、定时器永不停歇。关闭时**先置空 `GuiObj` 再 `Theme.Destroy`**，避免销毁瞬间轮询/条件回调访问已销毁 Gui 的 `Hwnd`（`Gui has no window`）。

把关：`_OnSave` 校验命名（≤50 字符、禁引号/反斜杠/控制字符，与存储文件的读取约束一致）与「功能 + 坐标」（`CustomScriptEngine.Validate`），不合法弹窗拒绝且窗口保持打开。

## 底部状态栏（status_bar.ahk）

`StatusBarHints` 在全部控件之后创建（保证位于窗口最底）：悬停在已登记控件上时显示该控件说明，未悬停时每 `RotateIntervalMs`（10s）随机轮播引导文案，首次打开窗口显示时段问候（进程内仅一次）。说明**以中文原文为键**，显示时才 `I18n.T`（可含 `{1}`，由 `Register` 的 `argsProvider` 实时求值）；`_Hints` 表**以控件 HWND 为键**——AHK 控件对象无法运行时销毁重建，HWND 才稳定。

三条易踩的耦合：① `SetTimer` 的启停必须用**同一函数对象**（`_RotateCallback`），否则定时器永不停歇；② `Init` 的时序是"先 `Register` 后 `Init`"，**故 `Init` 绝不清空 `_Hints`**，窗口重建的清理由 `Reset()` 负责；③ 双缓冲（`WS_EX_COMPOSITED`）下系统按实际 Z 序合成，指示块 `SepLine` 与末尾 1×1 白色占位 Text 重叠，必须显式 `_SetOverlayZ` 置顶，否则白点会浮在指示块上。`OnMessage(0x0200, ...)` 是进程级回调，与 `TabManager` 的同号回调按注册顺序共存，只注册一次。

## "其他设置"页面结构

左侧 Text 导航项（`NavItems`）+ 右侧各分类项内容叠加，经 `_SwitchOtherCategory` 切换 Visible。`OtherCategories` Map（分类名→[控件组, 导航索引]）统一管理，新增分类只需加一行。导航切换有 `force` 参数（标签页切换强制显示、导航点击不传以守卫重复点击）。关于页是纯展示页，保存/应用按钮仍按全局脏状态与冲突状态决定。

「自定义」页的失焦悬停热键复选框在勾选时先弹一次风险确认（`_OnHoverOperateClick`，选“否”回退为未勾选且不产生未保存修改，下次勾选仍会确认；接受后本次运行不再询问），状态栏说明同步标注该开关只影响键盘热键。

## 更新源下拉框

"更新"分类中新增"更新源"下拉框（国内源/GitHub，默认国内源）。切换时 `_OnUpdateSourceChange()` 联动 Token 复选框与输入框两者的 `Enabled` 状态——选国内源时两者灰掉，选 GitHub 时恢复；提示文字保持启用（不随源置灰）。

## Frame155 双写机制

帧率存储有两个 INI 键 — `Frame155` 存文本值（如 "auto"、"90"、"180"、"240+"），`Frame` 存旧版索引（1~7，180 映射为 6；`auto` 落旧索引 3 仅保持键值合法，旧版优先读取 Frame155、无法识别 `auto`，回滚时按旧版默认档位运行）。新版优先读取 Frame155，回退读 Frame 旧序号并转换。保存时双写两个键，`MigrateFrameRate()` 在启动时自动将旧序号迁移到 Frame155。新增手动档位时需同步更新 3 处：`Constants.FrameOptions`（下拉框手动档位）、`Constants.FrameTextToOldIndex`（文本→旧序号）、`Constants.FrameOldIndexToText`（旧序号→文本）。

## GUI 控件统一管理

对于批量重复的控件组（如过帧标签、导航分类），优先使用列表/Map 集中定义再循环遍历（如 `FrameSkipLabels`、`OtherCategories`），避免单个 try 块的 OR 链，便于扩展。

## 顶部标签页管理器（gui.ahk）

`TabItems` 数组描述六个标签（`keyBind`/`quick`/`strongHoldProtocol`/`customKeys`/`specialOps`/`other`），`CanHide` 控制可否隐藏（`other` 不可隐藏；`customKeys` 与 `specialOps` 为管理型标签页可隐藏，隐藏仅失去编辑入口、已绑定按键照常按其类型生效，切到这两页也不改变当前热键组）。

`TabOrder`/`HiddenTabs` 两个 Important 配置项存顺序与隐藏列表，通过两个 **Hidden Edit 表单变量**（`vTabOrder`/`vHiddenTabs`）与 `MainGui["TabOrder"]` 交互——必须放布局链之外（如 `sepCustom` 前），否则破坏自定义页左列 `y+10` 相对定位。

`AppliedTabSettings` 存已应用快照，`IsTabVisible()` 优先读快照、`tabItem.Visible` 是工作态（统计当前可见性直接遍历 `tabItem.Visible`）。眼睛图标统一 `U+E890`（蓝=显示/灰=隐藏），禁止隐藏最后一个功能标签时弹窗。`LastActiveTab` 只记录功能标签页（排除 `other`、`customKeys` 与 `specialOps`），仅在目标页被隐藏时用于回退，不再参与顶部标签的颜色与勾叉计算。

**顶部标签栏有两个独立信息来源，混用会直接产生显示 bug**（v2.3.2 曾把方案模式当成选中态，导致从卫戍协议页切到管理页后其标签一直保持蓝色）：

- **选中态**（文字颜色 `cAccent`、指示线位置）只看 `tabName = "<id>"`，与方案模式无关。
- **方案状态**（✓/✗ 后缀）只看 `IsStrongHoldPlanActive`——它是 `HotkeyService._Group` 在 GUI 侧的镜像（"当前热键组是否为卫戍协议方案"），**不是**"当前是否在卫戍协议页"。管理页（`other`/`customKeys`/`specialOps`）切页不切组，因此镜像保持上一功能页的值，✓/✗ 也随该值显示，无需为管理页单列分支。
- 方案激活时卫戍协议恒标 ✓、常规/快捷恒标 ✗；方案未激活时，只有卫戍协议标签可见才给后缀（常规/快捷 ✓、卫戍协议 ✗），否则三者都不加后缀。
- 带 ✓/✗ 后缀的标签文本由 `_TabTextWithStatus` 生成：标签内空格与后缀前的分隔空格都替换为不换行空格（`U+00A0`）。顶部标签是居中且高度固定为 20px 的 `Text` 控件，默认会按空格自动换行；英文 `Stronghold Protocol ✗` 在 150% 缩放下比标签等分宽度多 1px，用普通空格会让 `✗` 折到被裁掉的第二行，而 `Center` 与 `-Wrap` 无法同时生效。不换行空格保证后缀留在首行，极端 DPI 取整下偶发超宽时仅横向裁切边缘。
- `ApplyTabSettings` 因目标功能页被隐藏而回退到可见页时，先同步 `IsStrongHoldPlanActive` 再发布 `ActiveTabChangeRequested`——热键组回调对比镜像后认为"无变化"，避免同一次回退重复弹方案提示。
- `SwitchTab()` 有一个"同页仍要刷新"的守卫：某个功能页被隐藏时（如隐藏卫戍协议页后按方案切换热键），当前页可能仍停在另一功能页而热键组已切换；此时重复点击当前功能页也必须继续发布 `ActiveTabChangeRequested`，让热键组按页面重新收敛。

## Segoe MDL2 Assets 图标码点

`U+E890`=View（眼睛，可靠）；`U+E8F4`=NewFolder（**不是闭眼**）；`U+E9CE` 在部分系统字形缺失会显示问号。选图标码点前用像素渲染实测确认，不要凭记忆推断。

`game_monitor.ahk`/`core/hotkey/hotkey_actions.ahk` 用 `SetThreadDpiAwarenessContext(-3)` 是局部临时切换（像素检测用），不影响 GUI 主窗口 DPI 基准。

## AHK DPI 与坐标换算

AHK v2 是 **system DPI aware**（非 per-monitor，官方文档明确"not marked as per-monitor DPI-aware"）。`A_ScreenDPI`=主屏 DPI 是正确基准，系统对副屏做 bitmap scaling 并统一坐标——多屏不同缩放下用 `A_ScreenDPI` 换算即可，不要用 `GetDpiForWindow`。

`MouseGetPos` 在 `CoordMode "Mouse","Client"` 下返回**物理像素**，而 GUI `Move()` 用**逻辑像素**（DPI 缩放），两者换算：`物理像素 * 96 / A_ScreenDPI`。同理标签管理器里的 `TabManagerRowStartY`/`RowHeight` 是逻辑像素，拖拽命中判定必须先换算，否则 150% 等缩放下拖拽位置偏移。

## AHK Text 控件运行时改背景色不可靠

`Opt("Background" color)` 对已创建 Text 控件改背景色，文档明确"the control might choose to ignore it"——高亮能显示但取消高亮不刷新，`Sleep -1`/`Redraw()` 均无法绕过。

需要运行时切换背景时用**双控件叠加**（固定背景层 + 高亮层，通过 `Visible` 切换），并将高亮层加入命中测试（`GetTabManagerHit`）。注意 `_ShowControls` 会把组内所有控件设为可见（含高亮层），需在分类切换后重绘重置。

## 动态对齐 vs 绝对坐标

GUI 中右列对齐左列时，用 `GetPos` 动态读取左列控件实际 y 存入类成员（如 `TabManagerTitleY`），而非硬编码绝对坐标——AHK 的 `y+10` 相对"前一个控件底部"（非 Section），绝对坐标估算易随字体/布局漂移。控件尺寸/垂直偏移（`y+4` 等）在各子控件间应统一，否则视觉高度不齐。
