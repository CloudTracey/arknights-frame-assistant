; == GUI管理器 ==

class GuiManager {
    static MainGui := ""
    static WindowName := ""
    static BtnSave := ""
    static BtnDefaultHotkeys := ""
    static BtnCheckGamePath := ""
    static ServerPathsText := ""
    static RunningClientsText := ""
    static ThemeModes := Constants.ThemeModes   ; 主题模式清单唯一来源（Constants）
    static LanguageCodes := ["auto", "zh-Hans", "zh-Hant", "ja-JP", "ko-KR", "en-US"]  ; 顺序与下拉框显示顺序一致
    static LanguageDisplayNames := Map(
        "auto", "Auto",
        "zh-Hans", "中文（简体）",
        "zh-Hant", "中文（繁體）",
        "ja-JP", "日本語",
        "ko-KR", "한국어",
        "en-US", "English (US)"
    )
    static BtnCheckUpdate := ""
    static BtnApply := ""
    static BtnCancel := ""
    static GuiFrame := ""
    static ClickDelay := ""
    static SwitchHotkey := ""
    static IsModified := false
    static HasHotkeyConflicts := false
    static _PrevConflictedControls := Map()  ; 上次冲突控件集合，用于增量字体更新
    static _OverlayZWarned := false  ; 双缓冲叠层调整失败仅告警一次
    static _InitialValues := Map()  ; 初始值快照，用于脏值对比
    static _HoverOperateWarned := false  ; 本次运行是否已确认过失焦悬停热键风险
    static HintUnsaved := ""       ; 提示文字
    static IsStrongHoldPlanActive := false  ; 镜像 HotkeyService._Group：热键组当前是否为卫戍协议方案
    static DefaultTab := ""

    ; 窗口尺寸常量
    static GuiWidth := 720
    static TabWidth := this.GuiWidth / 6   ; 顶部标签创建期宽度（6 个默认标签等分；可见数变化由 LayoutTopTabs 动态重排）
    static ColWidth := this.GuiWidth / 2
    static GuiXMargin := 30
    static BtnW := 100

    ; 存储不同标签页的控件
    static KeybindControls := []      ; 常规作战相关控件
    static QuickControls := [] ; 快捷操作相关控件
    static StrongHoldProtocolControls := [] ; 卫戍协议相关控件
    static SpecialOpsControls := []   ; 特殊操作相关控件
    static _WindowSizeTimer := ""
    static _WindowSizeChoice := 1
    static _DisplayedRecentSize := ""
    static _WindowLimitSignature := ""
    static OtherSettingsControls := [] ; 其他设置相关控件
    static NavItems := []              ; 左侧导航项 Text 控件列表
    static NavIndicators := []        ; 每个导航项的竖线指示器
    static CurrentOtherCategory := "General" ; 当前选中的分类（通用置首位）
    static _BottomBaseY := 0            ; 底部按钮基准 Y 坐标
    static GeneralControls := []       ; "通用"设置控件组
    static DisplayControls := []       ; "显示"设置控件组
    static LaunchControls := []        ; "启动与退出"设置控件组
    static UpdateControls := []        ; "更新"设置控件组
    static CustomControls := []        ; "自定义"设置控件组
    static AboutControls := []         ; "关于"页面控件组
    static LogControls := []           ; "日志"页面控件组
    ; 其他设置分类映射：分类名 → [控件组, 导航索引]
    static OtherCategories := Map(
        "General", [this.GeneralControls, 1],
        "Display", [this.DisplayControls, 2],
        "Launch", [this.LaunchControls, 3],
        "Update", [this.UpdateControls, 4],
        "Custom", [this.CustomControls, 5],
        "Log", [this.LogControls, 6],
        "About", [this.AboutControls, 7]
    )
    static NotOtherControls := [] ; 非其他设置页共享控件
    static FrameRateControls := [] ; 帧率区控件
    static TxtKeybind := ""           ; "常规作战"标签文本
    static TxtQuick := ""             ; "快捷操作"标签文本
    static TxtStrongHoldProtocol := ""  ; "卫戍协议"标签文本
    static TxtOther := ""             ; "其他设置"标签文本
    static TabKeybind := ""           ; "常规作战"标签点击区域
    static TabQuick := ""             ; "快捷操作"标签点击区域
    static TabStrongHoldProtocol := "" ; "卫戍协议"标签点击区域
    static TabOther := ""             ; "其他设置"标签点击区域
    static TabItems := []              ; 标签描述，数组顺序为管理器中的待保存顺序
    static AppliedTabSettings := {Order: [], Visibility: Map()} ; 已保存或应用的顶部标签状态
    static TabFontState := Map() ; 各顶部标签当前字体颜色；必须初始为空 Map，保证首次 _SetTabFontOnce 总会执行 SetFont
    static TabManagerX := 160          ; 管理器列左边缘（内容区左侧）
    static TabManagerTitleY := 0       ; "顶部标签页"标题的 y（锚定"显示"分类内容区顶部）
    static TabManagerRowStartY := 108  ; 第一行的上边缘
    static TabManagerRowWidth := 240   ; 行宽（含"（无法隐藏）"后缀，按最长语言留足空间）
    static TabManagerRowHeight := 30   ; 行高（含间距）
    static TabDragIndex := 0
    static TabDragStartY := 0
    static TabDragMoved := false
    static _TabManagerHandlersRegistered := false
    static _AltF4Registered := false
    static _LanguageChanged := false
    static _EventsSubscribed := false
    static StrongHoldConflictHints := [] ; 非卫戍协议页面上的模式切换提示
    static CurrentTab := ""    ; 当前显示的标签页
    static LastActiveTab := "keyBind"  ; 最后选中的功能标签页（排除 other/customKeys/specialOps 管理页）
    static FrameSkipLabels := Map()     ; 过帧标签控件（用于动态更新文本）
    static FrameSkipDelayKeys := ["FrameSkip16msDelay", "FrameSkip33msDelay", "FrameSkip166msDelay"]
    ; 自定义按键页
    static CustomKeyControls := []      ; 自定义按键页静态控件（按钮/GroupBox/提示语；行控件不入此列表，由行刷新控制显隐）
    static CustomRows := []             ; 预建 12 行：Array<{Label, Edit, Gear}>
    static CustomHotkeyRowStartY := 86  ; 首行 y（对齐常规作战行链）
    static CustomHotkeyRowHeight := 37  ; 行高（含间距）
    static _InitialCustomHotkeys := []  ; 自定义按键快照（脏值对比）
    static TxtCustomKeys := ""          ; "自定义按键"标签文本
    static TabCustomKeys := ""          ; "自定义按键"标签点击区域
    static TxtSpecialOps := ""          ; "特殊操作"标签文本
    static TabSpecialOps := ""          ; "特殊操作"标签点击区域
    ; 具有对应 GUI 控件的 Important 设置；不直接遍历 Config.AllImportant，后者还包含内部字段
    static GuiImportantKeys := ["Frame", "AutoExit", "AutoOpenSettings", "ExitOnWindowClose",
        "DefaultStrongHoldProtocol", "TabOrder", "HiddenTabs", "AutoRunGame", "AutoStartWithGame", "GamePath",
        "UpdateChannel", "UpdateSource", "AutoUpdate", "UseGitHubToken", "GitHubToken", "AutoBeginPause", "AutoBeginSpeed",
        "BackCeaseOperations", "InLevelGuard", "DebugEnabled", "Language", "ThemeMode",
        "WindowSizeMode", "WindowCustomWidth", "WindowCustomHeight"]

    ; 初始化GUI（单例模式）
    static Init() {
        if (this.MainGui != "")
            return

        ; 窗口设置
        this.WindowName := I18n.T("明日方舟帧操小助手 ArknightsFrameAssistant - {1}", Version.Get())
        this.MainGui := Gui(, this.WindowName)
        this.MainGui.MarginX := 0
        ; WS_EX_COMPOSITED 须在创建子控件前启用
        this.MainGui.Opt("+MinimizeBox +E0x02000000") ; WS_EX_COMPOSITED
        Theme.Attach(this.MainGui)
        WinSetTransColor("ffa8a8", this.MainGui)
        Theme.SetFont(this.MainGui, "s9", Metrics.FontFor(I18n.GetCurrent()))
        hWnd := this.MainGui.Hwnd
        this.MainGui.OnEvent("Close", (*) => this._HandleWindowClose())

        ; 创建控件
        this._CreateControls()
        this.LoadTabSettingsFromConfig()
        this.CommitTabSettings(false)
        this.RenderTabManager()

        ; 订阅事件
        this._SubscribeEvents()
        this.RegisterTabManagerMouseHandlers()

        ; 初始化标签页
        if (Config.GetImportant("DefaultStrongHoldProtocol") == "1"
            && this.IsTabVisible("strongHoldProtocol"))
            this.DefaultTab := "strongHoldProtocol"
        else
            this.DefaultTab := "keyBind"
        this.SwitchTab(this.DefaultTab)

        ; 设置托盘菜单
        A_IconTip := "AFA`n" I18n.T("热键已启用")
        A_TrayMenu.Delete
        A_TrayMenu.Add(I18n.T("打开设置界面"), (*) => this.Show())
        A_TrayMenu.Add(I18n.T("启用/禁用热键"), (*) => EventBus.Publish("HotkeyToggleRequested"))
        A_TrayMenu.Add(I18n.T("重启AFA"), (*) => SingleInstance.Restart())
        A_TrayMenu.Add(I18n.T("退出"), (*) => ExitApp())
        A_TrayMenu.Default := I18n.T("打开设置界面")

        ; 根据设置决定是否自动显示
        if (Config.GetImportant("AutoOpenSettings") == "1") {
            this.Show()
        }
    }

    ; 处理设置窗口标题栏关闭按钮和 Alt+F4
    static _HandleWindowClose(*) {
        if (Config.GetImportant("ExitOnWindowClose") == "1") {
            ExitApp()
            return
        }
        EventBus.Publish("SettingsCancelRequested")
    }

