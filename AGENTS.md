# AGENTS.md

This file provides guidance to AI coding agents (DeepSeek Harness / dsh, etc.) when working with code in this repository.

> **本文件只放「每轮任务都必须遵守的约束」。** 机制细节、历史沿革、参数取舍与陷阱解释在 [`docs/for_agents/`](docs/for_agents/README.md)（分册索引），**改到对应模块时再读**。
> 判断标准：这条内容「不知道就不会去查」吗？是 → 写进下方[铁律速查](#铁律速查新代码必须遵守)；否 → 写进分册。

## 项目概述

明日方舟帧操小助手（ArknightsFrameAssistant, AFA）— 优化明日方舟 PC 端体验的 Windows 工具。基于 **AutoHotkey v2** 开发，提供全按键自定义、过帧操作、卫戍协议一键操作等功能。仅对明日方舟进程生效。

## 构建与开发

- **语言**: AutoHotkey v2　|　**编辑器**: VS Code + AHK++ 扩展　|　**入口文件**: `src/main.ahk`
- **离线文档（优先于模型内置知识）**：AHK v2 官方文档在 `docs/ahk_docs/`（若没有请自行获取，优先读 `docs/ahk_docs/lib/`），Windows API 文档在 `docs/win_docs/`。内置 AHK 知识可能过时或不完整。
- **不用 AHK 执行/编译 AFA**：默认不编译或启动 AFA；只有用户明确要求构建时才使用已验证的本地 AutoHotkey/Ahk2Exe 工具。GUI、提权、计划任务和真实游戏联动的验收由用户操作并反馈。
- **验收分工**：运行时与 GUI 验收以手工测试为主。每次完成行为修改后，调用 `test-checklist` skill 生成测试清单并逐项引导用户验证；清单放 `test/` 目录，格式参考 `test/template/test_template.md`。**代理归档只改文件名**：测试完成后重命名为 `finished_test_*.md`，文件留在 `test/`；移入 `test/archive/` 仅由维护者手动进行，代理不得移动。
- **不创建任何 AHK 脚本做任何测试** 所有需要测试确认的项一律请求用户进行，不要擅自创建或执行任何AHK脚本
- **不使用 worktree 开发**；提前查看 `.gitignore` 确认哪些更改不需要 commit（`CONTEXT.md`、`docs/adr`、`docs/architecture`、`docs/plan` 是本地文件，勿当作共享文档编辑）。
- **Git 操作全由用户自行进行**：用户没要求就不要 commit、不要 push、不创建 PR、不创建或改变 branch。用户要求提交时，对 diff 详细分类并分开提交，标题与描述通顺易懂。
- **翻译前先从 `docs/i18n/glossary.md` 取游戏术语官方译法**，再动手翻译。

## 架构概览

> **当前架构约束**（新代码必须遵守）：
> 1. 四层单向依赖 `bootstrap → ui → core → base`；core 不得引用 ui，base 不得引用 core/ui。
> 2. 所有 `.ahk` 只定义、零顶层副作用；启动由 `main.ahk` 显式 `App.Bootstrap()` 执行。
> 3. 事件命名统一 `XxxRequested`（命令）/ `XxxChanged`/`Started`/`Completed`（事实）。
> 4. 配置写入只经 `SettingsService`；热键元数据只来自 `base/hotkey_schema.ahk`；`State` 类已删除，字段归唯一 owner。

**启动流程**（`main.ahk` 的 `App.Bootstrap()`）：环境初始化 → 单例识别 → 非管理员 `*RunAs` 提权重启 → `Logger.Init()` → 各域 `Init()` → `SettingsService.Initialize()` 加载配置 → 随游戏自启校准 → 资源提取 → `GameKeys.Init()` → `GameFrameRate.Init()` → `HotkeyService.HotkeyOn()` → GUI 初始化 → 发布 `AppStartCompleted` → `GameMonitor.Start()` → Legacy 事件收尾。
**顺序依赖**：`GameKeys.Init()`、`GameFrameRate.Init()` 都必须在 `HotkeyOn()` **之前**；`SingleInstance.Release()` 必须先于 `*RunAs` 重启。完整流程（按 `StartupMark` 语义标记定位，不写行号）见 [module_responsibilities.md](docs/for_agents/module_responsibilities.md#启动流程当前实现)。

**模块职责**（全部 `.ahk` 的职责表）见 [module_responsibilities.md](docs/for_agents/module_responsibilities.md#模块职责)。改某个模块前先查它，勿凭猜测扩写。

## 铁律速查（新代码必须遵守）

> 每条都是「不知道就会写出 bug」的硬约束。**规则名本身是链接**，点进去是该条的完整解释。

### AHK 语言与 API

| 约束 | 说明 |
|------|------|
| [写 AHK 代码前先扫一遍陷阱分册](docs/for_agents/ahk_v2_pitfalls.md) | 以下是最易踩的几条；完整清单在分册内 |
| [删除前必须判存在](docs/for_agents/ahk_v2_pitfalls.md#filedeletemapdeletehasownprop) | `FileDelete`/`Map.Delete` 对不存在目标**抛异常**，先 `FileExist`/`Has`；普通对象属性用 `HasOwnProp`，Map 键才用 `Has` |
| [判空用 `StrLen(v) = 0`](docs/for_agents/ahk_v2_pitfalls.md#ahk-数值比较陷阱) | **不要用 `= ""`** 参与数值真值判断：两侧都是字符串时按字典序比较（`"0" != ""` 为真）；判数字用 `IsNumber`；字符串排序用 `StrCompare` |
| [不要写 `1..5`](docs/for_agents/ahk_v2_pitfalls.md#ahk-v2-没有范围运算符) | v2 无 `..` 范围运算符，**编译不报错**但运行时报 `Float has no property named "5"`。用 `loop 5` 或数组字面量 |
| [箭头函数只支持单表达式](docs/for_agents/ahk_v2_pitfalls.md#ahk-箭头函数限制与函数名引用) | `(p) => expr` 不支持 `{ }` 语句块，多行逻辑用嵌套函数闭包 |
| [Map 里的 `Fn:` 是函数对象](docs/for_agents/ahk_v2_pitfalls.md#ahk-箭头函数限制与函数名引用) | 直接 `Fn(x)` 调用；v2 不再有 v1 的 `Func("函数名")` 写法，不要再对函数对象套 `Func(fn)`，空 `catch` 还会掩盖真实异常 |
| [`SetTimer Func, 0` 是解除](docs/for_agents/ahk_v2_pitfalls.md#settimer-func-0-是解除定时器) | 取消待触发回调、**不调用函数**；与 `SetTimer Func, -8000`（一次性调用）含义不同 |
| [回调按函数对象身份匹配](docs/for_agents/ahk_v2_pitfalls.md#回调定时器热键按函数对象身份匹配) | `SetTimer` 启动/取消须用同一函数对象（缓存 `ObjBindMethod` 到静态属性），否则取消失效、定时器永不停歇；`HotIf`/`Hotkey` 同理须用唯一条件对象 |
| [下拉框 `.Value` 用索引、控件无 `Destroy()`](docs/for_agents/ahk_v2_pitfalls.md#dropdownlistvalue-陷阱) | `DropDownList.Value` 始终 1-based（`AltSubmit` 只影响 `Gui.Submit()` 返回值）；[控件对象无 `Destroy()`](docs/for_agents/ahk_v2_pitfalls.md#ahk-控件无-destroy)，Text 改 `.Value` 不会自动重新量宽 |
| [`File.Read` 只接受 1 参数](docs/for_agents/ahk_v2_pitfalls.md#fileread-只接受-1-参数) | 二参形式抛 `Too many parameters`；读字节用 `File.RawRead(&Buffer, Bytes)` |

### 热键、注入与游戏交互

| 约束 | 说明 |
|------|------|
| [`{Blind}` 透传/注入](docs/for_agents/key_designs_hotkey.md#send-的-capslock-与修饰键副作用) | `Send` 默认改写 CapsLock 并释放-重注入物理按住的修饰键。`GameKeys.SendDown/SendUp/Tap` 与 `KeyForward` 透传一律 `Send "{Blind}{...}"`；**不用**全局 `SetStoreCapsLockMode False` |
| [帧开头轮询推论](docs/for_agents/key_designs_hotkey.md#明日方舟-pc-端按键识别帧开头状态轮询) | 游戏每帧开头轮询一次按键。AFA 注入某键 down 后、游戏下一帧轮询前，**不允许任何同键 up 到达游戏**（含透传补发），否则本次按下整次丢失 |
| [递归抑制须键级作用域](docs/for_agents/key_designs_hotkey.md#send-注入会触发热键) | 回调内 Send 同键必须加防递归标志，且用 `Map(pureKey→true)` 而非全局布尔（全局布尔会让第二个键的物理 up 被误挡→卡键） |
| [`InjectedPressKeys` 抑制补发](docs/for_agents/key_designs_hotkey.md#注入按下状态标记-gamekeysinjectedpresskeys) | 注入动作自管该键完整按下（down→up），`ActionUpForward` 见标记即抑制补发 up |
| [按住型热键用 `HoldGuard` 收尾](docs/for_agents/hold_guard.md#2-新模型按住去重状态机) | 动作入口靠 `HoldGuard.TryBegin` 去键盘自动重复（一个按住周期只执行一次），松开靠 `RegisterTail` 注册收尾回调；按住型动作还须兜住「按下与松开几乎同时到达、收尾回调来不及注册」——用 `HoldGuard.IsHolding()` 自检并取消，否则该状态永久驻留 |
| [Up 变体的 `~` 须与 down 同形](docs/for_agents/key_designs_hotkey.md#常规作战关卡守卫与按键透传) | `_RegisterOne` 给非拦截键注册 `~X`，其 `X Up` 也必须带 `~`：吞键型 Up 会让 AHK 连该键的 down 一起吞掉（防卡键规则），表现为该键在非游戏窗口彻底失灵且**零日志** |
| [中断保护二选一](docs/for_agents/key_designs_hotkey.md#线程抢占风险已修复) | 热键动作的互斥语义不可混用：**只有过帧三件套用 `Critical`**（帧数精确性依赖完全不可中断）；需"防定时器抖动但放行其他热键"用 `Thread "NoTimers"`。单键写口的短 `Critical` 仅用于一次写入、快照与事件的串行化，进入时保存、退出时恢复原有状态 |
| [勿恢复热键洪峰告警](docs/for_agents/key_designs_hotkey.md#热键频率阈值) | `A_HotkeyInterval := 0` 是**永久关闭**该告警（不是调高上限），代价已接受——不得擅自恢复 |
| [勿硬编码游戏窗口判定](docs/for_agents/key_designs_hotkey.md#多区服与热路径预算) | 禁止在热键/监控路径直接写 `"ahk_exe Arknights.exe"`，宽松回退集中在 `GameTarget`；热键路径只允许 O(1) 查表 + 最多 2 次轻量 Win32 调用 |
| [勿依赖 Map 枚举顺序](docs/for_agents/key_designs_hotkey.md#map-枚举顺序陷阱) | AHK v2 Map 枚举是哈希序；涉及"谁优先命中"的遍历必须走 `ServerProfile.Order` 显式顺序（否则官服布局被误判为 B服，issue #329） |
| [守卫位置函数用 `SafeWinGetClientPos`](docs/for_agents/key_designs_hotkey.md#常规作战关卡守卫与按键透传) | 窗口关闭时返回 false 而非抛 `TargetError` |

### 配置、日志与 i18n

| 约束 | 说明 |
|------|------|
| [配置写入只经 `SettingsService`](docs/for_agents/key_designs_base.md#配置存储已提交配置与设置草稿) | 运行时只读 `SettingsService.GetCommitted()` 的已提交快照；设置窗口只编辑 `SettingsDraft` 草稿；`Config` 只负责配置存储、迁移、规范化与原子写入，不再保留配置工作副本 |
| [单键变更须同步草稿与控件](docs/for_agents/key_designs_ui.md#脏状态与窗口重建) | 经 `SettingsService.UpdatePersistedValue` 发出的 `SettingsChanged` 一律表示该值已落盘：窗口有活动草稿时，把该键的草稿与控件同步为新已提交值并重算真实差异；该路径键写入前已有未保存草稿时保留草稿/控件，不覆盖。脏状态只比较设置草稿与已提交配置，不维护独立初始值镜像 |
| [新增热键/配置项四处同步](docs/for_agents/key_designs_base.md#constants-类) | `HotkeySchema.Items`（带 `nameKey`）、`Constants.CustomNames`、`Config._DefaultCustom`、四张 locale 表；漏了会导致设置无法保存 |
| [主题规范化单一入口](docs/for_agents/key_designs_ui.md#主题生命周期与预览) | 合法值集合与规则只在 `Constants.NormalizeThemeMode`/`Constants.ThemeModes`，勿在别处再写一份 switch |
| [文案键 = 中文原文](docs/for_agents/i18n.md) | 新增用户可见文案即以中文原文为键，同步 zh-Hant / ja-JP / ko-KR / en-US 四表；日志/调试/内部异常**保持中文不译** |
| [大资源表拆 `Data2`](docs/for_agents/i18n.md#资源编译内置-map) | AHK 单条静态 `Map(...)` 约 19KB 解析上限，勿把 `Data2` 合并回单表 |
| [布局/文案改动须五语言人工验证](docs/for_agents/i18n.md) | 逐语言核对换行/截断/对齐；优先"测量真实宽度"而非估算值 |
| [`Logger.Debug` 不落盘](docs/for_agents/key_designs_base.md#logger-日志系统) | 只进 DebugView 与实时调试控制台，不写日志文件、不进 critical 上下文；需要落盘的信息一律用 `Info`/`Warn`/`Error` |

### 调试与诊断

| 约束 | 说明 |
|------|------|
| [不能用环境变量注入构造测试条件](docs/for_agents/key_designs_base.md) | AFA 非管理员时 `*RunAs` 提权会**重建干净环境块**，`$env:X='1'` 全部丢失。需特定变量时先在已提权会话设好再启动；**测试结论必须能自证前提成立** |
| [`#Warn All, Off` 抑制了全部警告](docs/for_agents/ahk_v2_pitfalls.md) | 调试异常行为时不会看到警告输出，需手动排查 |

## 代码规范

**以 [CONTRIBUTING.md](CONTRIBUTING.md) 为准**（完整版含注释规范示例）。AGENTS.md 只重申最容易跑偏的三条：

- 命名：函数/方法/全局变量/静态变量大驼峰 `CheckVersion()`，局部变量小驼峰 `gameProcess`，常量全大写 `MAX_RETRY`
- Commit 遵循 Conventional Commits `feat(scope): subject`，subject 用中文；scope 与模块文件名一致（如 `game_keys`）。**测试清单例外**：scope 用 `test`、类型用 `docs`（如 `docs(test):`）
- 分支命名 `feat/描述`、`fix/描述`、`ui/描述` 等；PR 目标分支为 `develop`（非 main）
- 不要在代码里留过程性注释、判断性说明注释、修改原因注释、历史说明注释、文档指向注释，这些应该进[docs/for_agents](docs/for_agents)而不是放在注释里

## 版本号

- **AFA**：在 `src/lib/base/version.ahk` 的 `Version.Number` 中定义，版本检查器通过 GitHub API 或国内源 CDN 对比此值与远程 release tag/version.json
- **AHK**：版本以 [CONTRIBUTING.md](CONTRIBUTING.md)「开发环境」为准（不复述数字，避免升级时两处不同步），无需向用户确认
- **Windows**：跟随测试环境，自行获取，无需向用户确认

## Agent skills

### Issue tracker

规格与工单只保存在被 `.gitignore` 忽略的 `.scratch/` 本地 Markdown 中；不创建 issue，不提交或推送。见 `docs/agents/issue-tracker.md`。

### Triage labels

本地工单的 `Status:` 使用中文状态词。见 `docs/agents/triage-labels.md`。

### Domain docs

单上下文；工程依据以 `AGENTS.md` 与 `docs/for_agents/` 为准，本地术语表与 ADR 需核对后使用。见 `docs/agents/domain.md`。
