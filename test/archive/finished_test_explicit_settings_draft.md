# 测试清单：保存与应用接受显式设置草稿

> 对应更改：工单 09。引入可复制的设置草稿值集；保存、应用、校验与持久化改为以显式候选草稿为输入，规范化只作用于候选，失败不改写窗口正在编辑的值、磁盘、已提交配置或运行状态；成功后规范化值回显并建立新基线。

## 测试环境

| 项目 | 信息 |
|------|------|
| AFA 版本 | `v2.3.5`（当前分支源码运行） |
| AutoHotkey 版本 | `v2.0.26` |
| Windows 版本 | `Windows 11 26H2（build 26300.10251）` |
| 测试日期 | `2026-12-16` 至 `2026-12-17`（跨零点） |

## 测试前准备

- [x] 完整退出 AFA 并备份 `%AppData%\ArknightsFrameAssistant\PC`；测试结束后已关闭测试进程、释放文件锁并还原原始配置（AppData 55 个文件与备份逐文件哈希一致），测试备份与临时助手已清理。
- [x] 用备份副本建立受控基线：`AutoRunGame=0`、`AutoUpdate=0`、`AutoStartWithGame=0`、`AutoOpenSettings=1`、`AutoExit=0`、`DebugEnabled=0`、`Language=auto`、`ThemeMode=light`、`ClickDelay=500`、`InLevelGuard=1`；保留有效的 `GamePathCN` 并以此为有效路径来源。
- [x] 以管理员权限源码运行当前分支（`C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe` + `E:\AFA\src\main.ahk`），并能查看 `%AppData%\ArknightsFrameAssistant\PC\logs\afa-*.log`。
- [x] 静态检查全部通过（无需手工重复）：`python -X utf8 tools/layer_check.py --baseline KNOWN_VIOLATIONS`、`python -X utf8 tools/event_contract_check.py`、`python -X utf8 tools/config_read_check.py`、`python -X utf8 tools/test_config_read_check.py`（12 项）、`python -X utf8 tools/i18n_check.py`、AutoHotkey `/ErrorStdOut=UTF-8 /validate src\main.ahk`。

---

## 单元测试

本次未新增独立 GUI 控件或配置项。设置草稿的值集完整性与副本隔离已在上方静态检查中核对；用户可见的保存、应用、取消、规范化回显与失败保留由以下集成流程验证。

---

## 集成测试

### 流程 1：应用成功、取消、保存并关闭与重启持久化

> 涉及模块：`settings_draft.ahk`、`settings_service.ahk`、`config.ahk`、`gui.ahk`

- [x] **操作（A1）**：在「常规作战」页把「仅在关卡内启用常规作战热键（实验性）」（`InLevelGuard`）从 `true` 点成 `false`，出现红色「修改尚未保存或应用」且保存/应用启用；点「应用设置」→ 独立窗标题「应用成功」、正文「设置已应用！」→ 确定。
- [x] **预期/实际（A1）**：应用成功前后窗口保留；确定后复选框为 `false`、脏提示消失、两按钮禁用；日志 `[Settings] 设置已应用`；磁盘 `InLevelGuard=0`。
- [x] **操作/实际（A2）**：再次把复选框从 `false` 点成 `true`（脏提示出现、两按钮启用）后点击「取消」→ 主窗隐藏（`isOnScreen=false`），日志 `[Settings] 取消设置修改并恢复配置`；磁盘仍 `InLevelGuard=0`，未保存的 `true` 被丢弃。
- [x] **操作/实际（A3）**：重启后主窗复选框仍为 `false`，确认 Apply 已落盘；点成 `true` → 点击「保存并关闭」→ 独立窗标题「保存成功」、正文「设置已保存！后续可双击右下角托盘区图标或通过右键菜单打开设置」→ 确定；主窗隐藏，磁盘 `InLevelGuard=1`，日志「设置已保存并关闭」。
- [x] **基线变化**：A1 后把复选框点回 `true` 再点回 `false` 时，脏提示消失且两按钮禁用，说明应用成功后的控件值被作为新基线，没有虚假未保存状态。

### 流程 1b：规范化路径回显并成为新基线（D1/D2）

> 涉及模块：`settings_draft.ahk`、`settings_service.ahk`、`config.ahk`、`server_profile.ahk`、`gui.ahk`