    ; 创建所有控件（传奇古法手工硬编码）
    static _CreateControls() {
        ; 添加绑定行
        bindLabelW := this._ComputeBindLabelWidth()
        AddBindRow(LabelText, KeyVar, colX, descKey, argsProvider := "") {
            controls := []
            txt := Theme.Add(this.MainGui, "Text", "x" (colX + 135 - bindLabelW) " y+16 w" bindLabelW " Right +0x200", LabelText)
            edit := Theme.Add(this.MainGui, "Edit", "x" (colX + 155) " yp-4 w140 Center -TabStop Uppercase v" KeyVar, Config.GetHotkey(KeyVar))
            StatusBarHints.Register(txt, descKey, argsProvider)
            StatusBarHints.Register(edit, descKey, argsProvider)
            controls.Push(txt)
            controls.Push(edit)
            return controls
        }

        ; 让text控件假装自己是tab控件
        Theme.SetFont(this.MainGui, "s9")
        this.TxtKeybind := Theme.Add(this.MainGui, "Text", "x0 y5 h20 w" this.TabWidth " Center Section cAccent", I18n.T("常规作战"))
        this.TabKeybind := Theme.Add(this.MainGui, "Text", "xs y0 h25 w" this.TabWidth " Center BackgroundTrans")
        this.TxtQuick := Theme.Add(this.MainGui, "Text", "ys h20 w" this.TabWidth " Center Section", I18n.T("快捷操作"))
        this.TabQuick := Theme.Add(this.MainGui, "Text", "xs y0 h25 w" this.TabWidth " Center BackgroundTrans")
        this.TxtStrongHoldProtocol := Theme.Add(this.MainGui, "Text", "ys h20 w" this.TabWidth " Center Section", I18n.T("卫戍协议"))
        this.TabStrongHoldProtocol := Theme.Add(this.MainGui, "Text", "xs y0 h25 w" this.TabWidth " Center BackgroundTrans")
        this.TxtOther := Theme.Add(this.MainGui, "Text", "ys h20 w" this.TabWidth " Center Section", I18n.T("其他设置"))
        this.TabOther := Theme.Add(this.MainGui, "Text", "xs y0 h25 w" this.TabWidth " Center BackgroundTrans")
        this.TxtCustomKeys := Theme.Add(this.MainGui, "Text", "ys h20 w" this.TabWidth " Center Section", I18n.T("自定义按键"))
        this.TabCustomKeys := Theme.Add(this.MainGui, "Text", "xs y0 h25 w" this.TabWidth " Center BackgroundTrans")
        this.TxtSpecialOps := Theme.Add(this.MainGui, "Text", "ys h20 w" this.TabWidth " Center Section", I18n.T("特殊操作"))
        this.TabSpecialOps := Theme.Add(this.MainGui, "Text", "xs y0 h25 w" this.TabWidth " Center BackgroundTrans")
        ; 为标签添加点击事件
        this.TabKeybind.OnEvent("Click", (*) => this.SwitchTab("keyBind"))
        this.TabQuick.OnEvent("Click", (*) => this.SwitchTab("quick"))
        this.TabStrongHoldProtocol.OnEvent("Click", (*) => this.SwitchTab("strongHoldProtocol"))
        this.TabOther.OnEvent("Click", (*) => this.SwitchTab("other"))
        this.TabCustomKeys.OnEvent("Click", (*) => this.SwitchTab("customKeys"))
        this.TabSpecialOps.OnEvent("Click", (*) => this.SwitchTab("specialOps"))
        StatusBarHints.Register(this.TxtKeybind, "切换到「常规作战」页面")
        StatusBarHints.Register(this.TxtQuick, "切换到「快捷操作」页面")
        StatusBarHints.Register(this.TxtStrongHoldProtocol, "切换到「卫戍协议」页面")
        StatusBarHints.Register(this.TxtOther, "切换到「其他设置」页面")
        StatusBarHints.Register(this.TxtCustomKeys, "切换到「自定义按键」页面")
        StatusBarHints.Register(this.TxtSpecialOps, "切换到「特殊操作」页面")
        StatusBarHints.Register(this.TabKeybind, "切换到「常规作战」页面")
        StatusBarHints.Register(this.TabQuick, "切换到「快捷操作」页面")
        StatusBarHints.Register(this.TabStrongHoldProtocol, "切换到「卫戍协议」页面")
        StatusBarHints.Register(this.TabOther, "切换到「其他设置」页面")
        StatusBarHints.Register(this.TabCustomKeys, "切换到「自定义按键」页面")
        StatusBarHints.Register(this.TabSpecialOps, "切换到「特殊操作」页面")
        this.TabItems := [
            {
                Id: "keyBind",
                Label: I18n.T("常规作战"),
                TextControl: this.TxtKeybind,
                ClickControl: this.TabKeybind,
                CanHide: true,
                Visible: true
            },
            {
                Id: "quick",
                Label: I18n.T("快捷操作"),
                TextControl: this.TxtQuick,
                ClickControl: this.TabQuick,
                CanHide: true,
                Visible: true
            },
            {
                Id: "strongHoldProtocol",
                Label: I18n.T("卫戍协议"),
                TextControl: this.TxtStrongHoldProtocol,
                ClickControl: this.TabStrongHoldProtocol,
                CanHide: true,
                Visible: true
            },
            {
                Id: "customKeys",
                Label: I18n.T("自定义按键"),
                TextControl: this.TxtCustomKeys,
                ClickControl: this.TabCustomKeys,
                CanHide: true,
                Visible: true
            },
            {
                Id: "specialOps",
                Label: I18n.T("特殊操作"),
                TextControl: this.TxtSpecialOps,
                ClickControl: this.TabSpecialOps,
                CanHide: true,
                Visible: true
            },
            {
                Id: "other",
                Label: I18n.T("其他设置"),
                TextControl: this.TxtOther,
                ClickControl: this.TabOther,
                CanHide: false,
                Visible: true
            }
        ]

        this.TabIndicator := Theme.Add(this.MainGui, "Text", "x0 y23 w" this.TabWidth " h2 BackgroundAccent +E0x20") ; 双缓冲下延后绘制，避免被重叠标签背景遮挡
        Theme.Add(this.MainGui, "Text", "x0 y25 w" this.GuiWidth " h1 BackgroundBorder") ; 分割线
        ; 标签数 ≠ 4 时创建期即按实际可见数等分，避免首显前顶部溢出/整窗变宽
        this.LayoutTopTabs()

        ; -- 常规作战 --
        ; 常规作战 - 左列
        combatItems := this._GetSchemaItems("combat")
        combatHalf := Ceil(combatItems.Length / 2)
        bindColX := 0
        Theme.Add(this.MainGui, "GroupBox", "x0 y35 w" this.ColWidth " h0 Section vKeybindLeftGroup", "")
        this.KeybindControls.Push(this.MainGui["KeybindLeftGroup"])

        for i, item in combatItems {
            if (i = combatHalf + 1) {
                ; 常规作战 - 右列
                Theme.Add(this.MainGui, "GroupBox", "x" this.ColWidth " ys w" this.ColWidth " h0 Section vKeybindRightGroup", "")
                this.KeybindControls.Push(this.MainGui["KeybindRightGroup"])
                bindColX := this.ColWidth
            }
            skipArgs := ""
            if (item.id = "16ms")
                skipArgs := (*) => [Config.GetCustom("FrameSkip16msDelay")]
            else if (item.id = "33ms")
                skipArgs := (*) => [Config.GetCustom("FrameSkip33msDelay")]
            else if (item.id = "166ms")
                skipArgs := (*) => [Config.GetCustom("FrameSkip166msDelay")]
            row := AddBindRow(I18n.T(item.nameKey), item.id, bindColX, item.descKey, skipArgs)
            this.KeybindControls.Push(row*)
            if (item.id = "16ms" || item.id = "33ms" || item.id = "166ms")
                this.FrameSkipLabels[item.id] := row[1]
        }
        ; 空白占位
        placeholderKeybind := Theme.Add(this.MainGui, "Text", "xs+45 y+-10 w90 h0 Right +0x200")
        this.KeybindControls.Push(placeholderKeybind)

        ; 常规作战提示语
        Theme.SetFont(this.MainGui, "s9 cAccent")
        hintKeybind1 := Theme.Add(this.MainGui, "Text", "x0 yp+40 w" this.GuiWidth " Center",
            I18n.T("点击输入框修改按键，使用【BACKSPACE/DELETE】清除按键"))
        Theme.SetFont(this.MainGui, "s9 cAccent bold")
        hintKeybind2 := Theme.Add(this.MainGui, "Text", "x0 y+8 w" this.GuiWidth " Center", I18n.T("为避免冲突，切换到此页面时“卫戍协议”按键将被禁用"))
        Theme.SetFont(this.MainGui, "s9 cText Norm")
        this.KeybindControls.Push(hintKeybind1)
        this.KeybindControls.Push(hintKeybind2)
        this.StrongHoldConflictHints.Push(hintKeybind2)

        sepKeybind := Theme.Add(this.MainGui, "Text", "x" this.GuiXMargin " y+15 w" this.GuiWidth - 60 " h1 BackgroundBorder") ; 分割线
        this.FrameRateControls.Push(sepKeybind)

        ; 帧率行：下拉框对齐按键 Edit 列；标签按实测宽度重定宽，右缘固定 135
        txtFrame := Theme.Add(this.MainGui, "Text", "x0 y+20 Right", I18n.T("游戏内帧率"))
        txtFrame.GetPos(&frameX, &frameY, &frameW)
        frameW := Max(90, frameW + 2)  ; +2px 安全余量
        txtFrame.Move(Max(0, 135 - frameW), frameY, frameW)
        this.GuiFrame := Theme.Add(this.MainGui, "DropDownList", "x155 y+-18 w140 vFrame", this._BuildFrameLabels())
        this.GuiFrame.OnEvent("Change", (*) => this.TrackChange("Frame"))
        StatusBarHints.Register(this.GuiFrame, "游戏内的帧率")
        frameText := Config.GetImportant("Frame")
        this.MainGui["Frame"].Value := this._FrameTextToIndex(frameText)
        this.FrameRateControls.Push(txtFrame)
        this.FrameRateControls.Push(this.GuiFrame)

        this.GuiFrame.GetPos(, &auxRowY)
        auxRowY -= 2
        auxRowX := 404

        checkboxBackCease := Theme.Add(this.MainGui, "Checkbox", "x" auxRowX " y" auxRowY " h24 vBackCeaseOperations", I18n.T(" 使用“返回上级菜单”放弃行动"))
        checkboxBackCease.OnEvent("Click", (*) => this.TrackChange("BackCeaseOperations"))
        StatusBarHints.Register(checkboxBackCease, "使“返回上级菜单”按下ESC的同时按下“放弃行动”键")
        this.MainGui["BackCeaseOperations"].Value := Config.GetImportant("BackCeaseOperations")
        this.QuickControls.Push(checkboxBackCease)

        ; 关卡守卫开关
        checkboxCombatGuard := Theme.Add(this.MainGui, "Checkbox", "x0 y" auxRowY " h24 vInLevelGuard", I18n.T(" 仅在关卡内启用常规作战热键（实验性）"))
        checkboxCombatGuard.GetPos(&cbGX, &cbGY, &cbGW)
        checkboxCombatGuard.Move(Min(auxRowX, 708 - cbGW), cbGY, cbGW)
        checkboxCombatGuard.OnEvent("Click", (*) => this.TrackChange("InLevelGuard"))
        StatusBarHints.Register(checkboxCombatGuard, "识别关卡界面，在关卡界面外禁用常规作战热键，避免误触发")
        this.MainGui["InLevelGuard"].Value := Config.GetImportant("InLevelGuard")
        this.KeybindControls.Push(checkboxCombatGuard)

        ; 帧数设置提示语
        Theme.SetFont(this.MainGui, "s9 cAccent")
        hintFrame1 := Theme.Add(this.MainGui, "Text", "x0 y+15 w" this.GuiWidth " Center",
            I18n.T("选择“自动适配”时，AFA 会自动读取游戏内帧率与屏幕刷新率"))
        this.FrameRateControls.Push(hintFrame1)
        hintFrame2 := Theme.Add(this.MainGui, "Text", "x0 y+8 w" this.GuiWidth " Center",
            I18n.T("手动选择档位时，请确保与游戏实际帧率一致；开启垂直同步时请按屏幕刷新率选择"))
        Theme.SetFont(this.MainGui, "s9 cText")
        this.FrameRateControls.Push(hintFrame2)

        hintFrame2.GetPos(, &y, , &h)   ; 取底部提示语底部作为所有标签页的底部基准
        this._BottomBaseY := y + h

        ; -- 快捷操作 --
        ; 快捷操作 - 左列
        quickItems := this._GetSchemaItems("quick")
        quickHalf := Ceil(quickItems.Length / 2)
        bindColX := 0
        Theme.Add(this.MainGui, "GroupBox", "x0 y35 w" this.ColWidth " h0 Section vQuickLeftGroup", "")
        this.QuickControls.Push(this.MainGui["QuickLeftGroup"])

        for i, item in quickItems {
            if (i = quickHalf + 1) {
                ; 快捷操作 - 右列
                Theme.Add(this.MainGui, "GroupBox", "x" this.ColWidth " ys w" this.ColWidth " h0 Section vQuickRightGroup", "")
                this.QuickControls.Push(this.MainGui["QuickRightGroup"])
                bindColX := this.ColWidth
            }
            this.QuickControls.Push(AddBindRow(I18n.T(item.nameKey), item.id, bindColX, item.descKey)*)
        }
        ; 空白占位
        placeholderQuick := Theme.Add(this.MainGui, "Text", "xs+45 y+-10 w90 h0 Right +0x200")
        this.QuickControls.Push(placeholderQuick)

        ; 快捷操作提示语
        Theme.SetFont(this.MainGui, "s9 cAccent")
        hintQuick1 := Theme.Add(this.MainGui, "Text", "x0 yp+40 w" this.GuiWidth " Center",
            I18n.T("点击输入框修改按键，使用【BACKSPACE/DELETE】清除按键"))
        Theme.SetFont(this.MainGui, "s9 cAccent bold")
        hintQuick3 := Theme.Add(this.MainGui, "Text", "x0 y+8 w" this.GuiWidth " Center", I18n.T("为避免冲突，切换到此页面时“卫戍协议”按键将被禁用"))
        Theme.SetFont(this.MainGui, "s9 cText Norm")
        this.QuickControls.Push(hintQuick1)
        this.QuickControls.Push(hintQuick3)
        this.StrongHoldConflictHints.Push(hintQuick3)

        ; -- 卫戍协议 --
        ; 卫戍协议 - 左列
        strongHoldItems := this._GetSchemaItems("strongHold")
        strongHoldHalf := Floor(strongHoldItems.Length / 2)
        bindColX := 0
        Theme.Add(this.MainGui, "GroupBox", "x0 y35 w" this.ColWidth " h0 Section vStrongHoldProtocolLeftGroup", "")
        this.StrongHoldProtocolControls.Push(this.MainGui["StrongHoldProtocolLeftGroup"])

        for i, item in strongHoldItems {
            if (i = strongHoldHalf + 1) {
                ; 卫戍协议 - 右列
                Theme.Add(this.MainGui, "GroupBox", "x" this.ColWidth " ys w" this.ColWidth " h0 Section vStrongHoldProtocolRightGroup",
                    "")
                this.StrongHoldProtocolControls.Push(this.MainGui["StrongHoldProtocolRightGroup"])
                bindColX := this.ColWidth
            }
            this.StrongHoldProtocolControls.Push(AddBindRow(I18n.T(item.nameKey), item.id, bindColX, item.descKey)*)
        }
        ; 空白占位
        placeholderStrongHoldProtocol := Theme.Add(this.MainGui, "Text", "xs+45 y+-10 w90 h0 Right +0x200")
        this.StrongHoldProtocolControls.Push(placeholderStrongHoldProtocol)

        ; 卫戍协议提示语
        Theme.SetFont(this.MainGui, "s9 cAccent")
        hintStrongHoldProtocol1 := Theme.Add(this.MainGui, "Text", "x0 yp+40 w" this.GuiWidth " Center",
            I18n.T("点击输入框修改按键，使用【BACKSPACE/DELETE】清除按键"))
        Theme.SetFont(this.MainGui, "s9 cAccent bold")
        hintStrongHoldProtocol2 := Theme.Add(this.MainGui, "Text", "x0 y+8 w" this.GuiWidth " Center",
            I18n.T("为避免冲突，切换到此页面时“常规作战”、“快捷操作”按键将被禁用"))
        Theme.SetFont(this.MainGui, "s9 cText Norm")
        this.StrongHoldProtocolControls.Push(hintStrongHoldProtocol1)
        this.StrongHoldProtocolControls.Push(hintStrongHoldProtocol2)

        ; -- 自定义按键 --
        ; 两列 GroupBox，每列 6 行
        btnAddCustom := Theme.Add(this.MainGui, "Button", "x" this.GuiXMargin " y40 w110 h24 vBtnAddCustom", I18n.T("新增按键"))
        btnAddCustom.OnEvent("Click", (*) => this._OnAddCustomHotkey())
        StatusBarHints.Register(btnAddCustom, "新增自定义按键，点击齿轮编辑名称、类型、功能与坐标")
        this.CustomKeyControls.Push(btnAddCustom)

        Theme.Add(this.MainGui, "GroupBox", "x0 y70 w" this.ColWidth " h0 Section vCustomLeftGroup", "")
        this.CustomKeyControls.Push(this.MainGui["CustomLeftGroup"])
        Theme.Add(this.MainGui, "GroupBox", "x" this.ColWidth " ys w" this.ColWidth " h0 Section vCustomRightGroup", "")
        this.CustomKeyControls.Push(this.MainGui["CustomRightGroup"])

        loop Constants.CustomHotkeyMax
            this._CreateCustomHotkeyRow(A_Index)

        ; 自定义按键提示语
        Theme.SetFont(this.MainGui, "s9 cAccent")
        hintCustom2 := Theme.Add(this.MainGui, "Text", "x0 y+20 w" this.GuiWidth " Center",
            I18n.T("按键类型决定生效范围：全局按键始终生效；常规作战类仅在作战关卡内生效；"))
        this.CustomKeyControls.Push(hintCustom2)
        hintCustom3 := Theme.Add(this.MainGui, "Text", "x0 y+8 w" this.GuiWidth " Center",
            I18n.T("快捷操作类在未启用卫戍协议方案时全局生效；卫戍协议类仅在启用卫戍协议方案时生效"))
        this.CustomKeyControls.Push(hintCustom3)
        Theme.SetFont(this.MainGui, "s9 cText")

        ; -- 特殊操作 --
        specialOpsSepY := 48
        specialOpsRowY := specialOpsSepY + 18
        ; 开局暂停
        sepSpecialOpsPause := Theme.Add(this.MainGui, "Text", "x" this.GuiXMargin " y" specialOpsSepY " w" this.GuiWidth - 60 " h1 BackgroundBorder Center Section")
        sepSpecialOpsPauseTxt := Theme.Add(this.MainGui, "Text", "xs+40 y+-9 Center cMuted", I18n.T("  开局暂停  "))
        this._SetOverlayZ(sepSpecialOpsPauseTxt, 0)
        this.SpecialOpsControls.Push(sepSpecialOpsPause)
        this.SpecialOpsControls.Push(sepSpecialOpsPauseTxt)

        checkboxSpecialOpsPause := Theme.Add(this.MainGui, "Checkbox", "x" this.GuiXMargin " y" specialOpsRowY " h24 vAutoBeginPause", I18n.T(" 启用开局自动暂停"))
        checkboxSpecialOpsPause.OnEvent("Click", (*) => this.TrackChange("AutoBeginPause"))
        StatusBarHints.Register(checkboxSpecialOpsPause, "进入关卡时自动按下暂停，按下绑定的快捷键可切换功能启用或停用")
        this.MainGui["AutoBeginPause"].Value := Config.GetImportant("AutoBeginPause")
        this.SpecialOpsControls.Push(checkboxSpecialOpsPause)

        txtSpecialOpsPauseToggle := Theme.Add(this.MainGui, "Text", "x" this.GuiXMargin " y" (specialOpsRowY + 33),
            I18n.T("「启用/禁用开局自动暂停」快捷键"))
        editSpecialOpsPauseToggle := Theme.Add(this.MainGui, "Edit", "x+20 yp-4 w140 Center -TabStop Uppercase vAutoBeginPauseSwitch",
            Config.GetHotkey("AutoBeginPauseSwitch"))
        StatusBarHints.Register(txtSpecialOpsPauseToggle, "按下后切换开局自动暂停的启用/禁用")
        StatusBarHints.Register(editSpecialOpsPauseToggle, "按下后切换开局自动暂停的启用/禁用")
        this.SpecialOpsControls.Push(txtSpecialOpsPauseToggle)
        this.SpecialOpsControls.Push(editSpecialOpsPauseToggle)

        txtSpecialOpsPauseHold := Theme.Add(this.MainGui, "Text", "x" this.GuiXMargin " y" (specialOpsRowY + 66),
            I18n.T("「按住开局暂停」快捷键"))
        editSpecialOpsPauseHold := Theme.Add(this.MainGui, "Edit", "x+20 yp-4 w140 Center -TabStop Uppercase vAutoBeginPauseHold",
            Config.GetHotkey("AutoBeginPauseHold"))
        StatusBarHints.Register(txtSpecialOpsPauseHold, "在关卡加载时按住，进入关卡后会自动暂停（不受「启用开局自动暂停」勾选与否的影响）")
        StatusBarHints.Register(editSpecialOpsPauseHold, "在关卡加载时按住，进入关卡后会自动暂停（不受「启用开局自动暂停」勾选与否的影响）")
        this.SpecialOpsControls.Push(txtSpecialOpsPauseHold)
        this.SpecialOpsControls.Push(editSpecialOpsPauseHold)

        ; 开局二倍速
        specialOpsSpeedSepY := specialOpsRowY + 66 + 48
        specialOpsSpeedRowY := specialOpsSpeedSepY + 18
        sepSpecialOpsSpeed := Theme.Add(this.MainGui, "Text", "x" this.GuiXMargin " y" specialOpsSpeedSepY " w" this.GuiWidth - 60 " h1 BackgroundBorder Center Section")
        sepSpecialOpsSpeedTxt := Theme.Add(this.MainGui, "Text", "xs+40 y+-9 Center cMuted", I18n.T("  开局二倍速  "))
        this._SetOverlayZ(sepSpecialOpsSpeedTxt, 0)
        this.SpecialOpsControls.Push(sepSpecialOpsSpeed)
        this.SpecialOpsControls.Push(sepSpecialOpsSpeedTxt)

        checkboxSpecialOpsSpeed := Theme.Add(this.MainGui, "Checkbox", "x" this.GuiXMargin " y" specialOpsSpeedRowY " h24 vAutoBeginSpeed", I18n.T(" 启用开局自动二倍速"))
        checkboxSpecialOpsSpeed.OnEvent("Click", (*) => this.TrackChange("AutoBeginSpeed"))
        StatusBarHints.Register(checkboxSpecialOpsSpeed, "进入关卡时自动切换到二倍速")
        this.MainGui["AutoBeginSpeed"].Value := Config.GetImportant("AutoBeginSpeed")
        this.SpecialOpsControls.Push(checkboxSpecialOpsSpeed)

        txtSpecialOpsSpeedToggle := Theme.Add(this.MainGui, "Text", "x" this.GuiXMargin " y" (specialOpsSpeedRowY + 33),
            I18n.T("「启用/禁用开局自动二倍速」快捷键"))
        editSpecialOpsSpeedToggle := Theme.Add(this.MainGui, "Edit", "x+20 yp-4 w140 Center -TabStop Uppercase vAutoBeginSpeedSwitch",
            Config.GetHotkey("AutoBeginSpeedSwitch"))
        StatusBarHints.Register(txtSpecialOpsSpeedToggle, "按下后切换开局自动二倍速的启用/禁用")
        StatusBarHints.Register(editSpecialOpsSpeedToggle, "按下后切换开局自动二倍速的启用/禁用")
        this.SpecialOpsControls.Push(txtSpecialOpsSpeedToggle)
        this.SpecialOpsControls.Push(editSpecialOpsSpeedToggle)

        ; 游戏音量
        specialOpsVolumeSepY := specialOpsSpeedRowY + 33 + 48
        specialOpsVolumeRowY := specialOpsVolumeSepY + 24
        sepSpecialOpsVolume := Theme.Add(this.MainGui, "Text", "x" this.GuiXMargin " y" specialOpsVolumeSepY " w" this.GuiWidth - 60 " h1 BackgroundBorder Center Section")
        sepSpecialOpsVolumeTxt := Theme.Add(this.MainGui, "Text", "xs+40 y+-9 Center cMuted", I18n.T("  游戏音量控制  "))
        this._SetOverlayZ(sepSpecialOpsVolumeTxt, 0)
        this.SpecialOpsControls.Push(sepSpecialOpsVolume)
        this.SpecialOpsControls.Push(sepSpecialOpsVolumeTxt)

        volumeUpState := IsObject(HotkeySchema.GetItem("VolumeUp")) ? "" : " Disabled"
        volumeDownState := IsObject(HotkeySchema.GetItem("VolumeDown")) ? "" : " Disabled"
        volumeMuteState := IsObject(HotkeySchema.GetItem("VolumeMute")) ? "" : " Disabled"

        txtVolumeUp := Theme.Add(this.MainGui, "Text", "x" this.GuiXMargin " y" specialOpsVolumeRowY,
            I18n.T("提高游戏音量"))
        editVolumeUp := Theme.Add(this.MainGui, "Edit", "x+20 yp-4 w140 Center -TabStop Uppercase vVolumeUp" volumeUpState, "")
        StatusBarHints.Register(txtVolumeUp, "提高游戏客户端在 Windows 音量合成器中的音量")
        StatusBarHints.Register(editVolumeUp, "提高游戏客户端在 Windows 音量合成器中的音量")
        this.SpecialOpsControls.Push(txtVolumeUp)
        this.SpecialOpsControls.Push(editVolumeUp)

        txtVolumeDown := Theme.Add(this.MainGui, "Text", "x" this.GuiXMargin " y" (specialOpsVolumeRowY + 33),
            I18n.T("降低游戏音量"))
        editVolumeDown := Theme.Add(this.MainGui, "Edit", "x+20 yp-4 w140 Center -TabStop Uppercase vVolumeDown" volumeDownState, "")
        StatusBarHints.Register(txtVolumeDown, "降低游戏客户端在 Windows 音量合成器中的音量")
        StatusBarHints.Register(editVolumeDown, "降低游戏客户端在 Windows 音量合成器中的音量")
        this.SpecialOpsControls.Push(txtVolumeDown)
        this.SpecialOpsControls.Push(editVolumeDown)

        txtVolumeMute := Theme.Add(this.MainGui, "Text", "x" this.GuiXMargin " y" (specialOpsVolumeRowY + 66),
            I18n.T("静音"))
        editVolumeMute := Theme.Add(this.MainGui, "Edit", "x+20 yp-4 w140 Center -TabStop Uppercase vVolumeMute" volumeMuteState, "")
        StatusBarHints.Register(txtVolumeMute, "切换游戏客户端的静音状态")
        StatusBarHints.Register(editVolumeMute, "切换游戏客户端的静音状态")
        this.SpecialOpsControls.Push(txtVolumeMute)
        this.SpecialOpsControls.Push(editVolumeMute)
        this._CreateWindowModeControls(specialOpsVolumeRowY + 101)

        ; -- 其他设置 --
        ; 导航区域右侧分割线
        dividerHeight := this._BottomBaseY + 20 - 38
        this.OtherSettingsControls.Push(Theme.Add(this.MainGui, "Text", "x130 y38 w1 h" dividerHeight " BackgroundBorder"))

        ; 其他设置 - 左侧导航
        ; 导航项"通用"
        Theme.SetFont(this.MainGui, "s9 cAccent")
        navGeneral := Theme.Add(this.MainGui, "Text", "x0 y40 w130 Center Section", I18n.T("通用"))
        navGeneral.OnEvent("Click", (*) => this._SwitchOtherCategory("General"))
        StatusBarHints.Register(navGeneral, "切换到「通用」设置分类")
        this.NavItems.Push(navGeneral)
        this.OtherSettingsControls.Push(navGeneral)

        ; 竖线指示器——跟随导航项高度
        this.NavIndicators := []
        this.NavIndicators.Push(Theme.Add(this.MainGui, "Text", "xp yp w3 hp BackgroundAccent"))
        this.OtherSettingsControls.Push(this.NavIndicators[1])

        ; 恢复默认字体
        Theme.SetFont(this.MainGui, "s9 cText norm")

        ; 导航项"显示"（未选中态）
        navDisplay := Theme.Add(this.MainGui, "Text", "xs y+m w130 Center", I18n.T("显示"))
        navDisplay.OnEvent("Click", (*) => this._SwitchOtherCategory("Display"))
        StatusBarHints.Register(navDisplay, "切换到「显示」设置分类")
        this.NavItems.Push(navDisplay)
        this.OtherSettingsControls.Push(navDisplay)
        this.NavIndicators.Push(Theme.Add(this.MainGui, "Text", "xp yp w3 hp BackgroundAccent Hidden"))
        this.OtherSettingsControls.Push(this.NavIndicators[2])

        ; 导航项"启动与退出"（未选中态）
        navLaunch := Theme.Add(this.MainGui, "Text", "xs y+m w130 Center", I18n.T("启动与退出"))
        navLaunch.OnEvent("Click", (*) => this._SwitchOtherCategory("Launch"))
        StatusBarHints.Register(navLaunch, "切换到「启动与退出」设置分类")
        this.NavItems.Push(navLaunch)
        this.OtherSettingsControls.Push(navLaunch)
        this.NavIndicators.Push(Theme.Add(this.MainGui, "Text", "xp yp w3 hp BackgroundAccent Hidden"))
        this.OtherSettingsControls.Push(this.NavIndicators[3])

        ; 导航项"更新"（未选中态）
        navUpdate := Theme.Add(this.MainGui, "Text", "xs y+m w130 Center", I18n.T("更新"))
        navUpdate.OnEvent("Click", (*) => this._SwitchOtherCategory("Update"))
        StatusBarHints.Register(navUpdate, "切换到「更新」设置分类")
        this.NavItems.Push(navUpdate)
        this.OtherSettingsControls.Push(navUpdate)
        this.NavIndicators.Push(Theme.Add(this.MainGui, "Text", "xp yp w3 hp BackgroundAccent Hidden"))
        this.OtherSettingsControls.Push(this.NavIndicators[4])

        ; 导航项"自定义"（未选中态）
        navCustom := Theme.Add(this.MainGui, "Text", "xs y+m w130 Center", I18n.T("自定义"))
        navCustom.OnEvent("Click", (*) => this._SwitchOtherCategory("Custom"))
        StatusBarHints.Register(navCustom, "切换到「自定义」设置分类")
        this.NavItems.Push(navCustom)
        this.OtherSettingsControls.Push(navCustom)
        this.NavIndicators.Push(Theme.Add(this.MainGui, "Text", "xp yp w3 hp BackgroundAccent Hidden"))
        this.OtherSettingsControls.Push(this.NavIndicators[5])

        ; 导航项"日志"（未选中态）
        navLog := Theme.Add(this.MainGui, "Text", "xs y+m w130 Center", I18n.T("日志"))
        navLog.OnEvent("Click", (*) => this._SwitchOtherCategory("Log"))
        StatusBarHints.Register(navLog, "切换到「日志」设置分类")
        this.NavItems.Push(navLog)
        this.OtherSettingsControls.Push(navLog)
        this.NavIndicators.Push(Theme.Add(this.MainGui, "Text", "xp yp w3 hp BackgroundAccent Hidden"))
        this.OtherSettingsControls.Push(this.NavIndicators[6])

        ; 导航项"关于"（未选中态）
        navAbout := Theme.Add(this.MainGui, "Text", "xs y+m w130 Center", I18n.T("关于"))
        navAbout.OnEvent("Click", (*) => this._SwitchOtherCategory("About"))
        StatusBarHints.Register(navAbout, "切换到「关于」设置分类")
        this.NavItems.Push(navAbout)
        this.OtherSettingsControls.Push(navAbout)
        this.NavIndicators.Push(Theme.Add(this.MainGui, "Text", "xp yp w3 hp BackgroundAccent Hidden"))
        this.OtherSettingsControls.Push(this.NavIndicators[7])

        ; 其他设置 - 右侧内容区
        ; 分类"通用"
        sepGeneral := Theme.Add(this.MainGui, "Text", "x160 y48 w530 h1 BackgroundBorder Center Section")
        sepGeneralTxt := Theme.Add(this.MainGui, "Text", "xs+40 y+-9 Center cMuted", I18n.T("  通用设置  "))
        this._SetOverlayZ(sepGeneralTxt, 0)
        this.GeneralControls.Push(sepGeneral)
        this.GeneralControls.Push(sepGeneralTxt)

        ; 界面语言
        txtLanguage := Theme.Add(this.MainGui, "Text", "xs y+16", I18n.T("界面语言"))
        ddLanguage := Theme.Add(this.MainGui, "DropDownList", "x+10 yp-3 w140 vLanguage", this._BuildLanguageLabels())
        ddLanguage.OnEvent("Change", (*) => this.TrackChange("Language"))
        StatusBarHints.Register(ddLanguage, "修改AFA的界面语言")
        this.MainGui["Language"].Value := this._LanguageToIndex(Config.GetImportant("Language"))
        this.GeneralControls.Push(txtLanguage)
        this.GeneralControls.Push(ddLanguage)

        ; 分类"显示"
        sepDisplay := Theme.Add(this.MainGui, "Text", "x160 y48 w530 h1 BackgroundBorder Center Section")
        sepDisplayTxt := Theme.Add(this.MainGui, "Text", "xs+40 y+-9 Center cMuted", I18n.T("  显示设置  "))
        this._SetOverlayZ(sepDisplayTxt, 0)
        this.DisplayControls.Push(sepDisplay)
        this.DisplayControls.Push(sepDisplayTxt)
        sepDisplay.GetPos(, &displayTopY)
        txtTheme := Theme.Add(this.MainGui, "Text", "x160 y" (displayTopY + 22), I18n.T("界面主题"))
        themeLabels := [I18n.T("跟随系统"), I18n.T("浅色"), I18n.T("深色")]
        themeWidth := 160
        for label in themeLabels
            themeWidth := Max(themeWidth, Metrics.TextWidth(label) + 36)
        ddTheme := Theme.Add(this.MainGui, "DropDownList", "x+12 yp-3 w" themeWidth " vThemeMode", themeLabels)
        ddTheme.Value := this._ThemeToIndex(Config.GetImportant("ThemeMode"))
        ddTheme.OnEvent("Change", (*) => this.TrackChange("ThemeMode"))
        StatusBarHints.Register(ddTheme, "修改AFA的界面主题")
        this.DisplayControls.Push(txtTheme, ddTheme)
        txtTheme.GetPos(, &txtThemeY, , &txtThemeH)
        this.TabManagerTitleY := txtThemeY + txtThemeH + 16

        ; 分类"启动与退出"
        sepLaunch := Theme.Add(this.MainGui, "Text", "x160 y48 w530 h1 BackgroundBorder Center Section")
        sepLaunchTxt := Theme.Add(this.MainGui, "Text", "xs+40 y+-9 Center cMuted", I18n.T("  启动与退出设置  "))
        this._SetOverlayZ(sepLaunchTxt, 0)
        this.LaunchControls.Push(sepLaunch)
        this.LaunchControls.Push(sepLaunchTxt)

        ; 自动关闭
        checkboxAutoExit := Theme.Add(this.MainGui, "Checkbox", "xs y+12 h24 vAutoExit", I18n.T(" 随游戏进程关闭自动退出（强烈建议开启）"))
        checkboxAutoExit.OnEvent("Click", (*) => this.TrackChange("AutoExit"))
        StatusBarHints.Register(checkboxAutoExit, "切换是否在所有游戏进程退出时自动关闭AFA")
        this.MainGui["AutoExit"].Value := Config.GetImportant("AutoExit")
        this.LaunchControls.Push(checkboxAutoExit)

        ; 自动打开设置
        checkboxAutoOpenSettings := Theme.Add(this.MainGui, "Checkbox", "xs y+10 h24 vAutoOpenSettings", I18n.T(" 启动时打开设置窗口"))
        checkboxAutoOpenSettings.OnEvent("Click", (*) => this.TrackChange("AutoOpenSettings"))
        StatusBarHints.Register(checkboxAutoOpenSettings, "切换启动AFA后是否打开设置窗口")
        this.MainGui["AutoOpenSettings"].Value := Config.GetImportant("AutoOpenSettings")
        this.LaunchControls.Push(checkboxAutoOpenSettings)

        ; 关闭窗口时退出
        checkboxExitOnWindowClose := Theme.Add(this.MainGui, "Checkbox", "xs y+10 h24 vExitOnWindowClose", I18n.T(" 点击关闭窗口按钮时退出AFA"))
        checkboxExitOnWindowClose.OnEvent("Click", (*) => this.TrackChange("ExitOnWindowClose"))
        StatusBarHints.Register(checkboxExitOnWindowClose, "切换点击右上角 ✗ 是否直接退出AFA")
        this.MainGui["ExitOnWindowClose"].Value := Config.GetImportant("ExitOnWindowClose")
        this.LaunchControls.Push(checkboxExitOnWindowClose)

        ; 默认启动卫戍协议方案
        checkboxDefaultStrongHoldProtocol := Theme.Add(this.MainGui, "Checkbox", "xs y+10 h24 vDefaultStrongHoldProtocol",
            I18n.T(" 默认启动卫戍协议方案"))
        checkboxDefaultStrongHoldProtocol.OnEvent("Click", (*) => this.TrackChange("DefaultStrongHoldProtocol"))
        StatusBarHints.Register(checkboxDefaultStrongHoldProtocol, "切换启动AFA后是否直接切换到「卫戍协议」方案")
        this.MainGui["DefaultStrongHoldProtocol"].Value := Config.GetImportant("DefaultStrongHoldProtocol")
        this.LaunchControls.Push(checkboxDefaultStrongHoldProtocol)

        ; 启动AFA时自动启动下方路径游戏
        checkboxAutoRunGame := Theme.Add(this.MainGui, "Checkbox", "xs y+10 h24 vAutoRunGame", I18n.T(" 启动AFA时同时启动明日方舟"))
        checkboxAutoRunGame.OnEvent("Click", (*) => this.TrackChange("AutoRunGame"))
        StatusBarHints.Register(checkboxAutoRunGame, "启动AFA时自动启动下方路径的明日方舟")
        this.MainGui["AutoRunGame"].Value := Config.GetImportant("AutoRunGame")
        this.LaunchControls.Push(checkboxAutoRunGame)

        ; 识别游戏路径
        btnCheckGamePathW := Max(this.BtnW, Metrics.TextWidth(I18n.T("识别游戏路径")) + 14)
        this.BtnCheckGamePath := Theme.Add(this.MainGui, "Button", "xs y+12 w" btnCheckGamePathW " h24", I18n.T("识别游戏路径"))
        ; 提示文本右缘固定在内容区右缘 x690（超宽裁剪，不同语言需要分别确认）
        hintGamePath := Theme.Add(this.MainGui, "Text", "x+15 yp+4 w" (530 - btnCheckGamePathW - 15) " h20 cHint", I18n.T("可同时识别所有区服的路径，若识别不到可以先启动游戏再识别"))
        this.BtnCheckGamePath.OnEvent("Click", (*) => EventBus.Publish("CheckGamePathClick"))
        StatusBarHints.Register(this.BtnCheckGamePath, "自动识别本机的游戏安装路径")
        this.LaunchControls.Push(this.BtnCheckGamePath)
        this.LaunchControls.Push(hintGamePath)

        ; 游戏路径：标签宽出向左延伸，各语言列位置一致
        probeZhGui := Gui()
        Theme.SetFont(probeZhGui, "s9", Metrics.FontFor("zh-Hans"))
        probeZh := Theme.Add(probeZhGui, "Text", , " 随AFA启动游戏路径: ")
        probeZh.GetPos(, , &gamePathLabelZhW)
        Theme.Destroy(probeZhGui)
        probeGui := Gui()
        Theme.SetFont(probeGui, "s9", Metrics.FontFor(I18n.GetCurrent()))
        probe := Theme.Add(probeGui, "Text", , I18n.T(" 随AFA启动游戏路径: "))
        probe.GetPos(, , &gamePathLabelW)
        Theme.Destroy(probeGui)
        gamePathLabelW := Min(Max(gamePathLabelW, gamePathLabelZhW), gamePathLabelZhW + 29)
        txtGamePath := Theme.Add(this.MainGui, "Text", "x" (160 + gamePathLabelZhW - gamePathLabelW) " y+10 w" gamePathLabelW " Right h24", I18n.T(" 随AFA启动游戏路径: "))
        editGamePath := Theme.Add(this.MainGui, "Edit", "x" (170 + gamePathLabelZhW) " yp-2 w403 h20 vGamePath -Multi +0x1", Config.GetImportant(
            "GamePath"))
        editGamePath.OnEvent("Change", (*) => this.TrackChange("GamePath"))
        StatusBarHints.Register(editGamePath, "随AFA启动的游戏路径，可手动输入，或点击「识别游戏路径」自动填入")
        this.LaunchControls.Push(txtGamePath)
        this.LaunchControls.Push(editGamePath)

        ; 启动游戏时自动启动AFA
        checkboxAutoStartWithGame := Theme.Add(this.MainGui, "Checkbox", "xs y+10 h24 vAutoStartWithGame", I18n.T(" 启动明日方舟时自动启动AFA（以下路径均可触发）"))
        checkboxAutoStartWithGame.OnEvent("Click", (*) => this.TrackChange("AutoStartWithGame"))
        StatusBarHints.Register(checkboxAutoStartWithGame, "启动任意区服明日方舟时自动启动AFA（需要管理员权限的计划任务）")
        this.MainGui["AutoStartWithGame"].Value := Config.GetImportant("AutoStartWithGame")
        this.LaunchControls.Push(checkboxAutoStartWithGame)

        ; 已识别区服路径总览（只读 Edit，便于用户选择复制到上方 GamePath 输入框）
        this.ServerPathsText := Theme.Add(this.MainGui, "Edit", "xs y+6 w530 r4 ReadOnly vServerPathsText", this._BuildServerPathsText())
        StatusBarHints.Register(this.ServerPathsText, "已识别的各区服安装路径（只读，可选中复制到上方输入框）")
        this.LaunchControls.Push(this.ServerPathsText)

        ; 当前运行客户端总览（只读 Edit）
        this.RunningClientsText := Theme.Add(this.MainGui, "Edit", "xs y+6 w530 r3 ReadOnly vRunningClientsText", this._BuildRunningClientsText())
        StatusBarHints.Register(this.RunningClientsText, "当前运行的区服客户端与 PID（只读）")
        this.LaunchControls.Push(this.RunningClientsText)

        ; 分类"更新"
        sepUpdate := Theme.Add(this.MainGui, "Text", "x160 y48 w530 h1 BackgroundBorder Center Section")
        sepUpdateTxt := Theme.Add(this.MainGui, "Text", "xs+40 y+-9 Center cMuted", I18n.T("  更新设置  "))
        this._SetOverlayZ(sepUpdateTxt, 0)
        this.UpdateControls.Push(sepUpdate)
        this.UpdateControls.Push(sepUpdateTxt)

        ; 更新渠道
        txtUpdateChannel := Theme.Add(this.MainGui, "Text", "xs y+10", I18n.T("更新渠道"))
        dropdownUpdateChannel := Theme.Add(this.MainGui, "DropDownList", "x+10 yp-2 w120 vUpdateChannel AltSubmit", [I18n.T("正式版"), I18n.T("测试版")])
        dropdownUpdateChannel.OnEvent("Change", (*) => this.TrackChange("UpdateChannel"))
        StatusBarHints.Register(dropdownUpdateChannel, "正式版较稳定，可能有少量BUG；测试版新功能更多，BUG可能也更多")
        dropdownUpdateChannel.Value := Config.GetImportant("UpdateChannel")
        this.UpdateControls.Push(txtUpdateChannel)
        this.UpdateControls.Push(dropdownUpdateChannel)

        ; 更新源
        txtUpdateSource := Theme.Add(this.MainGui, "Text", "xs y+10", I18n.T("更新源"))
        dropdownUpdateSource := Theme.Add(this.MainGui, "DropDownList", "x+10 yp-2 w120 vUpdateSource AltSubmit", [I18n.T("国内源"), I18n.T("GitHub")])
        dropdownUpdateSource.OnEvent("Change", (*) => this.TrackChange("UpdateSource"))
        StatusBarHints.Register(dropdownUpdateSource, "国内建议选择国内源；海外建议使用GitHub")
        ; 选择国内源时自动灰掉 GitHub Token 行
        dropdownUpdateSource.OnEvent("Change", (*) => this._OnUpdateSourceChange())
        dropdownUpdateSource.Value := Config.GetImportant("UpdateSource")
        this.UpdateControls.Push(txtUpdateSource)
        this.UpdateControls.Push(dropdownUpdateSource)

        ; 自动检查更新
        checkboxAutoUpdate := Theme.Add(this.MainGui, "Checkbox", "xs y+10 h24 vAutoUpdate", I18n.T(" 自动检查更新"))
        checkboxAutoUpdate.OnEvent("Click", (*) => this.TrackChange("AutoUpdate"))
        StatusBarHints.Register(checkboxAutoUpdate, "AFA启动后自动检查更新")
        this.MainGui["AutoUpdate"].Value := Config.GetImportant("AutoUpdate")
        this.UpdateControls.Push(checkboxAutoUpdate)

        ; 手动检查更新
        this.BtnCheckUpdate := Theme.Add(this.MainGui, "Button", "xs y+10 w" Max(this.BtnW, Metrics.TextWidth(I18n.T("手动检查更新")) + 14) " h24", I18n.T("手动检查更新"))
        this.BtnCheckUpdate.OnEvent("Click", (*) => this.OnManualCheckClick())
        StatusBarHints.Register(this.BtnCheckUpdate, "立即检查一次更新")
        this.BtnManualDownload := Theme.Add(this.MainGui, "Button", "x+10 yp w" Max(this.BtnW, Metrics.TextWidth(I18n.T("手动下载更新")) + 14) " h24", I18n.T("手动下载更新"))
        this.BtnManualDownload.OnEvent("Click", (*) => UpdateUI.RequestManualDownload())
        StatusBarHints.Register(this.BtnManualDownload, "打开下载链接页面")
        this.UpdateControls.Push(this.BtnCheckUpdate)
        this.UpdateControls.Push(this.BtnManualDownload)

        ; github token
        checkboxUseGitHubToken := Theme.Add(this.MainGui, "Checkbox", "xs y+10 h24 vUseGitHubToken", I18n.T(" 使用GitHub Token: "))
        checkboxUseGitHubToken.OnEvent("Click", (*) => this.TrackChange("UseGitHubToken"))
        StatusBarHints.Register(checkboxUseGitHubToken, "使用 GitHub Token，仅在使用 GitHub 源且 API 配额超限时填入并开启")
        this.MainGui["UseGitHubToken"].Value := Config.GetImportant("UseGitHubToken")
        checkboxUseGitHubToken.OnEvent("Click", (*) => this.SetEditDisabled(editGithubToken, checkboxUseGitHubToken.Value
        ))
        editGithubToken := Theme.Add(this.MainGui, "Edit", "x+10 yp+2 w382 h20 vGitHubToken Password -Multi +0x1", Config.GetImportant(
            "GitHubToken"))
        editGithubToken.OnEvent("Change", (*) => this.TrackChange("GitHubToken"))
        StatusBarHints.Register(editGithubToken, "使用 GitHub Token，仅在使用 GitHub 源且 API 配额超限时填入并开启")
        this.SetEditDisabled(editGithubToken, checkboxUseGitHubToken.Value)
        this.HintGithubToken := Theme.Add(this.MainGui, "Text", "xs y+6 cHint", I18n.T("只要没有提示API配额超限，就不需要使用GitHub Token"))
        this.UpdateControls.Push(checkboxUseGitHubToken)
        this.UpdateControls.Push(editGithubToken)
        this.UpdateControls.Push(this.HintGithubToken)

        ; 标签页设置（Hidden 表单变量，须置于布局链之外，否则破坏"自定义"左列 y 定位）
        Theme.Add(this.MainGui, "Edit", "Hidden vTabOrder", Config.GetImportant("TabOrder"))
        Theme.Add(this.MainGui, "Edit", "Hidden vHiddenTabs", Config.GetImportant("HiddenTabs"))

        ; 分类"自定义"
        sepCustom := Theme.Add(this.MainGui, "Text", "x160 y48 w530 h1 BackgroundBorder Center Section")
        sepCustomTxt := Theme.Add(this.MainGui, "Text", "xs+40 y+-9 Center cMuted", I18n.T("  自定义设置  "))
        this._SetOverlayZ(sepCustomTxt, 0)
        this.CustomControls.Push(sepCustom)
        this.CustomControls.Push(sepCustomTxt)

        ; 点击延迟设置
        txtClickDelay := Theme.Add(this.MainGui, "Text", "xs y+10 Section", I18n.T("点击延迟"))
        this.ClickDelay := Theme.Add(this.MainGui, "Edit", "x+15 y+-18 w120 h21 vClickDelay Number", Config.GetCustom(
            "ClickDelay"))
        this.ClickDelay.OnEvent("Change", (*) => this.TrackChange("ClickDelay"))
        StatusBarHints.Register(this.ClickDelay, "从选中到按下【技能】【撤退】，卫戍协议【出售/销毁】的间隔（毫秒），太短会点击失灵")
        updownClickDelay := Theme.Add(this.MainGui, "UpDown", , Config.GetCustom("ClickDelay"))
        this.CustomControls.Push(txtClickDelay)
        this.CustomControls.Push(this.ClickDelay)
        this.CustomControls.Push(updownClickDelay)

        ; 启用/禁用热键快捷键
        txtSwitchHotkey := Theme.Add(this.MainGui, "Text", "xs y+16 Right +0x200", I18n.T("「启用/禁用热键」快捷键"))
        this.SwitchHotkey := Theme.Add(this.MainGui, "Edit", "x+10 yp-4 w140 Center -TabStop Uppercase vSwitchHotkey", Config.GetCustom(
            "SwitchHotkey"))
        StatusBarHints.Register(this.SwitchHotkey, "「启用/禁用热键」的快捷键：点击输入框修改，BACKSPACE/DELETE 清除")
        this.CustomControls.Push(txtSwitchHotkey)
        this.CustomControls.Push(this.SwitchHotkey)

        planItem := HotkeySchema.GetItem("TogglePlan")
        txtTogglePlan := Theme.Add(this.MainGui, "Text", "xs y+16 Right +0x200", I18n.T(planItem.nameKey))
        editTogglePlan := Theme.Add(this.MainGui, "Edit", "x+10 yp-4 w140 Center -TabStop Uppercase vTogglePlan",
            KeyFormat.VirtualNewkeyFormat(Config.GetHotkey("TogglePlan")))
        StatusBarHints.Register(editTogglePlan, planItem.descKey)
        this.CustomControls.Push(txtTogglePlan)
        this.CustomControls.Push(editTogglePlan)

        ; 过帧档位1延迟
        txtFrameSkip1 := Theme.Add(this.MainGui, "Text", "xs y+16 Section", I18n.T("过帧档位1"))
        editFrameSkip1 := Theme.Add(this.MainGui, "Edit", "x+15 yp-2 w120 h21 vFrameSkip16msDelay Number", Config.GetCustom(
            "FrameSkip16msDelay"))
        editFrameSkip1.OnEvent("Change", (*) => this.TrackChange("FrameSkip16msDelay"))
        StatusBarHints.Register(editFrameSkip1, "前进设定的等待时长（毫秒）")
        this.CustomControls.Push(txtFrameSkip1)
        this.CustomControls.Push(editFrameSkip1)

        ; 过帧档位2延迟
        txtFrameSkip2 := Theme.Add(this.MainGui, "Text", "xs y+10", I18n.T("过帧档位2"))
        editFrameSkip2 := Theme.Add(this.MainGui, "Edit", "x+15 yp-2 w120 h21 vFrameSkip33msDelay Number", Config.GetCustom(
            "FrameSkip33msDelay"))
        editFrameSkip2.OnEvent("Change", (*) => this.TrackChange("FrameSkip33msDelay"))
        StatusBarHints.Register(editFrameSkip2, "前进设定的等待时长（毫秒）")
        this.CustomControls.Push(txtFrameSkip2)
        this.CustomControls.Push(editFrameSkip2)

        ; 过帧档位3延迟
        txtFrameSkip3 := Theme.Add(this.MainGui, "Text", "xs y+10", I18n.T("过帧档位3"))
        editFrameSkip3 := Theme.Add(this.MainGui, "Edit", "x+15 yp-2 w120 h21 vFrameSkip166msDelay Number", Config.GetCustom(
            "FrameSkip166msDelay"))
        editFrameSkip3.OnEvent("Change", (*) => this.TrackChange("FrameSkip166msDelay"))
        StatusBarHints.Register(editFrameSkip3, "前进设定的等待时长（毫秒）")
        this.CustomControls.Push(txtFrameSkip3)
        this.CustomControls.Push(editFrameSkip3)

        ; 失焦悬停操作热键开关
        checkboxHoverOperate := Theme.Add(this.MainGui, "Checkbox", "xs y+14 w" Max(290, Metrics.TextWidth(I18n.T("游戏窗口未激活时允许鼠标悬停在窗口上触发热键")) + 24) " h24 vHoverOperate", I18n.T("游戏窗口未激活时允许鼠标悬停在窗口上触发热键"))
        checkboxHoverOperate.OnEvent("Click", (*) => this._OnHoverOperateClick(checkboxHoverOperate))
        StatusBarHints.Register(checkboxHoverOperate, "游戏窗口未激活时，鼠标悬停在窗口上也能触发键盘热键（可能导致切出游戏窗口后仍然误触发热键）")
        this.MainGui["HoverOperate"].Value := Config.GetCustom("HoverOperate")
        this.CustomControls.Push(checkboxHoverOperate)

        ; 标签页可见性与顺序
        tabManagerTitle := Theme.Add(this.MainGui, "Text", "x" this.TabManagerX " y" this.TabManagerTitleY " w" this.TabManagerRowWidth
            " h20 cHeading", I18n.T("顶部标签页"))
        Theme.SetFont(tabManagerTitle, "bold")
        tabManagerHint := Theme.Add(this.MainGui, "Text", "xp y" (this.TabManagerTitleY + 20) " w258 cCaption", I18n.T("拖拽调整顺序，点击眼睛切换显示/隐藏"))
        tabManagerHint.GetPos(, , , &tabHintH)
        this.TabManagerRowStartY := this.TabManagerTitleY + 20 + tabHintH + 7
        this.DisplayControls.Push(tabManagerTitle)
        this.DisplayControls.Push(tabManagerHint)
        for index, tabItem in this.TabItems {
            rowY := this.TabManagerRowStartY + (index - 1) * this.TabManagerRowHeight
            tabItem.RowBackground := Theme.Add(this.MainGui, "Text", "x" this.TabManagerX " y" rowY
                " w" this.TabManagerRowWidth " h26 BackgroundRow +0x100")
            ; 高亮层与背景层叠放，用 Visible 切换
            tabItem.RowHighlight := Theme.Add(this.MainGui, "Text", "x" this.TabManagerX " y" rowY
                " w" this.TabManagerRowWidth " h26 BackgroundSelected +0x100")
            tabItem.RowHighlight.Visible := false
            tabItem.DragControl := Theme.Add(this.MainGui, "Text", "x" (this.TabManagerX + 9) " y" (rowY + 4)
                " w24 h18 Center cGrip BackgroundTrans +0x100", "⋮⋮")
            tabItem.ManagerLabel := Theme.Add(this.MainGui, "Text", "x" (this.TabManagerX + 40) " y" (rowY + 4)
                " w150 h18 BackgroundTrans +0x100", tabItem.Label)
            tabItem.EyeControl := Theme.Add(this.MainGui, "Text", "x" (this.TabManagerX + 201) " y" (rowY + 4)
                " w24 h18 Center BackgroundTrans +0x100", Chr(0xE890))
            Theme.SetFont(tabItem.EyeControl, "s11 cAccent", "Segoe MDL2 Assets")
            StatusBarHints.Register(tabItem.RowBackground, "拖拽调整顶部标签页的显示顺序")
            StatusBarHints.Register(tabItem.RowHighlight, "拖拽调整顶部标签页的显示顺序")
            StatusBarHints.Register(tabItem.DragControl, "拖拽调整顶部标签页的显示顺序")
            StatusBarHints.Register(tabItem.ManagerLabel, "拖拽调整顶部标签页的显示顺序")
            StatusBarHints.Register(tabItem.EyeControl, "点击切换该标签页的显示/隐藏（至少保留一个功能标签）")
            this.DisplayControls.Push(tabItem.RowBackground)
            this.DisplayControls.Push(tabItem.RowHighlight)
            this.DisplayControls.Push(tabItem.DragControl)
            this.DisplayControls.Push(tabItem.ManagerLabel)
            this.DisplayControls.Push(tabItem.EyeControl)
        }

        ; 分类"日志"
        sepLog := Theme.Add(this.MainGui, "Text", "x160 y48 w530 h1 BackgroundBorder Center Section")
        sepLogTxt := Theme.Add(this.MainGui, "Text", "xs+40 y+-9 Center cMuted", I18n.T("  日志设置  "))
        this._SetOverlayZ(sepLogTxt, 0)
        this.LogControls.Push(sepLog)
        this.LogControls.Push(sepLogTxt)

        logButtonX := 160 + (530 - 160) // 2
        logButtonW := Max(160, Metrics.TextWidth(I18n.T("生成日志压缩包")) + 14, Metrics.TextWidth(I18n.T("打开日志文件夹")) + 14)
        btnCreateLogArchive := Theme.Add(this.MainGui, "Button", "x" logButtonX " y+16 w" logButtonW " h28", I18n.T("生成日志压缩包"))
        btnCreateLogArchive.OnEvent("Click", (*) => LogExporter.CreateArchiveInteractive())
        StatusBarHints.Register(btnCreateLogArchive, "将日志、脱敏后的设置与诊断信息打包为 ZIP 供反馈使用")
        this.LogControls.Push(btnCreateLogArchive)

        btnOpenLogDirectory := Theme.Add(this.MainGui, "Button", "x" logButtonX " y+8 w" logButtonW " h28", I18n.T("打开日志文件夹"))
        btnOpenLogDirectory.OnEvent("Click", (*) => LogExporter.OpenLogDirectory())
        StatusBarHints.Register(btnOpenLogDirectory, "在资源管理器中打开日志所在目录")
        this.LogControls.Push(btnOpenLogDirectory)

        chkDebug := Theme.Add(this.MainGui, "Checkbox", "xs y+16 h24 vDebugEnabled", I18n.T(" 显示调试日志控制台"))
        chkDebug.OnEvent("Click", (*) => this.TrackChange("DebugEnabled"))
        StatusBarHints.Register(chkDebug, "打开「AFA 调试日志」窗口，实时查看运行日志")
        this.MainGui["DebugEnabled"].Value := Config.GetImportant("DebugEnabled")
        this.LogControls.Push(chkDebug)

        ; 分类"关于"
        logoPath := FileExtractor.LogoPath

        Theme.Add(this.MainGui, "Text", "x160 y48 w0 h0 Section")
        logoSize := 192
        logoX := 160 + (530 - logoSize) / 2
        aboutLogo := Theme.Add(this.MainGui, "Picture", "x" logoX " y48 w" logoSize " h" logoSize, logoPath)
        this.AboutControls.Push(aboutLogo)

        Theme.SetFont(this.MainGui, "s12 bold", Metrics.FontFor(I18n.GetCurrent()))
        aboutVersion := Theme.Add(this.MainGui, "Text", "xs y+10 w530 Center", Version.Get())
        Theme.SetFont(this.MainGui, "s9 cLink underline", Metrics.FontFor(I18n.GetCurrent()))
        this.AboutControls.Push(aboutVersion)

        aboutChangelog := Theme.Add(this.MainGui, "Text", "xs y+15 w530 Center", I18n.T("更新公告"))
        aboutChangelog.OnEvent("Click", (*) => this._ShowChangelog())
        StatusBarHints.Register(aboutChangelog, "查看更新公告（历史版本发布内容）")
        this.AboutControls.Push(aboutChangelog)

        aboutRepo := Theme.Add(this.MainGui, "Text", "xs y+8 w530 Center", I18n.T("GitHub仓库"))
        aboutRepo.OnEvent("Click", (*) => Run("https://github.com/CloudTracey/arknights-frame-assistant"))
        StatusBarHints.Register(aboutRepo, "在浏览器中打开 GitHub 仓库")
        this.AboutControls.Push(aboutRepo)

        aboutFeedback := Theme.Add(this.MainGui, "Text", "xs y+8 w530 Center", I18n.T("反馈与建议"))
        aboutFeedback.OnEvent("Click", (*) => Run("https://github.com/CloudTracey/arknights-frame-assistant/issues"))
        StatusBarHints.Register(aboutFeedback, "在 GitHub 提交问题与建议（建议附带日志压缩包）")
        this.AboutControls.Push(aboutFeedback)

        aboutQQGroup := Theme.Add(this.MainGui, "Text", "xs y+8 w530 Center", I18n.T("加入交流QQ群"))
        aboutQQGroup.OnEvent("Click", (*) => Run("https://qm.qq.com/q/4jHEExKym4"))
        StatusBarHints.Register(aboutQQGroup, "加入官方交流 QQ 群")
        this.AboutControls.Push(aboutQQGroup)

        aboutBilibili := Theme.Add(this.MainGui, "Text", "xs y+8 w530 Center", I18n.T("我的B站主页"))
        aboutBilibili.OnEvent("Click", (*) => Run("https://space.bilibili.com/34961731"))
        StatusBarHints.Register(aboutBilibili, "打开我的 B 站主页")
        this.AboutControls.Push(aboutBilibili)

        aboutArtist := Theme.Add(this.MainGui, "Text", "xs y+8 w530 Center", I18n.T("图标画师"))
        aboutArtist.OnEvent("Click", (*) => Run("https://www.mihuashi.com/profiles/8282001?role=painter"))
        StatusBarHints.Register(aboutArtist, "打开图标画师的主页")
        this.AboutControls.Push(aboutArtist)

        Theme.SetFont(this.MainGui, "s9 cText norm", Metrics.FontFor(I18n.GetCurrent()))

        ; 隐藏非默认分类的控件
        this._HideOtherCategories()
        this._ShowControls(this.LaunchControls)  ; 默认显示"启动与退出"

        ; 底部按钮区域锚点，"常规作战"帧率提示底部 + 20px 间距
        Theme.Add(this.MainGui, "Text", "xm y" this._BottomBaseY + 20 " w0 h0 Section")

        ; -- 底部按钮 --
        BtnMargin := 15
        BtnX_DefaultHotkeys := 30
        BtnX_Save := this.GuiWidth - (this.BtnW * 3) - BtnMargin * 2 - BtnX_DefaultHotkeys
        BtnX_Apply := this.GuiWidth - (this.BtnW * 2) - BtnMargin * 1 - BtnX_DefaultHotkeys
        BtnX_Cancel := this.GuiWidth - this.BtnW - BtnX_DefaultHotkeys

        this.BtnDefaultHotkeys := Theme.Add(this.MainGui, "Button", "x" BtnX_DefaultHotkeys " ys+15 w" this.BtnW " h32",
            I18n.T("重置按键")) ; 仅在按键相关标签下显示
        this.BtnDefaultHotkeys.OnEvent("Click", (*) => EventBus.Publish("SettingsResetRequested"))
        StatusBarHints.Register(this.BtnDefaultHotkeys, "恢复除自定义按键外的全部按键设置为默认值")
        this.NotOtherControls.Push(this.BtnDefaultHotkeys)

        this.BtnSave := Theme.Add(this.MainGui, "Button", "x" BtnX_Save " yp w" this.BtnW " h32 Default Disabled", I18n.T("保存并关闭"))
        this.BtnSave.OnEvent("Click", (*) => EventBus.Publish("SettingsSaveRequested"))
        StatusBarHints.Register(this.BtnSave, "保存全部修改并关闭设置窗口")
        this.BtnApply := Theme.Add(this.MainGui, "Button", "x" BtnX_Apply " yp w" this.BtnW " h32 Default Disabled", I18n.T("应用设置"))
        this.BtnApply.OnEvent("Click", (*) => EventBus.Publish("SettingsApplyRequested"))
        StatusBarHints.Register(this.BtnApply, "保存全部修改并立即生效（窗口不关闭）")
        this.BtnCancel := Theme.Add(this.MainGui, "Button", "x" BtnX_Cancel " yp w" this.BtnW " h32", I18n.T("取消"))
        this.BtnCancel.OnEvent("Click", (*) => EventBus.Publish("SettingsCancelRequested"))
        StatusBarHints.Register(this.BtnCancel, "放弃本次未保存的修改并关闭窗口")
        ; 底部提示宽度按当前语言最长文案动态计算，且避免与左侧"重置按键"按钮重叠
        hintUnsavedW := Max(Metrics.TextWidth(I18n.T("存在按键冲突")), Metrics.TextWidth(I18n.T("修改尚未保存或应用")), Metrics.TextWidth(I18n.T("修改尚未保存或应用！"))) + 10
        this.HintUnsaved := Theme.Add(this.MainGui, "Text", "x" (BtnX_Save - hintUnsavedW - 10) " yp+8 w" hintUnsavedW " h24 Right cUnsaved Hidden",
        I18n.T("修改尚未保存或应用！"))

        ; 空白占位
        Theme.Add(this.MainGui, "Text", "xm y+15 w1 h1")

        ; 底部状态栏
        StatusBarHints.Init(this.MainGui)
    }

