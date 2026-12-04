; == 全局常量定义 ==
; 全局常量定义；热键元数据由 base/hotkey_schema.ahk 单一来源生成。

class Constants {
    static DefaultTabOrder := "keyBind,quick,strongHoldProtocol,customKeys,specialOps,other"

    ; 界面主题模式：唯一合法值集合与规范化规则
    static ThemeModes := ["auto", "light", "dark"]

    ; 规范化主题模式：大小写不敏感，非法值回退 auto
    static NormalizeThemeMode(mode) {
        mode := StrLower(mode)
        for item in this.ThemeModes
            if (item = mode)
                return mode
        return "auto"
    }

    ; 延迟常量
    static Delay30 := 34      ; 30帧
    static Delay60 := 17      ; 60帧
    static Delay90 := 12      ; 90帧
    static Delay120 := 9      ; 120帧
    static Delay144 := 8      ; 144帧
    static Delay165 := 7      ; 165帧
    static Delay180 := 6      ; 180帧
    static Delay240 := 5      ; 240帧

    ; 按游戏实际帧率换算单帧延迟；≥120 统一按 120 档，给游戏掉帧留容错
    static DelayForFrameRate(fps) {
        if (fps <= 0)
            return this.Delay60
        if (fps >= 120)
            return this.Delay120
        return Ceil(1000 / fps)
    }

    ; 帧率自动适配的配置值（Frame/Frame155 文本值）；其余值为手动档位
    static FrameAutoValue := "auto"

    ; 手动帧率档位（下拉框显示文本；下拉框首项为本类 FrameAutoValue，由 GUI 加本地化标签）
    static FrameOptions := ["30", "60", "90", "120", "144", "165", "180", "240+"]
    ; 帧率文本→旧版序号（仅用于 Frame 键写入；旧版优先读 Frame155，无法识别 auto，回滚时按旧版默认档位运行）
    static FrameTextToOldIndex := Map("auto","3", "30","1", "60","2", "90","3", "120","4", "144","5", "165","6", "180","6", "240+","7")
    ; 旧版序号→帧率文本（用于迁移和回退）
    static FrameOldIndexToText := Map("1","30", "2","60", "3","90", "4","120", "5","144", "6","165", "7","240+")

    ; 手动档位文本→单帧延迟；未知档位返回 0
    static DelayForFrameText(frameText) {
        if (frameText = "30")
            return this.Delay30
        if (frameText = "60")
            return this.Delay60
        if (frameText = "90")
            return this.Delay90
        if (frameText = "120")
            return this.Delay120
        if (frameText = "144")
            return this.Delay144
        if (frameText = "165")
            return this.Delay165
        if (frameText = "180")
            return this.Delay180
        if (frameText = "240+")
            return this.Delay240
        return 0
    }


    ; 按键名称映射
    static KeyNames := HotkeySchema.GetKeyNames()

    ; 热键启用分组，同时作为冲突检测的唯一分组数据源
    static CombatHotkeys := HotkeySchema.GetGroupMap("combat")
    static QuickHotkeys := HotkeySchema.GetGroupMap("quick")
    static StrongHoldHotkeys := HotkeySchema.GetGroupMap("strongHold")
    static GlobalHotkeys := HotkeySchema.GetGroupMap("global")

    ; 重要设置名称映射
    static ImportantNames := Map(
        "AutoExit", "自动退出",
        "AutoOpenSettings", "自动打开设置界面",
        "ExitOnWindowClose", "关闭窗口时退出AFA",
        "Frame", "游戏内帧率设置（兼容旧版）",
        "Frame155", "游戏内帧率设置",
        "AutoUpdate", "自动检查更新",
        "LastDismissedVersion", "上次忽略的更新版本",
        "UpdateChannel", "更新渠道",
        "UpdateSource", "更新源",
        "UseGitHubToken", "是否使用GitHub Token",
        "GitHubToken", "GitHub Token",
        "GamePath", "游戏路径",
        "GamePathCN", "国服游戏路径",
        "GamePathBILI", "哔哩哔哩服游戏路径",
        "GamePathTC", "繁中服游戏路径",
        "GamePathJP", "日服游戏路径",
        "GamePathKR", "韩服游戏路径",
        "GamePathEN", "国际服游戏路径",
        "PreferredServer", "首选区服",
        "LastActiveServer", "上次识别区服",
        "AutoRunGame", "随AFA自动启动明日方舟",
        "AutoStartWithGame", "随明日方舟自动启动AFA",
        "DismissedChangelogVersion", "已忽略公告版本",
        "DefaultStrongHoldProtocol", "默认启动卫戍协议方案",
        "TabOrder", "标签页顺序",
        "HiddenTabs", "隐藏的标签页",
        "AutoBeginPause", "开局自动暂停",
        "AutoBeginSpeed", "开局自动二倍速",
        "WindowSizeMode", "窗口大小模式",
        "WindowCustomWidth", "自定义窗口宽度",
        "WindowCustomHeight", "自定义窗口高度",
        "WindowLastSize", "最近窗口大小",
        "WindowRestoreSession", "游戏窗口还原记录",
        "WindowPinnedSize", "固定的窗口尺寸",
        "WindowSizeBindings", "一键窗口尺寸快捷键",
        "BackCeaseOperations", "使用“返回上级菜单”放弃行动",
        "InLevelGuard", "在非战斗关卡场景禁用常规战斗热键",
        "DebugEnabled", "显示调试日志控制台",
        "Language", "界面语言",
        "ThemeMode", "界面主题"
    )

    ; 自定义设置名称映射
    static CustomNames := Map(
        "ClickDelay", "点击延迟",
        "SwitchHotkey", "启用/禁用热键",
        "FrameSkip16msDelay", "前进16ms延迟",
        "FrameSkip33msDelay", "前进33ms延迟",
        "FrameSkip166msDelay", "前进166ms延迟",
        "HoverOperate", "游戏窗口未激活时允许鼠标悬停在窗口上触发热键"
    )

    ; 自定义按键：单条数量上限与类型选项
    static CustomHotkeyMax := 12
    static CustomHotkeyTypeOptions := [
        {code: "global", nameKey: "全局按键"},
        {code: "combat", nameKey: "常规作战类"},
        {code: "quick", nameKey: "快捷操作类"},
        {code: "strongHold", nameKey: "卫戍协议类"}
    ]
    ; 自定义按键功能选项（功能码 + 显示名键）
    static CustomHotkeyFuncOptions := [
        {code: "click", nameKey: "单击"}
    ]
}