- [x] **前置**：受控基线 `GamePath` 为含 `.` 段的反斜杠有效等价路径 `E:\Hypergryph Launcher\games\Arknights Game\.\Arknights.exe`，`AutoOpenSettings=1`、`ClickDelay=500`、`InLevelGuard=1`；由主代理切到「其他设置 → 启动与退出」。CUA 确认路径框显示原始含 `.` 路径与已勾选的「启动时打开设置窗口」。
- [x] **操作（D1）**：取消勾选「启动时打开设置窗口」（`AutoOpenSettings` 1→0，脏提示出现、两按钮启用），保留路径框的带 `.` 草稿；点击「应用设置」→「设置已应用！」→ 确定。
- [x] **预期/实际（D1）**：窗口保留；路径框回显规范化的无 `.` 反斜杠路径 `E:\Hypergryph Launcher\games\Arknights Game\Arknights.exe`；`AutoOpenSettings=false`；脏提示消失、保存/应用禁用。磁盘 `GamePath` 为规范化路径、`AutoOpenSettings=0`、`InLevelGuard=1`、`ClickDelay=500`；日志有 CN 路径识别与 `[Settings] 设置已应用`。
- [x] **操作/预期（D2）**：把「启动时打开设置窗口」由 `false` 点成 `true`（脏提示出现、两按钮启用），再点回 `false` → 脏提示消失、两按钮禁用；日志无新增保存记录，证明新基线来自规范化后的回显路径，而非旧带 `.` 输入。

### 流程 1c：自定义设置 `ClickDelay` 应用成功（D3）

- [x] **操作**：主代理切到「其他设置 → 自定义」（标题「自定义设置」），CUA 截图为初始 `点击延迟=500`；CUA 双击数值区选中并用 `typeText` 输入 `510` → 脏提示出现、两按钮启用；点「应用设置」→「设置已应用！」→ 确定。
- [x] **预期/实际**：窗口保留、截图显示点击延迟 `510`、脏提示消失、两按钮禁用；磁盘 `ClickDelay=510`；日志 `[Timing] 时序缓存刷新：… ClickDelay 500→510` 与 `[Settings] 设置已应用`。
- **备注**：UIA 对 Spinner/RangeValue 的读数一直是 `100`，与初始 500、编辑中 510、保存后 510/520 的截图均不符，该字段以 CUA 截图为界面证据，磁盘值由主代理核对。

### 流程 2：失效路径确认选择「否」时保留窗口草稿与磁盘原状

> 涉及模块：`settings_service.ahk`、`settings_draft.ahk`、`config.ahk`、`gui.ahk`

- [x] **前置**：退出 AFA 后在受控 `Settings.ini` 把 `GamePath` 改为 `C:\__AFA_MISSING__\Arknights.exe`，`InLevelGuard=1`；记录 INI SHA256 `7EF9656C…1392`、JSON SHA256 `E2E195D4…EADD`，启动 AFA 并打开设置。
- [x] **操作**：CUA 确认 `InLevelGuard` 复选框 `true`，点成 `false`（脏提示出现、两按钮启用）；点击「保存并关闭」→ 弹出标题「路径不存在」，正文列出失效路径并询问「是否清除这些路径记录并继续保存？」→ 点「否(N)」。
- [x] **预期/实际**：保存中止、窗口仍在（`isOnScreen=true`）；复选框仍为 `false`、脏提示仍在、保存/应用仍启用；没有成功或错误弹窗。磁盘 `InLevelGuard=1`、`GamePath` 仍为失效路径，INI/JSON SHA256 与操作前完全一致。日志 `[WARN] [Settings] 保存中止：用户选择自行修正无效路径，共 1 条`、`[WARN] [Settings] 设置保存中止`，无成功记录。
- [x] **取消**：点「取消」→ 窗口隐藏，日志「取消设置修改并恢复配置」，磁盘与哈希仍完全不变。

### 流程 3：锁住 Settings.ini 保存失败后，窗口草稿与已提交状态保留且可重试

> 涉及模块：`settings_service.ahk`、`settings_draft.ahk`、`config.ahk`、`gui.ahk`

- [x] **前置**：同流程 2 的失效 `GamePath` 基线（INI SHA256 `7EF9656C…1392`、`InLevelGuard=1`），以管理员权限启动 AFA 并打开设置；主代理用 `[IO.File]::Open(Settings.ini,'Open','ReadWrite','None')` 独占锁住 `Settings.ini`。
- [x] **操作/实际（C1）**：CUA 确认复选框 `true` → 点成 `false` → 点「保存并关闭」→ 在「路径不存在」确认框选「是(Y)」→ 独立窗标题「设置保存失败」，正文「配置文件写入失败：Failed」→ 点「确定」。之后主窗仍可见，复选框仍 `false`、红「修改尚未保存或应用」仍在、保存/应用仍启用；无成功提示。
- [x] **预期/实际（C1 数据）**：锁期间未读文件；主代理确认解锁前磁盘 INI 仍 `InLevelGuard=1`、`GamePath=C:\__AFA_MISSING__\Arknights.exe`，SHA256 仍 `7EF9656C…1392`；日志 `[Config] 配置文件保存失败：Failed`、`[Settings] 设置保存中止`，无成功记录。
- [x] **操作（C2）**：主代理释放锁并确认可写后，CUA **不重新编辑**任何控件，直接再点「保存并关闭」→ **再次**出现「路径不存在」确认框（证明上次失败没有把候选的清理结果写进窗口草稿/基线）→ 点「是(Y)」→ 独立窗标题「保存成功」，主窗隐藏。
- [x] **预期/实际（C2 数据）**：日志 `[Settings] 已清除 1 条失效游戏路径记录：C:\__AFA_MISSING__\Arknights.exe`、`[Settings] 设置已保存并关闭`；磁盘 `InLevelGuard=0`、`GamePath` 已清空、`GamePathCN` 仍有效，其余受控基线项保持。