    static _CreateWindowModeControls(y) {
        g := this.MainGui
        sep := Theme.Add(g, "Text", "x" this.GuiXMargin " y" y " w306 h1 BackgroundBorder Section")
        title := Theme.Add(g, "Text", "xs+40 y" (y-9) " Center cMuted", I18n.T("  游戏窗口  "))
        this._SetOverlayZ(title, 0)
        label := Theme.Add(g, "Text", "x30 y" (y+13) " w143", I18n.T("切换全屏与窗口"))
        key := Theme.Add(g, "Edit", "x177 y" (y+9) " w142 h21 Center -TabStop Uppercase vToggleWindowMode",
            KeyFormat.VirtualNewkeyFormat(Config.GetHotkey("ToggleWindowMode")))
        StatusBarHints.Register(key, "切换全屏与窗口，下次以最近的小窗尺寸启动")
        recent := Theme.Add(g, "Text", "x30 y" (y+38) " w201 vWindowRecentSize")
        pin := Theme.Add(g, "Button", "x237 y" (y+34) " w82 h21 vWindowPinButton", I18n.T("固定"))
        pin.OnEvent("Click", (*) => this._ToggleWindowPin())
        choices := [I18n.T("跟随最近窗口")]
        for size in GameWindowMode.Presets
            choices.Push(size[1] " × " size[2])
        choices.Push(I18n.T("自定义尺寸"))
        select := Theme.Add(g, "DropDownList", "x30 y" (y+60) " w147 vWindowSizeMode", choices)
        StatusBarHints.Register(select, "还原窗口大小")
        select.Value := Config.GetImportant("WindowSizeMode")
        select.OnEvent("Change", (*) => this._OnWindowSizeMode())
        width := Theme.Add(g, "Edit", "x183 y" (y+60) " w59 h21 Number Limit5 Center vWindowCustomWidth", Config.GetImportant("WindowCustomWidth"))
        cross := Theme.Add(g, "Text", "x243 y" (y+63) " w16 Center vWindowSizeCross", "×")
        height := Theme.Add(g, "Edit", "x260 y" (y+60) " w59 h21 Number Limit5 Center vWindowCustomHeight", Config.GetImportant("WindowCustomHeight"))
        for ctrl in [width, height]
            StatusBarHints.Register(ctrl, "宽 {1}–{2}，高 {3}–{4} 像素，宽高比 {5}–{6}", (*) => GameWindowMode.LimitHintArgs())
        width.OnEvent("Change", (*) => this.TrackChange("WindowCustomWidth"))
        height.OnEvent("Change", (*) => this.TrackChange("WindowCustomHeight"))
        this.SpecialOpsControls.Push(sep, title, label, key, recent, pin, select, width, cross, height)
        this._WindowSizeChoice := select.Value
        WindowShortcutEditor.Create(g, this.SpecialOpsControls, y)
    }

