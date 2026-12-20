# DW-5 验证记录：WebView2 高版本检测（issue #3）

> 日期：2026-12-20 · 机器：本机 Windows 11 22631 x64（系统装有 WebView2 Evergreen 158.0.4370.61，随包 Fixed 109.0.1518.78）

## 1. 目标与硬约束

- Win10/11 上系统 WebView2 严格高于随包 109 时改用 Evergreen（`CreateAsync(null, ...)`）；否则回退 Fixed 109。
- 安装器读注册表 `pv`，系统版本够高就跳过 444 MB 的随包 Fixed 安装；安装包始终保留在发布目录供 Win7/回退使用。
- **硬约束：Win7 没有 Evergreen，必须始终走 Fixed 109，且任何改动都不能让 Win7 启动失败。**
  - 代码层：`ShellPaths.IsPreWindows8()` 为真时直接选 Fixed，**不调用 Evergreen**；
  - 回退层：Evergreen 初始化抛异常时，本机装有 Fixed 109 就自动回退它；若安装时因系统版本更高跳过了随包 Fixed（本机无 109），则给出明确错误并提示运行发布目录里的 `WebView2-Fixed-109.0.1518.78-Setup.exe`，不是静默失败（审查反馈 #6 后已按此修正文档与错误信息）；
  - 强制层：`LINKBOTS_WIN7_WEBVIEW2_FORCE_FIXED=1` 可强制 Fixed（安装器同名 `LINKBOTS_WIN7_INSTALL_FORCE_FIXED=1` 强制装随包版本）。

## 2. 改动

| 位置 | 改动 |
|---|---|
| `src/LinkBots-win7/WebView2Selection.cs`（新增） | 纯逻辑：版本解析/比较、`Choose(preWindows8, availableVersion, forceFixed)`；Win7 或强制开关时恒为 Fixed；仅「系统版本严格更高」才 Evergreen |
| `src/LinkBots-win7/MainForm.cs` | 用选择结果创建环境：Evergreen 走 `CreateAsync(null, folder, null)`；失败时若有 Fixed 109 则回退，若安装时已跳过随包安装（本机无 109）则抛出明确错误并提示运行 Fixed 安装包；每次把选中的内核写 `%APPDATA%\LinkBots-win7\logs\webview2.log` |
| `installer/LinkBots-win7.nsi` | 读 HKLM(64/32)/HKCU 的 EdgeUpdate `pv`，`${VersionCompare}` 比较，≥109 则跳过随包安装；`IsDottedVersion` 拒绝非法 pv（防误跳过）；保留 `WebView2-Fixed-109...Setup.exe` 为回退 |
| `tests/LinkBots-win7.Tests/Program.cs` | 新增 WebView2Selection 单测：版本比较、Win7 强制 Fixed、强制开关、null/非法版本、158 → Evergreen |
| `tests/webview2-install.test.mjs`（新增） | 安装器 pv 判定回归（含「Win7 无 pv → 装随包 109」「158 → 跳过」「低版本 → 装」「非法 pv → 不跳过」「强制固定 → 装」） |

## 3. 测试

`powershell -ExecutionPolicy Bypass -File scripts\test.ps1`：C# **150** / inject 51 / factory-seed 18 / WebView2 安装判定 18，全部通过。

关键单测（节选）：
- `Choose(true, "158.0.4370.61", null) == Fixed109` —— Win7 即使用户报更高版本也走 Fixed；
- `Choose(false, "158.0.4370.61", null) == Evergreen`；
- `Choose(false, "109.0.1518.78", null) == Fixed109`（等版本不升级）；
- `Choose(false, "158.0.4370.61", "1") == Fixed109`（强制固定）；
- `Compare(null, "109.0.1518.78") < 0`（探测不到系统版本时回退）。

## 4. 真机验证（Win11，DW-5 壳装入干净目录 `D:\LinkBots-win7-dw5`）

### 4.1 系统 Evergreen 158 路径
- 启动后 `%APPDATA%\LinkBots-win7\logs\webview2.log`：`Evergreen 158.0.4370.61`
- CDP 读取 UA：`Mozilla/5.0 (Windows NT 10.0; Win64; x64) ... Chrome/158.0.0.0 Safari/537.36 Edg/158.0.0.0`
- 截图 `docs/evidence/installed/dw5-evergreen158.png`：真实 LinkBots 窗口，Bots 面板/团队/插件正常。

### 4.2 强制 Fixed 109 回退（Win7 等价路径）
- 以 `LINKBOTS_WIN7_WEBVIEW2_FORCE_FIXED=1` 启动：
  - `webview2.log`：`Fixed 109.0.1518.78 (d:\Users\...\AppData\Local\WebView2\109.0.1518.78)`
  - UA：`Edg/109.0.1518.78`
  - 截图 `docs/evidence/installed/dw5-fixed109-fallback.png`：界面正常。
- **验证口径说明（审查反馈 #6）**：这一轮是在本机已装有 Fixed 109（`%LOCALAPPDATA%\WebView2\109.0.1518.78`）的机器上取的，覆盖的是「有 Fixed 可回退」的情况；「安装时跳过随包 Fixed + Evergreen 也失败」的组合当时未单独走查。该组合现在走的是明确错误提示（见 §2 与 README），不是白屏/静默失败。
- Win7 本身：`IsPreWindows8()` 分支与强制开关走同一条 Fixed 路径，单测已锁定；本机无 Win7 虚机（镜像下载问题见 README「验证范围」），故 Win7 实机验证仍标注为待补。

## 5. 兼容性说明

- Evergreen 会随系统更新变动内核版本；为 Chromium 109 写的 polyfill / CSS 降级在新内核里自动跳过或仍兼容（`inject/css-fallback.js` 检测新内核后跳过），本次 158 下界面正常。
- Fixed 109 的安装与回退包保持不变：`WebView2-Fixed-109.0.1518.78-Setup.exe` 继续随发布目录分发。
