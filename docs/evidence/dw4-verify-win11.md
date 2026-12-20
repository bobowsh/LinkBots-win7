# DW-4 LinkBots-win7 验证记录：Windows 11 22631 真机（安装 / 界面 / 插件）

> 日期：2026-12-20 · 机器：本机 Windows 11 22631 x64（已装 .NET Framework 4.8，Release 533320 ≥ 378389）· 安装包：`dist\LinkBots-win7-Setup.exe`（557,785,734 B，sha256 `2a028075810c5dcf60954db0b3abf34b9a8deae808d6f8dec0cd0acf1c7c7246`）

## 1. 测试与校验

| 检查 | 命令 | 结果 |
|---|---|---|
| C# 单测（net45 / C# 6） | `powershell -ExecutionPolicy Bypass -File scripts\test.ps1` | 119 passed, 0 failed |
| 注入脚本 Node 测试 | 同上（`tests\inject.test.mjs`） | 25 passed, 0 failed；`node --check` 全部通过 |
| 运行时完整性 | `scripts\verify-runtime.ps1` | 42 passed, 0 failed（DSH 0.3.0-rc.3、node v24.22.3、WebView2 109.0.1518.78、win7 overlay 与补丁 Python wheel 与 dsh-win7 安装包载荷逐字节一致、无 .pdb） |
| 目标框架 | `dist\app\LinkBots-win7.exe.config` | `supportedRuntime version="v4.0" sku=".NETFramework,Version=v4.5"` |
| .NET 前置逻辑 | `installer\LinkBots-win7.nsi` | 读 `HKLM\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full` 的 Release，`< 378389` 才运行 `NDP451-KB2858728-x86-x64-AllOS-ENU.exe /q /norestart`；本机 533320 跳过（安装耗时 78 s，无 .NET 安装动作） |

## 2. 静默安装

```
LinkBots-win7-Setup.exe /S /D=D:\LinkBots-win7
```

- 退出码 **0**，耗时 77.8 s，无窗口/弹窗。
- 结果：`D:\LinkBots-win7\app`（30,182 个文件，约 1.7 GB）+ `D:\LinkBots-win7\data`；无 `.pdb`。
- 快捷方式：`D:\Users\bobowsh\Desktop\LinkBots-win7.lnk`、`D:\Users\bobowsh\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\LinkBots-win7.lnk`。
- 注册表：`HKCU\Software\LinkBots-win7\InstallDir = D:\LinkBots-win7`；`HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\LinkBots-win7` 的 `UninstallString` / `QuietUninstallString` 为 `"D:\LinkBots-win7\app\uninstall.exe" /S`。

## 3. 启动与界面

- 启动 `D:\LinkBots-win7\app\LinkBots-win7.exe`；Host 输出 `dsh web: http://127.0.0.1:61204/?token=<hidden>`（`%APPDATA%\LinkBots-win7\logs\host.log`，token 已脱敏）。
- 页面 UA：`Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/109.0.0.0 Safari/537.36 Edg/109.0.1518.78`（WebView2 Fixed 109）。
- 页面标题 `DSH 本地构建`，版本 `0.3.0-rc.3-ea9a6d4`；无 `重新连接中` / `加载中`（首次连接时有一条 `generation is still not ready` 警告，随后自动恢复）。
- 注入验证：`Promise.withResolvers`、`AbortSignal.any`、`String.prototype.isWellFormed` 均为 `function`；`window.dshDesktop` 为 `object`；标题栏按钮 `#linkbot-cs-caption` 存在，无边框窗口可拖拽/最小化/最大化/关闭。
- 新 DSH home 的 `data\profiles\linkbot\package.json` bundles：`@deepseek-ai/dsh-base`、`@deepseek-ai/dsh-web-app`、`@kadaliao/dsh-bots`、`dsh-screenshot`、`dsh-weknora-library`、`dshmarket`、`@deepseek-ai/dsh-experimental-forge-bundle`；`data\skills` 含 7 个出厂技能；profile `node_modules` 含全部出厂插件。

## 4. 出厂插件走查（截图在 `docs/evidence/installed/`）

| 入口 | 结果 | 证据 |
|---|---|---|
| Bots（`@kadaliao/dsh-bots` 0.27.3） | 正常：侧栏有 Bots，面板显示 Atlas、研发小队/一人公司/内容工作室/研究台模板与项目/需求/任务/连接器入口 | `plugin-Bots.png`、`installed-main-bots.png` |
| 资料库（`dsh-weknora-library` 0.1.0） | 正常：侧栏「资料库」入口存在，面板渲染「最近 / 我的资料 0 / 团队资料 0 / 新建知识库 / 0 条记录」；内容区因本机未部署 WeKnora（默认 `http://localhost:8080/api/v1`）显示加载中/空列表 | `plugin-资料库.png` |
| 插件（内置插件管理） | 正常：显示已安装/插件市场/内置插件配置（子智能体、网页搜索、Agent 循环、终端、实验性插件等） | `plugin-插件.png` |
| 插件市场（`dshmarket` 1.88.3） | 正常：显示 dsh-market v1.88.3、发现/主题/收藏/已安装、分类与社区目录（16.6k 条） | `plugin-插件市场.png` |
| forge bundle | 正常：实验性插件列表（语音输入、语音朗读、自动授权审查、变更请求与工作树、连接器等）可见 | `plugin-插件.png` |

浏览器控制台在页面加载完成后无 ERROR/EXCEPTION（仅首次连接的 `WARNING: [connection] generation is still not ready after 3000ms`，随后自动连接成功）。

## 5. 说明

- 资料库（weknora）的数据需要环境变量 `WEKNORA_BASE_URL` / `WEKNORA_API_KEY` / `WEKNORA_TENANT_ID` 指向可用的 WeKnora 服务；本机未部署，因此只验证了插件加载与界面渲染。
- `dsh-screenshot` 已加载且插件页无报错；聊天内实际截图按钮未在本轮点击验证。
- Windows 10 真机未单独验证（用户决定：Win11 能跑即可）；Win7 SP1 x64 虚机验证见 `dw4-verify-win7.md`。