    static SetWindowDraft(name, value) {
        Config.SetImportant(name, value)
        if this._AllControlsMatchSnapshot()
            this.SetIsModifiedFalse()
        else
            this.SetIsModifiedTrue()
    }

    static _ToggleWindowPin() {
        pinned := Config.GetImportant("WindowPinnedSize")
        value := StrLen(pinned) ? "" : this._DisplayedRecentSize
        if !StrLen(pinned) && !IsObject(WindowSizeBindings.Dimensions(value))
            return
        if !StrLen(pinned) {
            this.MainGui["WindowSizeMode"].Value := 1
            this.TrackChange("WindowSizeMode")
        }
        this.SetWindowDraft("WindowPinnedSize", value)
        snapshot := GameWindowMode.EditorSnapshot()
        this._RenderWindowSize(snapshot)
        WindowShortcutEditor.Render(snapshot.limits)
    }

    static _OnWindowSizeMode() {
        mode := this.MainGui["WindowSizeMode"].Value, previous := this._WindowSizeChoice
        snapshot := GameWindowMode.EditorSnapshot()
        if mode = 5 && previous != 5 {
            size := WindowSizeBindings.Dimensions(snapshot.recent)
            this.MainGui["WindowCustomWidth"].Value := IsObject(size) ? size[1] : ""
            this.MainGui["WindowCustomHeight"].Value := IsObject(size) ? size[2] : ""
            this.TrackChange("WindowCustomWidth")
            this.TrackChange("WindowCustomHeight")
        }
        this.TrackChange("WindowSizeMode")
        this._RenderWindowSize(snapshot)
    }