### 流程 4：CustomHotkeys.json 写入失败回滚时保留窗口草稿与 Settings.ini

> 涉及模块：`settings_service.ahk`、`settings_draft.ahk`、`config.ahk`、`custom_hotkey_store.ahk`

- [x] **前置（E1）**：有效 canonical `GamePath`、`ClickDelay=510`、`AutoOpenSettings=0`、`InLevelGuard=1` 的 clean 基线（INI SHA256 `CCE6B793…67FD454`、JSON `E2E195D4…EADD`），窗口在「其他设置 → 自定义」；主代理独占锁住 `CustomHotkeys.json`，设置文件未锁。
- [x] **操作/实际（E1）**：CUA 把「点击延迟」`510→520`（截图显示 520、脏提示出现、两按钮启用）；点「应用设置」→ 独立窗标题「设置保存失败」，正文两段「配置文件写入失败：Failed」「设置未保存，原配置已恢复。」→ 点「确定」。窗口仍保留且显示 520、脏提示与启用的保存/应用仍在；没有「设置已应用！」。
- [x] **预期/实际（E1 数据）**：主代理核对 Settings.ini 已由 520 回滚为 `ClickDelay=510`、SHA256 仍 `CCE6B793…67FD454`；JSON SHA256 仍 `E2E195D4…EADD`。日志 `[CustomHotkeyStore] 写入失败：Failed`、`[Settings] 保存中止：自定义按键文件写入失败：Failed`、`[Settings] 设置未保存，回滚结果：Settings.ini=已恢复，计划任务=已恢复`，以及「设置保存失败」弹窗记录。
- [x] **操作/预期（E2）**：主代理确认锁释放并验证 JSON 可写后，CUA 不重新编辑直接点「应用设置」→「应用成功 / 设置已应用！」→ 确定；窗口保留、ClickDelay 显示 520、脏提示消失、两按钮禁用；磁盘 `ClickDelay=520`，日志 `[Timing] … ClickDelay 510→520` 与 `[Settings] 设置已应用`。
- **回归**：失败流程没有把 Settings.ini 留在两次写入之间的中间状态，JSON 哈希未变且未出现成功提示；解锁后不编辑直接重试成功。

### 流程 5：重启只读确认与值集覆盖

- [x] **操作/实际（F）**：最后一次重启（PID 16220，新主窗 `windowId=18090020`）后，默认「常规作战」页 `InLevelGuard=true`、保存/应用禁用、无脏提示；主代理切到「其他设置 → 自定义」后，CUA 只读截图确认 `ClickDelay=520`、快捷键框回显 `LSHIFT+鼠标中键`／`LALT+鼠标中键`、过帧档位 16/30/165、失焦悬停=false、两按钮禁用；磁盘 `ClickDelay=520`、`AutoOpenSettings=1`、`InLevelGuard=1`、`GamePath` canonical，JSON 未变。
- [x] **四类值集（静态）**：`SettingsDraft` 覆盖热键、重要设置、自定义设置和自定义按键四组值，`FromCommitted()` 从已提交快照完整派生；`_DraftFromWorkingCopy()` 复制全部四组值。本轮动态修改并成功提交了重要设置（`InLevelGuard`、`AutoOpenSettings`、`GamePath`）与自定义设置（`ClickDelay`），并验证失败不改变窗口中这些正在编辑的值。

---

## 回归测试

- [x] 正常应用成功保留窗口、保存并关闭成功隐藏窗口、取消丢弃草稿，提示文案与既有行为一致（A1–A3、B2）。
- [x] 失效路径的既有「路径不存在」确认框、选「否」保留编辑与磁盘、选「是」清除路径并继续保存均保持原行为；日志和清理记录正确（B、C2）。
- [x] 配置文件写入失败提示、`CustomHotkeys.json` 写入失败后 Settings.ini 回滚/提示及重试行为正常（C1、E1–E2）。
- [x] 测试结束已关闭测试进程、解除文件锁、还原 `%AppData%\ArknightsFrameAssistant\PC` 原备份（还原后与备份逐文件一致）、恢复原自启计划任务，并删除备份/助手/截图/临时文件。

---

## 测试结果

- [x] 工单 09 核心行为 CUA 实测通过（A1–A3、B/B2、C1/C2、D1–D3、E1/E2、F），未发现本票相关产品缺陷。
- [ ] 存在问题（本轮无；详见下方备注）
- [ ] 所有扩展回归项均已逐项人工确认（未动态覆盖项见流程 5 与回归测试；不影响本票核心验收）

## 问题反馈

本轮没有未解决的工单 09 产品缺陷。
