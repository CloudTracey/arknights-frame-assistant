# 参考：事件清单、配置与发布流程

> AGENTS.md 参考资料分册。查具体事件名/配置键/发布步骤时读本文件。
> 事件命名的**规则**（命令 `XxxRequested` / 事实 `XxxChanged|Started|Completed|Available`）与新增代码的约束见 [AGENTS.md 铁律速查](../../AGENTS.md#铁律速查新代码必须遵守)。

## EventBus 事件清单

事件契约由 `tools/event_contract_check.py` 静态校验（涉及 `EventBus.Publish/Subscribe` 的改动必须运行）：每个事件只有一个发布者，payload 字段以代码内事件声明为准。下表按域整理，标注 `Legacy` 的是为兼容保留的旧前缀名，新代码不应继续使用。

### 应用与生命周期

| 事件 | 说明 |
|------|------|
| `AppStartCompleted` | 启动完成（触发自动更新检查与游戏自动启动） |
| `SettingsShowRequested` | 请求显示设置窗口 |
| `ActiveTabChangeRequested` | 请求切换活动标签页 |
| `LocaleChanged` | 语言已切换 |
| `ConsoleOpened` | 调试控制台已打开 |

### 热键与按键绑定

| 事件 | 说明 |
|------|------|
| `HotkeyOff` | 热键总关闭（`Legacy`）。**没有** `HotkeyOn` 事件——开启是 `HotkeyService.HotkeyOn()` 方法调用，勿当事件找 |
| `HotkeyToggleRequested` | 请求切换热键开关 |
| `PlanToggleRequested` | 请求在常规方案与卫戍协议方案之间切换 |
| `HotkeyStateChanged` | 热键状态事实 |
| `HotkeyGroupChanged` | 热键组切换事实 |
| `SwitchHotkey` | 切换键触发 |
| `SwitchKeyChanged` | 切换键变更事实 |
| `SetSwitchKey` / `UnsetSwitchKey` | 切换键管理（`Legacy`） |
| `KeyBindFocusCancel` | 按键绑定取消（`Legacy`） |
| `HotkeyBindingsChanged` | 按键绑定变更（触发冲突检测刷新） |
| `GameKeysChanged` | 游戏按键映射变更（注册表轮询检出） |
| `InLevelChanged` | 关卡内判定状态变更 |

### GUI 刷新（全为 `Legacy`）

`GuiUpdateHotkeyControls`、`GuiUpdateImportantControls`、`GuiUpdateCustomControls`、`GuiHideStopHook`。

### 设置

保存、应用、取消、重置由 `GuiManager` 直接调用 `SettingsService` 并消费结构化结果（重置只修改当前设置草稿，不写盘也不刷新运行态）；`SettingsSaveRequested` / `SettingsApplyRequested` / `SettingsCancelRequested` / `SettingsResetRequested` 命令事件与 `SettingsCancelled` 事件已移除。保存/应用和单键写入后的运行态刷新由设置协调边界显式逐域应用配置并汇总 `failedDomains`，不再发布 `SettingsSaved`/`SettingsApplied`/`SettingsReset` 事件。

| 事件 | 说明 |
|------|------|
| `SettingsChanged` | 单键设置已持久化并替换进已提交配置；payload 为 `{key, value, previousValue}`（`previousValue` 为写入前的已提交值）；仅界面据此同步草稿与控件并重算真实差异，运行域不再订阅 |
| `SettingsRuntimeApplyCompleted` | 单键设置完成显式运行域应用配置后的事实；payload 为 `{success, failedDomains}`；仅界面据此在 `failedDomains` 非空时显示失败域警告 |
| `SettingsSaveStarting` | 保存前通知 |
| `AutoBeginToggleCompleted` | 自动暂停或自动二倍速开关切换结果（`key`、`success`、`value`，界面层据此显示托盘反馈） |

### 更新

| 事件 | 说明 |
|------|------|
| `UpdateCheckRequested` / `UpdateConfirmRequested` / `UpdateIgnoreRequested` / `UpdateManualDownloadRequested` / `UpdateDownloadCancelRequested` | 更新命令 |
| `UpdateCheckStarted` / `UpdateCheckCompleted` | 检查阶段事实 |
| `UpdateAvailable` | 发现新版本（携带实际检查来源与本次设置快照供下载降级复用） |
| `UpdateDownloadStarted` / `UpdateDownloadProgress` / `UpdateDownloadRetryScheduled` / `UpdateFallbackNotice` / `UpdateDownloadCompleted` / `UpdateDownloadFailed` / `UpdateDownloadCancelled` | 下载阶段事实 |

### 更新公告

`ChangelogShowRequested`、`ChangelogAvailable`。关闭公告时的忽略版本写入由公告界面直接调用设置协调边界。

### 游戏客户端与路径

`GameClientsChanged`、`ForegroundClientChanged`、`CheckGamePathClick`、`GamePathDetected`。

### 游戏帧率

`GameFrameRateChanged`：游戏帧率自动识别结果（payload 含 `ok`/`fps`/`vsync`/`strategy`/`refreshRate`/`serverId`/`reason`；`ok=false` 时 `TimingService` 回退 60fps）。

## 配置文件与数据文件

- **`Settings.ini`**：`%AppData%\ArknightsFrameAssistant\PC\Settings.ini`，四个 Section：`[Hotkeys]`、`[Main]`、`[Custom]`、`[OneShot]`（一次性动作标记，不属于用户设置，保存流程不得删除）。GitHub Token 以 DPAPI 加密存于 `[Main] GitHubTokenProtected`（带 `dpapi:v1:` 前缀）。详见 [key_designs_base.md](key_designs_base.md#配置文件)。
- **`CustomHotkeys.json`**：自定义按键独立存储，与 `Settings.ini` 隔离，唯一 owner 是 `base/custom_hotkey_store.ahk`。
- **`changelog.json`**：`%AppData%\ArknightsFrameAssistant\PC\changelog.json`，存放从 GitHub Releases API 拉取的发布内容，由 `ReleaseRepository._SaveChangelogCache()` 写入、`ChangelogChecker` 读取。
- **日志与资源**：`…\PC\logs\`（`afa-*.log` / `critical-*.log`）、`…\PC\resources\`（`FileExtractor` 提取的嵌入资源）。

## 发布流程

见 [CONTRIBUTING.md](../../CONTRIBUTING.md) 的「版本发布流程」章节。与国内源同步相关的机制（`release-sync.yml`、`version.json`、5 个 GitHub Secrets、SHA-256 校验）见 [key_designs_base.md](key_designs_base.md#github-action-发布同步)。

## 静态检查工具

| 工具 | 命令 | 何时必须运行 |
|------|------|--------------|
| `tools/layer_check.py` | `python -X utf8 tools/layer_check.py --baseline KNOWN_VIOLATIONS` | 涉及跨模块引用或 include 顺序的改动 |
| `tools/config_read_check.py` | `python -X utf8 tools/config_read_check.py`（规则自测：`python -X utf8 tools/test_config_read_check.py`） | 涉及运行时读取设置、配置存储、旧配置入口/工作副本字段或迁移的改动（已接入 CI） |
| `tools/event_contract_check.py` | `python -X utf8 tools/event_contract_check.py` | 涉及 `EventBus.Publish/Subscribe` 的改动（已接入 CI） |
| `tools/i18n_check.py` | `python -X utf8 tools/i18n_check.py` | 涉及文案或语言资源的改动 |