    static _RenderWindowSize(snapshot := unset) {
        if !IsSet(snapshot)
            snapshot := GameWindowMode.EditorSnapshot()
        mode := this.MainGui["WindowSizeMode"].Value
        this._WindowSizeChoice := mode
        showCustom := this.CurrentTab = "specialOps" && mode = 5
        for name in ["WindowCustomWidth", "WindowSizeCross", "WindowCustomHeight"] {
            ctrl := this.MainGui[name]
            if ctrl.Visible != showCustom
                ctrl.Visible := showCustom
        }
        size := snapshot.recent
        this._DisplayedRecentSize := size
        pinned := Config.GetImportant("WindowPinnedSize")
        label := StrLen(pinned) ? I18n.T("已固定：{1}", StrReplace(pinned, "x", " × "))
            : I18n.T("最近窗口：{1}", StrLen(size) ? StrReplace(size, "x", " × ") : I18n.T("尚未读取"))
        button := this.MainGui["WindowPinButton"], caption := StrLen(pinned) ? I18n.T("取消固定") : I18n.T("固定")
        if button.Text != caption
            button.Text := caption
        canPin := StrLen(size) || StrLen(pinned)
        if button.Enabled != canPin
            button.Enabled := canPin
        if this.MainGui["WindowRecentSize"].Text != label
            this.MainGui["WindowRecentSize"].Text := label
    }

    static _WatchWindowSize(redrawShortcuts := false) {
        if !IsObject(this._WindowSizeTimer)
            this._WindowSizeTimer := ObjBindMethod(GuiManager, "_WatchWindowSize")
        if this.CurrentTab != "specialOps" || !IsObject(this.MainGui) || !DllCall("IsWindowVisible", "Ptr", this.MainGui.Hwnd) {
            SetTimer(this._WindowSizeTimer, 0)
            return
        }
        snapshot := GameWindowMode.EditorSnapshot()
        this._RenderWindowSize(snapshot)
        l := snapshot.limits
        if redrawShortcuts
            WindowShortcutEditor.Render(l)
        signature := IsObject(l) ? l.minW "|" l.maxW "|" l.minH "|" l.maxH "|" l.minRatio "|" l.maxRatio : ""
        if signature != this._WindowLimitSignature {
            this._WindowLimitSignature := signature
            this.UpdateSaveButtonState(l)
        }
        SetTimer(this._WindowSizeTimer, 500)
    }

    ; 内部：更新热键控件值（从配置）
    static _UpdateHotkeyControlsFromConfig() {
        for key, value in Config.AllHotkeys {
            try {
                value := KeyFormat.VirtualNewkeyFormat(value)
                this.MainGui[key].Value := value
            }
        }
        this._UpdateFrameSkipLabels()
    }

    static _UpdateFrameSkipLabels() {
        try this.FrameSkipLabels["16ms"].Text := I18n.T("前进 {1}ms", this.MainGui["FrameSkip16msDelay"].Value)
        try this.FrameSkipLabels["33ms"].Text := I18n.T("前进 {1}ms", this.MainGui["FrameSkip33msDelay"].Value)
        try this.FrameSkipLabels["166ms"].Text := I18n.T("前进 {1}ms", this.MainGui["FrameSkip166msDelay"].Value)
    }

    ; 预建一行自定义按键控件（栅格对齐 AddBindRow；事件用 ObjBindMethod 绑定行号）
    static _CreateCustomHotkeyRow(i) {
        half := Constants.CustomHotkeyMax / 2
        colX := (i <= half) ? 0 : this.ColWidth
        rowY := this.CustomHotkeyRowStartY + Mod(i - 1, half) * this.CustomHotkeyRowHeight
        label := Theme.Add(this.MainGui, "Text", "x" colX " y" rowY " w135 Right +0x200 Hidden", "")
        edit := Theme.Add(this.MainGui, "Edit", "x" (colX + 155) " y" (rowY - 4) " w140 Center -TabStop Uppercase vCustomHotkey" i "Key Hidden", "")
        gear := Theme.Add(this.MainGui, "Button", "x" (colX + 301) " y" (rowY - 2) " w20 h20 vCustomHotkey" i "Gear Hidden", Chr(0xE713))
        Theme.SetFont(gear, "s11 cAccent", "Segoe MDL2 Assets")
        gear.OnEvent("Click", ObjBindMethod(GuiManager, "_OnCustomGearClick", i))
        StatusBarHints.Register(label, "自定义按键名称：点击齿轮可编辑")
        StatusBarHints.Register(edit, "自定义按键的绑定键：点击修改，BACKSPACE/DELETE 清除")
        StatusBarHints.Register(gear, "编辑该自定义按键：名称、类型、功能与坐标")
        ; 行控件不进 _ShowControls 组（行显隐由 _RefreshCustomHotkeyRows 单独控制）
        this.CustomRows.Push({Label: label, Edit: edit, Gear: gear})
    }

    ; 从 Config 工作副本刷新全部自定义行（显隐、名称标签、绑定值、新增按钮可用态）
    ; 行显隐须受当前标签页门控，否则切页时会被 _HideAllControls 之后重新显示（控件串页）
    static _RefreshCustomHotkeyRows() {
        entries := Config.AllCustomHotkeys
        count := entries.Length
        showRows := this.CurrentTab = "customKeys"
        for i, row in this.CustomRows {
            visible := showRows && i <= count
            try row.Label.Visible := visible
            try row.Edit.Visible := visible
            try row.Gear.Visible := visible
            if visible {
                name := Trim(entries[i].Name)
                row.Label.Text := name != "" ? name : I18n.T("自定义按键 {1}", i)
                row.Edit.Value := KeyFormat.VirtualNewkeyFormat(entries[i].Key)
            }
        }
        try this.MainGui["BtnAddCustom"].Enabled := count < Constants.CustomHotkeyMax
    }

    ; 内部：从 Config 刷新全部自定义行（显隐、名称标签、绑定值、新增按钮可用态）
    static RefreshCustomHotkeyRows() {
        this._RefreshCustomHotkeyRows()
    }

    ; 编辑窗口保存后刷新单行标签（供 CustomKeyEditor 回调）
    static RefreshCustomRow(index) {
        if index < 1 || index > this.CustomRows.Length
            return
        entries := Config.AllCustomHotkeys
        if index > entries.Length
            return
        name := Trim(entries[index].Name)
        this.CustomRows[index].Label.Text := name != "" ? name : I18n.T("自定义按键 {1}", index)
    }

    ; 点击"新增按键"
    static _OnAddCustomHotkey() {
        if Config.CustomHotkeyCount() >= Constants.CustomHotkeyMax {
            MessageBox.Info(I18n.T("最多可添加 {1} 个自定义按键", Constants.CustomHotkeyMax), I18n.T("提示"))
            return
        }
        CustomKeyEditor.Close()   ; 行集合变化前先关编辑窗口
        Config.AddCustomHotkey()
        this._RefreshCustomHotkeyRows()
        this.TrackCustomHotkeysChange()
        this.RefreshHotkeyConflicts()
        Logger.Info("Gui", "新增自定义按键，总数=" Config.CustomHotkeyCount())
    }

    ; 点击某行的齿轮（单编辑窗口：未保存修改丢弃，直接切换目标行；删除功能在编辑窗口内）
    static _OnCustomGearClick(index, ctrl, info) {
        CustomKeyEditor.Open(index)
    }

    ; 快照深拷贝（自定义按键工作副本 → 字符串对象数组）
    static _CloneCustomHotkeys(entries) {
        result := []
        for entry in entries
            result.Push({Key: entry.Key, Name: entry.Name, Func: entry.Func, Arg: entry.Arg, Type: entry.Type})
        return result
    }

    ; 自定义按键工作副本与快照逐行对比
    static _CustomHotkeysEqual(a, b) {
        if a.Length != b.Length
            return false
        loop a.Length {
            if a[A_Index].Key != b[A_Index].Key
                || a[A_Index].Name != b[A_Index].Name
                || a[A_Index].Func != b[A_Index].Func
                || a[A_Index].Arg != b[A_Index].Arg
                || a[A_Index].Type != b[A_Index].Type
                return false
        }
        return true
    }

    ; 自定义按键变更后的脏值评估（绑定改键/编辑窗口保存/增删行后调用）
    static TrackCustomHotkeysChange() {
        if !this._CustomHotkeysEqual(Config.AllCustomHotkeys, this._InitialCustomHotkeys) {
            this.SetIsModifiedTrue()
            return
        }
        ; 该控件值已恢复初始，再确认是否所有控件都回到快照
        if this._AllControlsMatchSnapshot()
            this.SetIsModifiedFalse()
    }

    ; 冲突检测投影：Array<{Index, Key, Type}>
    static _ProjectCustomHotkeys() {
        result := []
        for i, entry in Config.AllCustomHotkeys
            result.Push({Index: i, Key: entry.Key, Type: entry.Type})
        return result
    }

    ; 内部：更新其他控件值（从配置）
    static _UpdateImportantControlsFromConfig() {
        tabSettingsChanged := false
        try {
            tabSettingsChanged := (
                this.MainGui["TabOrder"].Value != Config.GetImportant("TabOrder")
                || this.MainGui["HiddenTabs"].Value != Config.GetImportant("HiddenTabs")
            )
        }
        for key, value in Config.AllImportant {
            try {
                if (key = "Frame") {
                    this.MainGui[key].Value := this._FrameTextToIndex(Config.GetImportant("Frame"))
                } else if (key = "ThemeMode") {
                    this.MainGui[key].Value := this._ThemeToIndex(Config.GetImportant("ThemeMode"))
                } else if (key = "Language") {
                    this.MainGui[key].Value := this._LanguageToIndex(Config.GetImportant("Language"))
                } else {
                    this.MainGui[key].Value := value
                }
            }
        }
        WindowShortcutEditor.Load()
        if this.CurrentTab = "specialOps"
            this._RenderWindowSize()
        if tabSettingsChanged {
            this.LoadTabSettingsFromConfig()
            this.ApplyTabSettings()
        }
    }

    ; 内部：更新其他控件值（从配置）
    static _UpdateCustomControlsFromConfig() {
        for key, value in Config.AllCustom {
            try {
                value := KeyFormat.VirtualNewkeyFormat(value)
                this.MainGui[key].Value := value
            }
        }
        this.RefreshHotkeyConflicts()
    }

    ; 计算热键绑定行的标签列宽
    static _ComputeBindLabelWidth() {
        maxW := 0
        probeGui := Gui()
        Theme.SetFont(probeGui, "s9", Metrics.FontFor(I18n.GetCurrent()))
        for item in HotkeySchema.Items {
            probe := Theme.Add(probeGui, "Text", , I18n.T(item.nameKey))
            probe.GetPos(, , &pw)
            if (pw > maxW)
                maxW := pw
        }
        Theme.Destroy(probeGui)
        return Min(Max(maxW + 6, 120), 135)
    }

    ; 内部：按分组返回 Schema 热键项
    static _GetSchemaItems(group) {
        result := []
        for item in HotkeySchema.Items {
            if (item.group = group)
                result.Push(item)
        }
        return result
    }

    ; 内部：订阅事件总线（幂等）
    static _SubscribeEvents() {
        if (this._EventsSubscribed)
            return
        this._EventsSubscribed := true
        EventBus.Subscribe("GuiUpdateHotkeyControls", (*) => this._UpdateHotkeyControlsFromConfig())
        EventBus.Subscribe("GuiUpdateImportantControls", (*) => this._UpdateImportantControlsFromConfig())
        EventBus.Subscribe("GuiUpdateCustomControls", (*) => this._UpdateCustomControlsFromConfig())
        EventBus.Subscribe("HotkeyBindingsChanged", (*) => this.RefreshHotkeyConflicts())
        EventBus.Subscribe("KeyBindFocusCancel", (*) => this.FocusCancelButton())
        EventBus.Subscribe("GuiHideStopHook", HandleGuiHideStopHook)
        EventBus.Subscribe("UpdateCheckCompleted", (*) => this.OnCheckUpdateComplete())
        EventBus.Subscribe("UpdateCheckStarted", (*) => this.OnCheckUpdateStart())
        EventBus.Subscribe("SettingsShowRequested", (*) => this.Show())
        EventBus.Subscribe("HotkeyStateChanged", (data) => this._OnHotkeyStateChanged(data))
        EventBus.Subscribe("HotkeyGroupChanged", (data) => this._OnHotkeyGroupChanged(data))
        EventBus.Subscribe("SwitchKeyChanged", (data) => this._OnSwitchKeyChanged(data))
        EventBus.Subscribe("SettingsSaved", (*) => this._OnSettingsSaved())
        EventBus.Subscribe("SettingsApplied", (*) => this._OnSettingsApplied())
        EventBus.Subscribe("SettingsCancelled", (*) => this._OnSettingsCancelled())
        EventBus.Subscribe("SettingsReset", (*) => this._OnSettingsReset())
        EventBus.Subscribe("SettingsChanged", (data) => this._OnSettingsChanged(data))
        EventBus.Subscribe("GamePathDetected", (data) => this._OnGamePathDetected(data))
        EventBus.Subscribe("SettingsViewRefreshRequested", (data) => this._OnSettingsViewRefreshRequested(data))
        EventBus.Subscribe("ConsoleOpened", (*) => this._OnConsoleOpened())
        EventBus.Subscribe("ChangelogAvailable", (*) => this._OnChangelogAvailable())
        EventBus.Subscribe("LocaleChanged", (data) => this._OnLocaleChanged(data))
        EventBus.Subscribe("GameClientsChanged", (data) => this._OnGameClientsChanged(data))
        EventBus.Subscribe("ForegroundClientChanged", (data) => this._OnForegroundClientChanged(data))
    }

    static _OnGameClientsChanged(data) {
        Logger.Info("Gui", "游戏客户端集合变化，数量=" data.clients.Length)
        this._RefreshServerPathsText()
        this._RefreshRunningClientsText()
    }

    static _OnForegroundClientChanged(data) {
        Logger.Info("Gui", "前台客户端变化：serverId=" data.serverId ", pid=" data.pid)
        this._RefreshRunningClientsText()
        this._UpdateTrayServer(data.serverId)
    }

    ; 托盘提示带当前前台区服；切到桌面/非游戏窗口时保留上次游戏区服（否则显示“未知区服”）
    static _UpdateTrayServer(serverId) {
        if (serverId = "")
            return
        serverName := I18n.T("未知区服")
        profile := ServerProfile.Get(serverId)
        if (profile != "")
            serverName := I18n.T(profile.DisplayNameKey)
        state := HotkeyService.HotkeyState ? I18n.T("热键已启用") : I18n.T("热键已禁用")
        A_IconTip := "AFA`n" serverName " - " state
    }

    ; 语言切换：记录变更，保存/应用后统一重建
    static _OnLocaleChanged(data) {
        Logger.Info("Gui", "语言切换：" data.previous " -> " data.locale)
        if (data.locale != data.previous)
            this._LanguageChanged := true
        if (this.MainGui != "")
            this.MainGui.Title := I18n.T("明日方舟帧操小助手 ArknightsFrameAssistant - {1}", Version.Get())
        StatusBarHints.OnLocaleChanged()
    }

    ; 处理热键总开关状态变化
    static _OnHotkeyStateChanged(data) {
        HideTrayTip()
        SetTimer HideTrayTip, 0
        if (data.enabled) {
            A_IconTip := "AFA`n" I18n.T("热键已启用")
            ShowTrayTip(I18n.T("热键已启用"), "AFA", "Mute")
        } else {
            A_IconTip := "AFA`n" I18n.T("热键已禁用")
            ShowTrayTip(I18n.T("热键已禁用"), "AFA", "Mute")
        }
        SetTimer HideTrayTip, -3000
    }

    ; 处理热键组变化（卫戍协议/常规作战切换提示）
    static _OnHotkeyGroupChanged(data) {
        isPlanActive := data.group = "strongHoldProtocol"
        if (this.IsStrongHoldPlanActive != isPlanActive) {
            this.IsStrongHoldPlanActive := isPlanActive
            ; 热键禁用时不弹提示
            if (!HotkeyService.HotkeyState)
                return
            HideTrayTip()
            SetTimer HideTrayTip, 0
            if (isPlanActive)
                ShowTrayTip(I18n.T("已启用卫戍协议方案"), "AFA", "Mute")
            else
                ShowTrayTip(I18n.T("已退出卫戍协议方案"), "AFA", "Mute")
            SetTimer HideTrayTip, -3000
        }
        if (data.HasOwnProp("source") && data.source = "hotkey") {
            targetTab := isPlanActive ? "strongHoldProtocol" : (this.IsTabVisible("keyBind") ? "keyBind" : "quick")
            if this.IsTabVisible(targetTab) {
                this.CurrentTab := targetTab
                this.LastActiveTab := targetTab
                this._UpdateTabUI(targetTab)
            } else {
                this._UpdateTopTabBar(this.CurrentTab)
            }
        }
    }

    ; 处理切换键变化
    static _OnSwitchKeyChanged(data) {
        if (data.key = "")
            A_TrayMenu.Rename("2&", I18n.T("启用/禁用热键"))
        else
            A_TrayMenu.Rename("2&", I18n.T("启用/禁用热键") "(" KeyFormat.VirtualNewkeyFormat(data.key) ")")
    }

    ; 处理设置保存
    static _OnSettingsSaved() {
        if (this._LanguageChanged) {
            this._LanguageChanged := false
            this.Hide()
            this.Rebuild()
            ; 重建窗口后须复位脏状态并重建快照，否则重开窗口误报未保存
            this.SetIsModifiedFalse()
            this.CaptureInitialSnapshot()
            this.Hide()
            return
        }
        this.CommitTabSettings()
        this.SetIsModifiedFalse()
        this.CaptureInitialSnapshot()
        ; 清理无效路径只改内存工作副本，两个游戏路径控件都要回读
        this._RefreshGamePathControls()
        this.Hide()
    }

    ; 处理设置应用
    static _OnSettingsApplied() {
        if (this._LanguageChanged) {
            this._LanguageChanged := false
            this.Rebuild()
            ; 同上
            this.SetIsModifiedFalse()
            this.CaptureInitialSnapshot()
            return
        }
        this.CommitTabSettings()
        this.SetIsModifiedFalse()
        ; 仅把热键与 SwitchHotkey 的初始快照更新为已保存的默认值
        this.CaptureInitialSnapshot()
        ; 同 _OnSettingsSaved：应用后两个游戏路径控件回读
        this._RefreshGamePathControls()
    }

    ; 处理设置取消
    static _OnSettingsCancelled() {
        this._UpdateHotkeyControlsFromConfig()
        this._UpdateImportantControlsFromConfig()
        this._UpdateCustomControlsFromConfig()
        this._RefreshCustomHotkeyRows()
        this.SetIsModifiedFalse()
        this.CaptureInitialSnapshot()
        this.Hide()
    }

    ; 处理按键重置
    static _OnSettingsReset() {
        this._UpdateHotkeyControlsFromConfig()
        this._UpdateCustomControlsFromConfig()
        this._RefreshCustomHotkeyRows()
        ; 仅把热键与 SwitchHotkey 的初始快照更新为已保存的默认值
        for key in Config.AllHotkeys {
            try this._InitialValues[key] := this.MainGui[key].Value
        }
        try this._InitialValues["SwitchHotkey"] := this.MainGui["SwitchHotkey"].Value
        ; 重新评估脏状态：若还有其他未保存的非热键修改，保持 IsModified=true
        this.TrackChange("SwitchHotkey")
    }

    ; 处理单键设置变更
    static _OnSettingsChanged(data) {
        try {
            this._ApplySettingsChanged(data)
            this._SyncInitialValue(data.key)
        }
    }

    ; 内部：把变更值写回对应控件
    static _ApplySettingsChanged(data) {
        if (data.key = "Frame") {
            this.MainGui["Frame"].Value := this._FrameTextToIndex(data.value)
            return
        }
        if (data.key = "AutoBeginPause") {
            this.MainGui["AutoBeginPause"].Value := (data.value = "1" || data.value = 1) ? 1 : 0
            return
        }
        if (data.key = "AutoBeginSpeed") {
            this.MainGui["AutoBeginSpeed"].Value := (data.value = "1" || data.value = 1) ? 1 : 0
            return
        }
        if (data.key = "ThemeMode") {
            this.MainGui["ThemeMode"].Value := this._ThemeToIndex(data.value)
            return
        }
        if (data.key = "Language") {
            this.MainGui["Language"].Value := this._LanguageToIndex(data.value)
            return
        }
        value := data.value
        if (Config.AllHotkeys.Has(data.key) || data.key = "SwitchHotkey")
            value := KeyFormat.VirtualNewkeyFormat(value)
        this.MainGui[data.key].Value := value
    }

    ; 内部：把某键的初始快照对齐到控件当前值（无快照或无控件时跳过）
    static _SyncInitialValue(key) {
        if !this._InitialValues.Has(key)
            return
        try this._InitialValues[key] := this.MainGui[key].Value
    }

    ; 生成“已识别区服路径”多行文本
    static _BuildServerPathsText() {
        text := I18n.T("已识别区服路径：")
        found := false
        for serverId in ServerProfile.Ids() {
            path := Config.GetImportant("GamePath" serverId)
            if (path != "") {
                text .= "`n" serverId ": " path
                found := true
            }
        }
        if (!found)
            text .= "`n" I18n.T("（尚未识别到区服路径）")
        return text
    }

    ; 刷新已识别区服路径总览
    static _RefreshServerPathsText() {
        if (this.ServerPathsText != "")
            this.ServerPathsText.Value := this._BuildServerPathsText()
    }

    ; 同步游戏路径控件（清理无效路径只改内存工作副本、不发事件，须主动回读）
    static _RefreshGamePathControls() {
        this.SetControlValue("GamePath", Config.GetImportant("GamePath"))
        this._RefreshServerPathsText()
    }

    ; 生成“当前运行客户端”多行文本
    static _BuildRunningClientsText() {
        clients := GameClientRegistry.GetClients()
        text := I18n.T("当前运行客户端：")
        if (clients.Length = 0) {
            text .= "`n" I18n.T("（无）")
            return text
        }
        for client in clients {
            serverName := I18n.T("未知区服")
            profile := ServerProfile.Get(client.serverId)
            if (profile != "")
                serverName := I18n.T(profile.DisplayNameKey)
            text .= "`n" serverName " (pid=" client.pid ", hwnd=" client.hwnd ")"
        }
        return text
    }

    ; 刷新当前运行客户端总览
    static _RefreshRunningClientsText() {
        if (this.RunningClientsText != "")
            this.RunningClientsText.Value := this._BuildRunningClientsText()
    }

    ; 处理游戏路径检测到事件：仅在 GamePath 为空时填充，避免覆盖用户已有默认启动路径
    static _OnGamePathDetected(data) {
        if (Config.GetImportant("GamePath") = "") {
            this.SetControlValue("GamePath", data.path)
            this.TrackChange("GamePath")
        }
        this._RefreshServerPathsText()
    }

    ; 处理设置视图刷新请求
    static _OnSettingsViewRefreshRequested(data) {
        this._UpdateHotkeyControlsFromConfig()
        this._UpdateImportantControlsFromConfig()
        this._UpdateCustomControlsFromConfig()
        this._RefreshCustomHotkeyRows()
        this._RefreshGamePathControls()
        this._RefreshRunningClientsText()
    }

    ; 处理调试控制台打开事件
    static _OnConsoleOpened() {
        ShowTrayTip(I18n.T("调试日志控制台已打开"), "AFA", "Mute")
        SetTimer HideTrayTip, -3000
    }

    ; 处理更新公告可用事件（展示由 ChangelogUI 负责，此处预留）
    static _OnChangelogAvailable() {
    }

    ; 点击"手动检查更新"按钮
    static OnManualCheckClick() {
        EventBus.Publish("UpdateCheckRequested")
    }

    ; 检查完成，恢复按钮
    static OnCheckUpdateComplete() {
        try {
            this.BtnCheckUpdate.Opt("-Disabled")
            this.BtnCheckUpdate.Text := I18n.T("手动检查更新")
        }
    }

    ; 检查开始，禁用按钮
    static OnCheckUpdateStart() {
        try {
            this.BtnCheckUpdate.Opt("+Disabled")
            this.BtnCheckUpdate.Text := I18n.T("检查中...")
        }
    }

    ; 从托盘再次打开正在编辑的窗口时，保留主题预览与现有脏状态
    static Show() {
        Theme.Refresh()
        this.MainGui.Show()
        if this.CurrentTab = "specialOps"
            this._WatchWindowSize(true)
        StatusBarHints.ShowGreetingOnce()  ; 首次打开窗口显示时段问候语（进程内仅一次）
        if !this.IsModified {
            this.CaptureInitialSnapshot()
            this.SetIsModifiedFalse()
        }
        this.RefreshHotkeyConflicts()
        this.BtnSave.Focus()
        if (IsSet(WatchActiveWindow)) {
            SetTimer WatchActiveWindow, 50
        }
    }

    ; 隐藏GUI窗口
    static Hide() {
        EventBus.Publish("GuiHideStopHook")
        this.MainGui.Hide()
        if (IsSet(WatchActiveWindow)) {
            SetTimer WatchActiveWindow, 0
        }
    }

    ; 提交表单（返回包含所有控件值的对象）
    static Submit() {
        return this.MainGui.Submit(0)
    }

    ; 设置控件值
    static SetControlValue(controlName, value) {
        try {
            this.MainGui[controlName].Value := value
        }
    }

    ; 获取控件值
    static GetControlValue(controlName) {
        try {
            return this.MainGui[controlName].Value
        } catch {
            return ""
        }
    }

    ; 聚焦取消按钮
    static FocusCancelButton() {
        this.BtnCancel.Focus()
    }

    ; 获取窗口名称（用于WinActive等）
    static GetWindowName() {
        return this.WindowName
    }

    ; 将edit设为禁用
    static SetEditDisabled(ctrl, value) {
        if (value == 1)
            ctrl.Opt("-Disabled")
        else
            ctrl.Opt("+Disabled")
    }

    ; 更新源切换时联动 Token 行的启用/禁用
    static _OnUpdateSourceChange() {
        try {
            isGitHub := (this.MainGui["UpdateSource"].Value == 2)  ; 2 = GitHub
            this.MainGui["UseGitHubToken"].Enabled := isGitHub
            this.MainGui["GitHubToken"].Enabled := isGitHub
        }
    }

    ; 将修改状态改为已修改
    static SetIsModifiedTrue() {
        this.IsModified := true
        this.UpdateSaveButtonState()
    }

    ; 将修改状态改为未修改
    static SetIsModifiedFalse() {
        this.IsModified := false
        this.UpdateSaveButtonState()
    }

    ; 根据修改状态和冲突状态更新提示与保存按钮
    static UpdateSaveButtonState(limits := unset) {
        if !IsSet(limits)
            limits := GameWindowMode.EditorLimits()
        badSize := !GameWindowMode.ValidDraft(WindowShortcutEditor.Rows, limits)
        if this.CurrentTab = "specialOps"
            WindowShortcutEditor.MarkSizeProblems(limits)
        canSave := this.IsModified && !this.HasHotkeyConflicts && !badSize

        ; 焦点在即将禁用的"保存/应用"上时先移到"取消"，否则会被 Tab 顺序甩到当前分类首个控件
        if (!canSave
            && IsObject(this.BtnSave) && IsObject(this.BtnApply)
            && (this.BtnSave.Focused || this.BtnApply.Focused)) {
            try this.BtnCancel.Focus()
        }

        try this.BtnSave.Enabled := canSave
        try this.BtnApply.Enabled := canSave

        try {
            if badSize {
                this.HintUnsaved.Text := I18n.T("窗口尺寸无效")
                this.HintUnsaved.Visible := true
            } else if this.HasHotkeyConflicts {
                this.HintUnsaved.Text := I18n.T("存在按键冲突")
                this.HintUnsaved.Visible := true
            } else {
                this.HintUnsaved.Text := I18n.T("修改尚未保存或应用")
                this.HintUnsaved.Visible := this.IsModified
            }
        }
    }

    ; 重新计算冲突并增量标红冲突输入框，避免全量控件闪烁。
    static RefreshHotkeyConflicts() {
        result := HotkeyConflictValidator.FindAll(
            Config.AllHotkeys,
            Config.AllCustom,
            this._ProjectCustomHotkeys()
        )

        ; 构建本次冲突控件集合
        newConflicted := Map()
        for controlName, _ in result.ByControl
            newConflicted[controlName] := true

        ; 仅恢复不再冲突的控件颜色
        for controlName, _ in this._PrevConflictedControls {
            if !newConflicted.Has(controlName)
                try Theme.SetFont(this.MainGui[controlName], "cText")
        }
        ; 仅标红新增的冲突控件
        for controlName, _ in newConflicted {
            if !this._PrevConflictedControls.Has(controlName)
                try Theme.SetFont(this.MainGui[controlName], "cError")
        }

        this._PrevConflictedControls := newConflicted
        WindowShortcutEditor.MarkConflicts(newConflicted)
        this.HasHotkeyConflicts := result.HasConflicts
        this.UpdateSaveButtonState()
    }

    ; 捕获初始值快照（从当前 GUI 控件值读取）
    static CaptureInitialSnapshot() {
        this._InitialValues := Map()
        for name in ["WindowPinnedSize", "WindowSizeBindings"]
            this._InitialValues[name] := Config.GetImportant(name)
        for key in Config.AllHotkeys {
            try {
                this._InitialValues[key] := this.MainGui[key].Value
            }
        }
        ; Important 设置
        for key in this.GuiImportantKeys {
            try {
                this._InitialValues[key] := this.MainGui[key].Value
            }
        }
        ; Custom 设置
        try {
            this._InitialValues["SwitchHotkey"] := this.MainGui["SwitchHotkey"].Value
        }
        try {
            this._InitialValues["ClickDelay"] := this.MainGui["ClickDelay"].Value
        }
        for key in this.FrameSkipDelayKeys {
            try {
                this._InitialValues[key] := this.MainGui[key].Value
            }
        }
        ; 失焦悬停操作开关
        try {
            this._InitialValues["HoverOperate"] := this.MainGui["HoverOperate"].Value
        }
        ; 自定义按键
        this._InitialCustomHotkeys := this._CloneCustomHotkeys(Config.AllCustomHotkeys)
    }

    ; 勾选失焦悬停热键前确认风险
    static _OnHoverOperateClick(ctrl) {
        if (ctrl.Value && !this._HoverOperateWarned) {
            ctrl.Value := 0
            result := MessageBox.Confirm(
                I18n.T("此功能可能导致切出游戏窗口后，在鼠标未移出游戏窗口时误触发键盘热键并激活游戏窗口，是否开启？"),
                I18n.T("开启失焦悬停热键"))
            if (result != "Yes")
                return
            this._HoverOperateWarned := true
            ctrl.Value := 1
        }
        this.TrackChange("HoverOperate")
    }

    ; 跟踪控件变更——与初始快照对比，决定按钮启用/禁用
    static TrackChange(controlName) {
        if RegExMatch(controlName, "^WindowSlot[12]Key$")
            return
        if RegExMatch(controlName, "^CustomHotkey\d+Key$") {
            this.TrackCustomHotkeysChange()
            return
        }
        try {
            currentValue := this.MainGui[controlName].Value
        } catch {
            return
        }
        if (Config.AllImportant.Has(controlName)) {
            if (controlName = "Frame")
                Config.SetImportant("Frame", this._FrameIndexToText(currentValue))
            else if (controlName = "ThemeMode") {
                mode := this.ThemeModes[currentValue]
                Config.SetImportant("ThemeMode", mode)
                Theme.Preview(mode)
            }
            else if (controlName = "Language") {
                Config.SetImportant("Language", this.LanguageCodes[currentValue])
            }
            else
                Config.SetImportant(controlName, currentValue)
        }
        else if (Config.AllCustom.Has(controlName) && controlName != "SwitchHotkey") {
            Config.SetCustom(controlName, currentValue)
        }
        if (this._InitialValues.Has(controlName) && currentValue == this._InitialValues[controlName]) {
            if this._AllControlsMatchSnapshot()
                this.SetIsModifiedFalse()
        } else {
            ; 有差异
            this.SetIsModifiedTrue()
        }
    }

    ; 所有控件（热键/重要/自定义/自定义按键）是否与初始快照一致
    static _AllControlsMatchSnapshot() {
        for name in ["WindowPinnedSize", "WindowSizeBindings"] {
            if !(Config.GetImportant(name) == this._InitialValues.Get(name, ""))
                return false
        }
        for key in Config.AllHotkeys {
            try {
                if (this.MainGui[key].Value != this._InitialValues[key])
                    return false
            }
        }
        for key in this.GuiImportantKeys {
            try {
                if (this.MainGui[key].Value != this._InitialValues[key])
                    return false
            }
        }
        try {
            if (this.MainGui["SwitchHotkey"].Value != this._InitialValues["SwitchHotkey"])
                return false
        }
        try {
            if (this.MainGui["ClickDelay"].Value != this._InitialValues["ClickDelay"])
                return false
        }
        for key in this.FrameSkipDelayKeys {
            try {
                if (this.MainGui[key].Value != this._InitialValues[key])
                    return false
            }
        }
        try {
            if (this.MainGui["HoverOperate"].Value != this._InitialValues["HoverOperate"])
                return false
        }
        if !this._CustomHotkeysEqual(Config.AllCustomHotkeys, this._InitialCustomHotkeys)
            return false
        return true
    }

    ; 内部：隐藏所有标签页的控件
    static _HideAllControls(special := "") {
        if (special == "NotOther") {
            for ctrl in this.NotOtherControls {
                if (IsObject(ctrl)) {
                    try ctrl.Visible := false
                }
            }
            for ctrl in this.FrameRateControls {
                if (IsObject(ctrl)) {
                    try ctrl.Visible := false
                }
            }
            return
        }
        for ctrl in this.KeybindControls {
            if (IsObject(ctrl)) {
                try ctrl.Visible := false
            }
        }
        for ctrl in this.QuickControls {
            if (IsObject(ctrl)) {
                try ctrl.Visible := false
            }
        }
        for ctrl in this.StrongHoldProtocolControls {
            if (IsObject(ctrl)) {
                try ctrl.Visible := false
            }
        }
        for ctrl in this.CustomKeyControls {
            if (IsObject(ctrl)) {
                try ctrl.Visible := false
            }
        }
        for row in this.CustomRows {
            if (IsObject(row)) {
                try row.Label.Visible := false
                try row.Edit.Visible := false
                try row.Gear.Visible := false
            }
        }
        for ctrl in this.FrameRateControls {
            if (IsObject(ctrl)) {
                try ctrl.Visible := false
            }
        }
        for ctrl in this.SpecialOpsControls {
            if (IsObject(ctrl)) {
                try ctrl.Visible := false
            }
        }
        for ctrl in this.OtherSettingsControls {
            if (IsObject(ctrl)) {
                try ctrl.Visible := false
            }
        }
        this._HideOtherCategories()
    }

    ; 主题配置→下拉框索引
    static _ThemeToIndex(mode) {
        mode := Theme.Normalize(mode)
        for index, item in this.ThemeModes {
            if (item = mode)
                return index
        }
        return 1
    }

    ; 语言配置→下拉框索引
    static _LanguageToIndex(lang) {
        for i, item in this.LanguageCodes {
            if (item = lang)
                return i
        }
        return 1
    }

    ; 生成语言下拉框显示文本：固定使用各语言自己的写法
    static _BuildLanguageLabels() {
        labels := []
        for code in this.LanguageCodes
            labels.Push(this.LanguageDisplayNames[code])
        return labels
    }

    ; 帧率下拉框标签：首项「自动适配」+ 手动档位
    static _BuildFrameLabels() {
        labels := [I18n.T("自动适配")]
        for opt in Constants.FrameOptions
            labels.Push(opt)
        return labels
    }

    ; 帧率文本值→下拉框索引（1 = 自动适配）
    static _FrameTextToIndex(frameText) {
        if (frameText = "" || frameText = Constants.FrameAutoValue)
            return 1
        for i, opt in Constants.FrameOptions {
            if (opt = frameText)
                return i + 1
        }
        return 1
    }

    ; 下拉框索引→帧率文本值（1 = 自动适配）
    static _FrameIndexToText(index) {
        if (index <= 1)
            return Constants.FrameAutoValue
        return Constants.FrameOptions[index - 1]
    }

    ; 内部：显示指定控件组
    static _ShowControls(controls) {
        for ctrl in controls {
            if (IsObject(ctrl)) {
                try ctrl.Visible := true
            }
        }
    }

    ; 按 id 数组构建标签顺序；"other" 恒置尾
    static _BuildOrderedTabsFromIds(idList) {
        tabById := Map()
        for tabItem in this.TabItems
            tabById[tabItem.Id] := tabItem

        orderedTabs := []
        addedIds := Map()
        for tabId in idList {
            tabId := Trim(tabId)
            if (tabId != "" && tabById.Has(tabId) && !addedIds.Has(tabId)) {
                orderedTabs.Push(tabById[tabId])
                addedIds[tabId] := true
            }
        }
        for tabItem in this.TabItems {
            if addedIds.Has(tabItem.Id)
                continue
            addedIds[tabItem.Id] := true
            if tabItem.Id = "other" {
                orderedTabs.Push(tabItem)
                continue
            }
            otherIndex := 0
            for i, t in orderedTabs {
                if t.Id = "other" {
                    otherIndex := i
                    break
                }
            }
            if otherIndex > 0
                orderedTabs.InsertAt(otherIndex, tabItem)
            else
                orderedTabs.Push(tabItem)
        }
        return orderedTabs
    }

    ; 从配置恢复标签顺序与可见性；未知项会被忽略，新增项自动追加。
    static LoadTabSettingsFromConfig() {
        orderedTabs := this._BuildOrderedTabsFromIds(StrSplit(Config.GetImportant("TabOrder"), ","))

        hiddenIds := Map()
        for tabId in StrSplit(Config.GetImportant("HiddenTabs"), ",") {
            tabId := Trim(tabId)
            if (tabId != "")
                hiddenIds[tabId] := true
        }
        for tabItem in orderedTabs
            tabItem.Visible := !tabItem.CanHide || !hiddenIds.Has(tabItem.Id)

        this.TabItems := orderedTabs
    }

    ; 将标签管理器中的状态同步到隐藏表单控件与内存配置
    static SyncTabSettings() {
        orderParts := []
        hiddenParts := []
        for tabItem in this.TabItems {
            orderParts.Push(tabItem.Id)
            if (tabItem.CanHide && !tabItem.Visible)
                hiddenParts.Push(tabItem.Id)
        }
        this.MainGui["TabOrder"].Value := this.JoinTabSettingParts(orderParts)
        this.MainGui["HiddenTabs"].Value := this.JoinTabSettingParts(hiddenParts)
        this.TrackChange("TabOrder")
        this.TrackChange("HiddenTabs")
    }

    static JoinTabSettingParts(parts) {
        result := ""
        for index, part in parts
            result .= (index > 1 ? "," : "") part
        return result
    }

    static IsTabVisible(tabName) {
        if this.AppliedTabSettings.Visibility.Has(tabName)
            return this.AppliedTabSettings.Visibility[tabName]
        for tabItem in this.TabItems {
            if (tabItem.Id = tabName)
                return tabItem.Visible
        }
        return false
    }

    ; 提交标签顺序与可见性；与已应用快照一致则不重建界面
    static CommitTabSettings(refreshUi := true) {
        appliedOrder := []
        appliedVisibility := Map()
        for tabItem in this.TabItems {
            appliedOrder.Push(tabItem.Id)
            appliedVisibility[tabItem.Id] := !tabItem.CanHide || tabItem.Visible
        }

        tabSettingsChanged := !this._TabSettingsEqual(appliedOrder, appliedVisibility)

        this.AppliedTabSettings := {
            Order: appliedOrder,
            Visibility: appliedVisibility
        }

        if refreshUi && tabSettingsChanged
            this.ApplyTabSettings()
    }

    ; 待提交的标签设置是否与已应用快照一致
    static _TabSettingsEqual(order, visibility) {
        if (this.AppliedTabSettings.Order.Length != order.Length)
            return false
        for index, id in order {
            if (this.AppliedTabSettings.Order[index] != id)
                return false
        }
        ; 双向比对可见性键集合（含快照中已不存在的额外 ID）
        for id, visible in visibility {
            if !this.AppliedTabSettings.Visibility.Has(id)
                return false
            if this.AppliedTabSettings.Visibility[id] != visible
                return false
        }
        for id, visible in this.AppliedTabSettings.Visibility {
            if !visibility.Has(id)
                return false
            if visibility[id] != visible
                return false
        }
        return true
    }

    ; 按已应用顺序返回标签对象，并为未来新增标签提供自动追加兜底
    static GetTabsInAppliedOrder() {
        return this._BuildOrderedTabsFromIds(this.AppliedTabSettings.Order)
    }

    ; 获取排序最靠前的可见标签
    static GetFirstVisibleTab(functionalOnly := false) {
        for tabItem in this.GetTabsInAppliedOrder() {
            if (this.IsTabVisible(tabItem.Id) && (!functionalOnly || tabItem.Id != "other"))
                return tabItem.Id
        }
        return ""
    }

    ; 根据可见标签数组等分并排列顶部标签
    static LayoutTopTabs() {
        visibleTabs := []
        for tabItem in this.GetTabsInAppliedOrder() {
            isVisible := this.IsTabVisible(tabItem.Id)
            ; 仅当可见性变化时才赋值，避免无谓重绘
            if (tabItem.TextControl.Visible != isVisible)
                tabItem.TextControl.Visible := isVisible
            if (tabItem.ClickControl.Visible != isVisible)
                tabItem.ClickControl.Visible := isVisible
            if isVisible
                visibleTabs.Push(tabItem)
        }

        if (visibleTabs.Length == 0)
            return

        tabWidth := this.GuiWidth / visibleTabs.Length
        for index, tabItem in visibleTabs {
            tabX := tabWidth * (index - 1)
            ; 仅在位置/尺寸变化时 Move，避免文字闪烁
            tabItem.TextControl.GetPos(&curX, &curY, &curW, &curH)
            if (curX != tabX || curY != 5 || curW != tabWidth || curH != 20) {
                ; 仅在位置或尺寸实际变化时 Move，避免相同布局无谓重绘导致文字闪烁
                tabItem.TextControl.Move(tabX, 5, tabWidth, 20)
                ; 必须 Redraw：否则按旧宽度绘制出现错位/缺字残影
                tabItem.TextControl.Redraw()
            }
            tabItem.ClickControl.GetPos(&curX, &curY, &curW, &curH)
            if (curX != tabX || curY != 0 || curW != tabWidth || curH != 25)
                tabItem.ClickControl.Move(tabX, 0, tabWidth, 25)
        }

        try this.MainGui["DefaultStrongHoldProtocol"].Enabled := this.IsTabVisible("strongHoldProtocol")
    }

    ; 解析回退标签
    static _ResolveFallbackTab() {
        fallbackTab := this.GetFirstVisibleTab(true)
        if (fallbackTab = "")
            fallbackTab := this.GetFirstVisibleTab()
        return fallbackTab
    }

    ; 统计当前可见的功能标签数量（排除"其他设置"）
    ; 须读 tabItem.Visible（工作态）而非 IsTabVisible（已应用快照）
    static _CountVisibleFunctionalTabs() {
        count := 0
        for tabItem in this.TabItems {
            if (tabItem.Id != "other" && tabItem.Visible)
                count++
        }
        return count
    }

    ; 应用标签管理器状态；当前页被隐藏时切到排序最靠前的可见页
    static ApplyTabSettings() {
        this.RenderTabManager()
        if (this.CurrentTab != "" && !this.IsTabVisible(this.CurrentTab)) {
            this.SwitchTab(this._ResolveFallbackTab())
            return
        }

        if !this.IsTabVisible(this.LastActiveTab) {
            fallbackTab := this._ResolveFallbackTab()
            if (fallbackTab != "") {
                this.LastActiveTab := fallbackTab
                this.IsStrongHoldPlanActive := fallbackTab = "strongHoldProtocol"
                EventBus.Publish("ActiveTabChangeRequested", {tabName: fallbackTab})
            }
        }

        if (this.CurrentTab != "") {
            this.LayoutTopTabs()
            this._UpdateTopTabBar(this.CurrentTab)
            if !this.IsTabVisible("strongHoldProtocol") {
                for ctrl in this.StrongHoldConflictHints
                    try ctrl.Visible := false
            }
        }
        else
            this.LayoutTopTabs()
    }

    ; 刷新“自定义”页中的标签管理器行
    static RenderTabManager() {
        for index, tabItem in this.TabItems {
            rowY := this.TabManagerRowStartY + (index - 1) * this.TabManagerRowHeight
            ; 背景层固定 F5F7FA，高亮层用 Visible 切换
            tabItem.RowBackground.Move(this.TabManagerX, rowY, this.TabManagerRowWidth, 26)
            tabItem.RowHighlight.Move(this.TabManagerX, rowY, this.TabManagerRowWidth, 26)
            tabItem.RowHighlight.Visible := index = this.TabDragIndex
            ; 行内偏移：手柄 +9、标签 +40、眼睛图标 +201
            tabItem.DragControl.Move(this.TabManagerX + 9, rowY + 4, 24, 18)
            tabItem.ManagerLabel.Move(this.TabManagerX + 40, rowY + 4, 150, 18)
            tabItem.EyeControl.Move(this.TabManagerX + 201, rowY + 4, 24, 18)

            tabItem.ManagerLabel.Text := tabItem.Label (tabItem.CanHide ? "" : I18n.T("（无法隐藏）"))
            Theme.SetFont(tabItem.ManagerLabel, tabItem.Visible ? "cHeading" : "cMuted")
            ; 眼睛图标用 U+E890，蓝=显示/灰=隐藏
            tabItem.EyeControl.Text := Chr(0xE890)
            Theme.SetFont(tabItem.EyeControl, tabItem.Visible ? "s11 cAccent" : "s11 cMuted", "Segoe MDL2 Assets")
            ; Z 序：背景 < 高亮 < 文字与命中控件（只调 Z 序，不动 HWND/位置/尺寸）
            for ctrl in [tabItem.RowHighlight, tabItem.RowBackground]
                this._SetOverlayZ(ctrl, 1)
            for ctrl in [tabItem.DragControl, tabItem.ManagerLabel, tabItem.EyeControl]
                this._SetOverlayZ(ctrl, 0)
        }
    }

    ; HWND_TOP=0；0x13 = NOMOVE | NOSIZE | NOACTIVATE
    static _SetOverlayZ(ctrl, insertAfter) {
        if !DllCall("user32\SetWindowPos", "Ptr", ctrl.Hwnd, "Ptr", insertAfter,
            "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x13) {
            if !this._OverlayZWarned {
                this._OverlayZWarned := true
                Logger.Warn("Gui", "调整双缓冲叠层失败，win32=" A_LastError)
            }
        }
    }

    ; 必须同时监听 WM_LBUTTONDOWN(0x0201) 与 WM_LBUTTONDBLCLK(0x0203)
    static RegisterTabManagerMouseHandlers() {
        if (this._TabManagerHandlersRegistered)
            return
        this._TabManagerHandlersRegistered := true

        ; 须同时监听 0x0201 与 0x0203（CS_DBLCLKS 下双击第二次按下发 0x0203）
        OnMessage(0x0201, ObjBindMethod(GuiManager, "HandleTabManagerMouseDown"))
        OnMessage(0x0203, ObjBindMethod(GuiManager, "HandleTabManagerMouseDown"))
        OnMessage(0x0200, ObjBindMethod(GuiManager, "HandleTabManagerMouseMove"))
        OnMessage(0x0202, ObjBindMethod(GuiManager, "HandleTabManagerMouseUp"))
    }

    static GetTabManagerHit(controlHwnd) {
        for index, tabItem in this.TabItems {
            if (controlHwnd = tabItem.EyeControl.Hwnd)
                return {Index: index, IsEye: true}
            if (controlHwnd = tabItem.RowBackground.Hwnd
                || controlHwnd = tabItem.RowHighlight.Hwnd
                || controlHwnd = tabItem.DragControl.Hwnd
                || controlHwnd = tabItem.ManagerLabel.Hwnd)
                return {Index: index, IsEye: false}
        }
        return ""
    }

    ; MouseGetPos 返回物理像素，行坐标是逻辑像素，须换算（否则缩放下发拖拽位置偏移）
    static GetTabManagerLogicalY() {
        MouseGetPos(, &mouseY)
        return mouseY * 96 / A_ScreenDPI
    }

    static HandleTabManagerMouseDown(wParam, lParam, msg, hwnd) {
        MouseGetPos(, , , &controlHwnd, 2)
        hit := this.GetTabManagerHit(controlHwnd)
        if !IsObject(hit)
            return

        tabItem := this.TabItems[hit.Index]
        if hit.IsEye {
            if tabItem.CanHide {
                if tabItem.Visible && this._CountVisibleFunctionalTabs() <= 1 {
                    MessageBox.Info(I18n.T("至少保留一个功能标签页，不能隐藏全部功能标签。"), I18n.T("提示"))
                } else {
                    tabItem.Visible := !tabItem.Visible
                    this.SyncTabSettings()
                    this.RenderTabManager()
                }
            }
            return
        }

        this.TabDragIndex := hit.Index
        this.TabDragStartY := this.GetTabManagerLogicalY()
        this.TabDragMoved := false
        this.RenderTabManager()
        DllCall("SetCapture", "Ptr", this.MainGui.Hwnd)
    }

    static HandleTabManagerMouseMove(wParam, lParam, msg, hwnd) {
        if (this.TabDragIndex = 0)
            return

        mouseY := this.GetTabManagerLogicalY()
        if (!this.TabDragMoved && Abs(mouseY - this.TabDragStartY) < 4)
            return
        this.TabDragMoved := true

        targetIndex := Floor(
            (mouseY - this.TabManagerRowStartY) / this.TabManagerRowHeight
        ) + 1
        targetIndex := Max(1, Min(this.TabItems.Length, targetIndex))
        if (targetIndex = this.TabDragIndex)
            return

        movedItem := this.TabItems.RemoveAt(this.TabDragIndex)
        this.TabItems.InsertAt(targetIndex, movedItem)
        this.TabDragIndex := targetIndex
        this.RenderTabManager()
    }

    static HandleTabManagerMouseUp(wParam, lParam, msg, hwnd) {
        if (this.TabDragIndex = 0)
            return

        DllCall("ReleaseCapture")
        moved := this.TabDragMoved
        this.TabDragIndex := 0
        this.TabDragStartY := 0
        this.TabDragMoved := false
        if moved {
            this.SyncTabSettings()
        }
        this.RenderTabManager()
    }

    ; 内部：隐藏所有其他设置分类控件
    static _HideOtherCategories() {
        for _, info in this.OtherCategories {
            for ctrl in info[1] {
                if (IsObject(ctrl)) {
                    try ctrl.Visible := false
                }
            }
        }
    }

    ; 颜色与 TabFontState 记录不一致时才 SetFont（避免文字重绘闪烁）
    static _SetTabFontOnce(tabName, color) {
        ; 键缺失视为无记录，保证首次调用总会 SetFont
        prevColor := this.TabFontState.Has(tabName) ? this.TabFontState[tabName] : ""
        if (prevColor != color) {
            this.TabFontState[tabName] := color
            switch tabName {
                case "keyBind":
                    Theme.SetFont(this.TxtKeybind, color)
                case "quick":
                    Theme.SetFont(this.TxtQuick, color)
                case "strongHoldProtocol":
                    Theme.SetFont(this.TxtStrongHoldProtocol, color)
                case "customKeys":
                    Theme.SetFont(this.TxtCustomKeys, color)
                case "specialOps":
                    Theme.SetFont(this.TxtSpecialOps, color)
                default:
                    Theme.SetFont(this.TxtOther, color)
            }
        }
    }

    ; 更新顶部标签栏样式/勾叉/指示线（与页面控件刷新解耦）
    static _UpdateTopTabBar(tabName) {
        isStrongHoldTab := tabName = "strongHoldProtocol"
        isPlanActive := this.IsStrongHoldPlanActive
        showModeStatus := this.IsTabVisible("strongHoldProtocol") || isPlanActive

        ; 仅当颜色与记录不一致时才 SetFont
        this._SetTabFontOnce("keyBind", tabName = "keyBind" ? "cAccent" : "cText")
        this._SetTabFontOnce("quick", tabName = "quick" ? "cAccent" : "cText")
        this._SetTabFontOnce("strongHoldProtocol", isStrongHoldTab ? "cAccent" : "cText")
        this._SetTabFontOnce("other", tabName = "other" ? "cAccent" : "cText")
        this._SetTabFontOnce("customKeys", tabName = "customKeys" ? "cAccent" : "cText")
        this._SetTabFontOnce("specialOps", tabName = "specialOps" ? "cAccent" : "cText")

        if isPlanActive {
            keybindText := I18n.T("常规作战") " ✗"
            quickText := I18n.T("快捷操作") " ✗"
            strongHoldText := I18n.T("卫戍协议") " ✓"
        } else {
            keybindText := showModeStatus ? I18n.T("常规作战") " ✓" : I18n.T("常规作战")
            quickText := showModeStatus ? I18n.T("快捷操作") " ✓" : I18n.T("快捷操作")
            strongHoldText := showModeStatus ? I18n.T("卫戍协议") " ✗" : I18n.T("卫戍协议")
        }
        if (this.TxtKeybind.Text != keybindText)
            this.TxtKeybind.Text := keybindText
        if (this.TxtQuick.Text != quickText)
            this.TxtQuick.Text := quickText
        if (this.TxtStrongHoldProtocol.Text != strongHoldText)
            this.TxtStrongHoldProtocol.Text := strongHoldText

        ; 移动指示线到当前选中的标签
        visibleTabs := []
        for tabItem in this.GetTabsInAppliedOrder() {
            if this.IsTabVisible(tabItem.Id)
                visibleTabs.Push(tabItem.Id)
        }
        for index, id in visibleTabs {
            if (id != tabName)
                continue
            tabWidth := this.GuiWidth / visibleTabs.Length
            this.TabIndicator.Move(tabWidth * (index - 1), 23, tabWidth, 2)
            break
        }
        this._SetOverlayZ(this.TabIndicator, 0)
        this.TabIndicator.Redraw()
    }

    static _UpdateTabUI(tabName) {
        ; 首先隐藏所有标签页的控件
        this._HideAllControls()
        this.LayoutTopTabs()

        ; 切换到常规作战页
        if (tabName = "keyBind") {
            ; 更新标签样式与指示线
            this._UpdateTopTabBar("keyBind")

            ; 显示常规作战控件
            this._ShowControls(this.KeybindControls)
            ; 显示重置按键与帧率区控件
            this._ShowControls(this.NotOtherControls)
            this._ShowControls(this.FrameRateControls)
        }

        ; 切换到快捷操作页
        else if (tabName = "quick") {
            this._UpdateTopTabBar("quick")
            this._ShowControls(this.QuickControls)
            this._ShowControls(this.NotOtherControls)
            this._ShowControls(this.FrameRateControls)
        }

        ; 切换到卫戍协议页
        else if (tabName = "strongHoldProtocol") {
            this._UpdateTopTabBar("strongHoldProtocol")
            this._ShowControls(this.StrongHoldProtocolControls)
            this._ShowControls(this.NotOtherControls)
            this._ShowControls(this.FrameRateControls)
        }

        ; 切换到自定义按键页
        else if (tabName = "customKeys") {
            this._UpdateTopTabBar("customKeys")
            this._ShowControls(this.CustomKeyControls)
            this._ShowControls(this.NotOtherControls)
            this._ShowControls(this.FrameRateControls)
        }

        ; 切换到特殊操作页
        else if (tabName = "specialOps") {
            this._UpdateTopTabBar("specialOps")
            this._ShowControls(this.SpecialOpsControls)
            this._WatchWindowSize(true)
            this._ShowControls(this.NotOtherControls)
        }

        ; 切换到其他设置页
        else if (tabName = "other") {
            this._UpdateTopTabBar("other")
            this._SwitchOtherCategory(this.CurrentOtherCategory, true)
            this._HideAllControls("NotOther")
        }
        if !this.IsTabVisible("strongHoldProtocol") {
            for ctrl in this.StrongHoldConflictHints
                try ctrl.Visible := false
        }
        this._UpdateHotkeyControlsFromConfig()
        this._UpdateImportantControlsFromConfig()
        this._UpdateCustomControlsFromConfig()
        this._RefreshCustomHotkeyRows()
    }

    ; 内部：切换其他设置页面的分类
    static _SwitchOtherCategory(categoryName, force := false) {
        if (!force && categoryName = this.CurrentOtherCategory)
            return
        this.CurrentOtherCategory := categoryName

        ; 确保导航元素可见
        this._ShowControls(this.OtherSettingsControls)

        ; 先全亮再收敛：否则切换分类时各分类左蓝条会闪一次
        info := this.OtherCategories[categoryName]
        targetIndex := info[2]
        for i, indicator in this.NavIndicators {
            try indicator.Visible := (i = targetIndex)
            ; 置于导航文字背景之上（双缓冲 Z 序），不动位置与焦点
            if (i = targetIndex)
                ; 与顶部强调线一致：双缓冲下置于导航文字背景之上，不改变位置或焦点
                this._SetOverlayZ(indicator, 0)
        }

        ; 隐藏所有分类控件
        this._HideOtherCategories()

        ; 显示目标分类控件
        for ctrl in info[1] {
            try ctrl.Visible := true
        }
        ; 上面的遍历会连带点亮 RowHighlight，需重绘管理器恢复
        if (categoryName = "Display")
            this.RenderTabManager()
        ; 切换到更新分类时，同步 Token 行状态
        if (categoryName = "Update") {
            this._OnUpdateSourceChange()
        }

        ; 先全亮再收敛为仅目标项：否则切换分类时每个分类左侧蓝条会快速闪烁一次
        for i, navItem in this.NavItems {
            if (i = targetIndex) {
                Theme.SetFont(navItem, "cAccent")
            } else {
                Theme.SetFont(navItem, "cText")
            }
        }
    }

    ; 切换标签页
    static SwitchTab(tabName) {
        if !this.IsTabVisible(tabName) {
            tabName := this._ResolveFallbackTab()
        }
        modeDrifted := (tabName = "strongHoldProtocol" && !this.IsStrongHoldPlanActive)
            || ((tabName = "keyBind" || tabName = "quick") && this.IsStrongHoldPlanActive)
        if (tabName = this.CurrentTab && !modeDrifted)
            return
        WindowShortcutEditor.CancelRecording()
        this.CurrentTab := tabName

        ; 记录最后选中的功能标签页（排除管理型标签页）
        if (tabName != "other" && tabName != "customKeys" && tabName != "specialOps") {
            ; 记录最后选中的功能标签页（排除管理型标签页）
            this.LastActiveTab := tabName
        }

        ; 通知 HotkeyService 更新内部 ActiveTab/Group
        EventBus.Publish("ActiveTabChangeRequested", {tabName: tabName})

        ; 更新UI
        this._UpdateTabUI(tabName)
    }

    static _ShowChangelog() {
        configDir := A_AppData "\ArknightsFrameAssistant\PC"
        changelogFile := configDir "\changelog.json"
        if (!FileExist(changelogFile)) {
            MessageBox.Info(I18n.T("暂无更新公告，请先连接网络检查更新。"), I18n.T("提示"))
            return
        }
        ChangelogChecker.ChangelogFile := changelogFile
        body := ChangelogChecker._ReadAndBuildBody()
        if (body != "")
            ChangelogUI.Show(Version.Get(), body)
        else
            MessageBox.Info(I18n.T("暂无更新公告。"), I18n.T("提示"))
    }

    ; 启动 GUI 并注册 Alt+F4 退出热键（原为文件末尾顶层副作用）
    static Start() {
        this.Init()
        if (this._AltF4Registered)
            return
        this._AltF4Registered := true
        HotIf(IsSettingsWindowActive)
        Hotkey("!F4", HandleSettingsAltF4, "On")
        HotIf
    }

    ; 重建设置窗口
    static Rebuild() {
        WindowShortcutEditor.CancelRecording()
        CustomKeyEditor.Close()   ; 主窗口重建（切换语言）前先关闭编辑窗口
        if (this.MainGui = "") {
            this.Init()
            return
        }
        oldGui := this.MainGui
        this.MainGui := ""
        this.ServerPathsText := ""
        this.RunningClientsText := ""
        Theme.Destroy(oldGui)
        StatusBarHints.Reset()   ; 状态栏随主窗口重建：清空悬停表/轮播状态/控件引用（OnMessage 保留）
        this._ClearControlArrays()
        this.Init()
    }

    ; 原地清空动态控件数组/Map（避免重建时重复追加）
    static _ClearControlArrays() {
        for arr in [
            this.KeybindControls,
            this.QuickControls,
            this.StrongHoldProtocolControls,
            this.SpecialOpsControls,
            this.CustomKeyControls,
            this.CustomRows,
            this.OtherSettingsControls,
            this.NavItems,
            this.NavIndicators,
            this.GeneralControls,
            this.DisplayControls,
            this.LaunchControls,
            this.UpdateControls,
            this.CustomControls,
            this.AboutControls,
            this.LogControls,
            this.NotOtherControls,
            this.FrameRateControls,
            this.StrongHoldConflictHints,
            this.TabItems,
            this.TabFontState,
            this.FrameSkipLabels
        ] {
            if (IsObject(arr) && Type(arr) = "Array") {
                while (arr.Length > 0)
                    arr.Pop()
            }
        }
        this._PrevConflictedControls := Map()
        this.TabFontState := Map()
        this.FrameSkipLabels := Map()
        this._InitialCustomHotkeys := []
        this.AppliedTabSettings := {Order: [], Visibility: Map()}
        this.CurrentTab := ""
    }
}

; 设置窗口是否为当前活动窗口（供 Alt+F4 热键使用）
IsSettingsWindowActive(*) {
    return GuiManager.MainGui != "" && WinActive("ahk_id " GuiManager.MainGui.Hwnd)
}

; Alt+F4 始终退出设置窗口
HandleSettingsAltF4(*) {
    ExitApp()
}

; 处理 GUI 隐藏时停止 Hook 的事件
HandleGuiHideStopHook(*) {
    WindowShortcutEditor.CancelRecording()
    KeyBinder.StopHook()
}
