# DW-4 LinkBots-win7 验证记录：Windows 11 22631 真机（安装 / 界面 / 插件）

> 日期：2026-12-20 · 机器：本机 Windows 11 22631 x64（已装 .NET Framework 4.8，Release 533320 ≥ 378389）· 当前安装包：`dist\LinkBots-win7-Setup.exe`（321,387,930 B，sha256 `94030b2756ab10312c03f5289450d1a7c985f3a98c6b0d7f607a032bc1c0c2fb`）；同目录发布文件：`NDP451-KB2858728-x86-x64-AllOS-ENU.exe`（70,087,104 B，sha256 `5ded8628ce233a5afa8e0efc19ad34690f05e9bb492f2ed0413508546af890fe`）、`WebView2-Fixed-109.0.1518.78-Setup.exe`（149,633,991 B，sha256 `d297f5591544f14b3c930ac5f8587fecd1537905d5ea827371d1b0e0a0474775`）

## 1. 测试与校验

| 检查 | 命令 | 结果 |
|---|---|---|
| C# 单测（net45 / C# 6） | `powershell -ExecutionPolicy Bypass -File scripts\test.ps1` | 131 passed, 0 failed |
| 注入脚本 Node 测试 | 同上（`tests\inject.test.mjs`） | 51 passed, 0 failed；`node --check` 全部通过 |
| 安装器出厂内容测试 | 同上（`tests\factory-seed.test.mjs`） | 18 passed, 0 failed（record 校验 / legacy 升级 / manifest 合并保留用户改动） |
| 运行时完整性 | `scripts\verify-runtime.ps1 -AppDir dist\stage\app` 与 `-AppDir D:\LinkBots-win7\app` | 各 54 passed, 0 failed（DSH 0.3.0-rc.3、node v24.22.3、WebView2 109.0.1518.78、overlay 与补丁 Python wheel 与 dsh-win7 安装包载荷逐字节一致、dsh-bots origin/main `d7275b2` 含 #141 修复、factory manifest 783/783 (plugins 578 + skills 202 + profile 3)、唯一 node.exe 在 `runtime\primary-runtime\dependencies\node\bin\node.exe`、无 `runtime\node.exe`、`LinkBots.exe`（无旧 `LinkBots-win7.exe`）、`answer-me-with-html` 6 文件 + `am.mjs --version` = 0.6.5、无 .pdb） |
| 目标框架 | `dist\app\LinkBots.exe.config` | `supportedRuntime version="v4.0" sku=".NETFramework,Version=v4.5"` |
| .NET 前置逻辑 | `installer\LinkBots-win7.nsi` | 读 `HKLM\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full` 的 Release，`< 378389` 才运行 `NDP451-KB2858728-x86-x64-AllOS-ENU.exe /q /norestart`；本机 533320 跳过（无 .NET 安装动作） |
| 卸载子进程清理 | `installer\LinkBots-win7.nsi` | Win7 兼容：优先随包 pwsh 7，回退 Windows PowerShell 时用 `Get-WmiObject`（PS 2.0 可用）；安装目录经环境变量传入、不拼进脚本（已按小静复审意见修正） |

## 2. 静默安装

```
LinkBots-win7-Setup.exe /S /D=D:\LinkBots-win7
```

- 退出码 **0**，本轮升级安装 76.9 s（故意移走共享 WebView2，验证主安装包会静默调用 `WebView2-Fixed-109.0.1518.78-Setup.exe /S /D=...`；含 WebView2 安装）；无窗口/弹窗。此前共享 WebView2 已存在时一轮安装为 52 s。
- 单独验证 WebView2 安装包（目标路径含空格）：`WebView2-Fixed-109.0.1518.78-Setup.exe /S /D=E:\dsbot-work\LinkBots-win7\tmp\wv2 test` 退出码 0、14.2 s、170 个文件 / 465,105,244 B、`msedgewebview2.exe` 版本 109.0.1518.78；对已安装目录重跑 1 s、退出码 0；临时目录已清理。主安装包在共享目录缺失时重建了 `%LOCALAPPDATA%\WebView2\109.0.1518.78`（170 文件，版本 109.0.1518.78）。
- 结果：`D:\LinkBots-win7\app`（30,022 个文件，1,242,061,180 B / 1,184.5 MB）+ `D:\LinkBots-win7\data`（801 文件，17,356,848 B，含出厂 plugins/skills 与 `.factory-manifest.json`/`.factory-seed.json`）；无 `.pdb`。
- 布局：`D:\LinkBots-win7\app\runtime` 只有 `dsh-runtime\`、`primary-runtime\`、`pwsh\`；旧的重复 `runtime\node.exe` 已由升级安装删除，唯一 node 在 `runtime\primary-runtime\dependencies\node\bin\node.exe`（93,710,848 B，sha256 `5fb836bb4a8b09779a8d17ac529d256328ba1918ff00f00c6e28fe143a005d39`）。`officecli.cmd` 也指向该 node。
- 升级保留数据：安装前备份 `data` 到 `D:\LinkBots-win7-backup-20261220-184208`；升级前后 794 个数据文件全部存在、无新增/删除，仅 3 个出厂元数据文件更新（`dsh-bots-build.json`、`.factory-manifest.json`、`.factory-seed.json`）；旧 manifest sha256 `78ebc324…` → 新 `a382faec…`。
- 快捷方式：`D:\Users\bobowsh\Desktop\LinkBots-win7.lnk`、`D:\Users\bobowsh\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\LinkBots-win7.lnk`。
- 注册表：`HKCU\Software\LinkBots-win7\InstallDir = D:\LinkBots-win7`；`HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\LinkBots-win7` 的 `UninstallString` / `QuietUninstallString` 为 `"D:\LinkBots-win7\app\uninstall.exe" /S`。

## 3. 启动与界面

- 启动 `D:\LinkBots-win7\app\LinkBots.exe`（旧 `LinkBots-win7.exe` 已由升级安装删除）；Host 输出 `dsh web: http://127.0.0.1:17492/?token=<hidden>`（最终构建 19:09:00 的 `%APPDATA%\LinkBots-win7\logs\host.log`，token 已脱敏；此前 17:49:11 / 18:44:57 / 18:49:52 同一端口）。用唯一 node 路径执行 `node.exe --version` 得 `v24.22.3`；`officecli.cmd --version` 正常输出 `officecli version 0.2.121`。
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

## 4.1 Chromium 109 渲染问题修复（用户反馈：Bots 列表姓名左边头像渲染异常）

- 现象：Bots 列表里的头像是一个几乎看不见的浅色圆，白字「AT」发虚。
- 根因：dsh-bots 0.27.3 的 `client.js` 用 `linear-gradient(150deg, color-mix(in srgb, ${color} 82%, #fff) 0%, ${color} 48%, color-mix(in srgb, ${color} 80%, #000) 100%)` 生成头像背景；`color-mix()` 是 Chrome 111+ 的 CSS 函数，WebView2 Fixed 109 整条丢弃 `background`，头像透明；状态点边框、`tint()` 与 `dsh-bots` 的 `faint` 同样受影响。
- 修复：`scripts/patch-dsh-bots-client.mjs` 在构建时把 `tint()`/头像渐变/`faint` 改为 JS 算好的 rgb/rgba/颜色变量；修复后头像 inline style 为 `linear-gradient(150deg, rgb(148, 121, 255) 0%, rgb(124, 92, 255) 48%, rgb(99, 74, 204) 100%)`，截图 `docs/evidence/installed/installed-bots-avatar-fixed.png`。
- 同类问题盘点：`scripts/check-chromium109.mjs` 扫描随包 98 个浏览器端 bundle，发现 123 处 `color-mix()`、11 处 `light-dark()`（primitive 标签、forge 按钮、dshmarket 面板、主题令牌如 `--dsw-alias-bg-document-selection`/`--dsw-alias-card-tile-fill` 等）。新增 `inject/css-fallback.js` 在运行时重写 `<style>` 与同源样式表，展开 `var()` 链后预混成 `rgba()`（新内核自动跳过）；验证后 body 上 `--dsw-alias-bg-document-selection` = `rgba(59, 130, 246, 0.4)`、`--dsw-alias-card-tile-fill` = `rgba(255, 255, 255, 0.5)`，页面无残留 `color-mix()` 样式块，控制台无报错；截图见 `plugin-插件.png`、`plugin-插件市场.png`、`menu-probe.png`（DSH 菜单在 109 上定位正常）。
- 其它 109 之后特性：`Promise.withResolvers`/`AbortSignal.any` 等由 `inject/polyfill.js` 覆盖（inject 测试 37 项）；`scrollbar-width`/`subgrid`/`animation-timeline`/`@starting-style`/CSS anchor 定位在 109 仅降级或忽略（菜单有 JS 定位兜底，实测正常）；`@container`/`:has()` 109 已支持。
- `verify-runtime.ps1` 新增 chromium109 盘点检查、单 node 布局、exe 更名与出厂技能校验，现为 54 passed / 0 failed。

## 4.2 「导入 bot → 选择文件夹…」原生文件夹选择框（dsh-bots d7275b2 / #141）

- 根因：新壳没有 Electron preload 提供的 `window.__DSH_DIRECTORY_PICKER__` 桥，dsh-bots 的 `LegacyImportModal` 只能走 Web 选择器并报红字「这里打不开文件夹选择框，请直接输入或粘贴路径。」；另外旧包里 dsh-bots 是旧版本，`LegacyImportModal` 没收到 `env`。
- 修复：
  1. 打包时若 `dsh-bots` 最新 `origin/main`（`d7275b2`，v0.27.3）更新则重新打包，把 commit sha 写进 `@kadaliao/dsh-bots/dsh-bots-build.json`；`verify-runtime.ps1` 校验 commit 等于 `origin/main` 且 client.js 含 `env.pickDirectory`/`#141` 关键代码，旧了直接失败。本次构建 `fetched=false`（git fetch 超时，沿用本地 `origin/main`，已用 GitHub API 核对远端 main 就是 `d7275b26b8…`）。
  2. 壳新增 `src/LinkBots-win7/inject/directory-picker.js`：定义 `window.__DSH_DIRECTORY_PICKER__.pick()`，通过 `chrome.webview.postMessage` 请求主进程 `MainForm.PickDirectory` 弹原生 `FolderBrowserDialog`，结果用 `postMessage` 回传。
- 真机验证（安装到 `D:\LinkBots-win7`）：启动 → Bots → 「新建 Bot」→「导入 bot」→ 点「选择文件夹…」，弹出系统「浏览文件夹」对话框（标题「浏览文件夹」、内含「选择文件夹」与目录树），页面无红色报错；截图 `docs/evidence/installed/import-folder-dialog.png`（用 `tmp/find-dialog.ps1` 枚举 `#32770` 对话框并用 `PrintWindow` 截取，再发 `WM_CLOSE` 关闭）。

## 4.3 启动自动进入 Bots 并折叠左侧边栏

- 壳新增 `src/LinkBots-win7/inject/bots-startup.js`（逻辑同 LinkBotsCs）：页面加载后若 1.5 s 宽限期内没有面板，则点击侧栏 Bots 入口；确认 Bots 面板已显示且左侧栏未折叠时，点击折叠按钮（`收起…侧边栏` / `Toggle left sidebar`）；用户已有点击/按键则不干预。用户手动操作后不再触发（`pointerdown`/`keydown` 一次性取消）。
- 真机验证（同一安装）：启动后自动显示 Bots 面板，左侧 DSH 导航栏折叠为图标栏（顶部仅留面板切换与新建图标），截图 `docs/evidence/installed/installed-startup-bots-folded.png`；Node 行为测试见 `tests\inject.test.mjs`。

## 4.4 Bots 列表姓名左侧头像渲染异常

- 已按 4.1 修复并用真机截图复核：`docs/evidence/installed/installed-bots-avatar-fixed.png` 中 Atlas 头像为紫色渐变圆形、白字「AT」清晰，状态点边框正常。

## 5. 出厂内容安装时解压（factory.7z 方案）与安装耗时

- `scripts\build-factory-package.mjs` 把 `factory\plugins`（578 文件）、`factory\skills`（202 文件，含 answer-me-with-html 6 文件）和 `linkbot` profile 模板（`package.json` / `cordis.patch.yml` / `pnpm-workspace.yaml`）打成 `factory.7z`（3,498,200 B；原始 17,206,233 B / 783 文件，压缩率约 80%），并生成逐文件 SHA-256 的 `factory-manifest.json` 与 `seed-factory.mjs` 放进 `app\install\`；Setup 内嵌 `factory.7z`。
- 安装器：全新安装直接把 `factory.7z` 解压到 `<安装根>\data` 后运行 `seed-factory.mjs record`（校验 783 个文件并写 `data\.factory-manifest.json`、`data\.factory-seed.json`，本次 `verified=true`）；升级时先解到临时目录再 `seed-factory.mjs merge`：与新版相同跳过、仍是旧出厂文件的更新、**用户改过的文件和用户新增文件保留**、旧版被删的出厂文件仅在未改过时删除、profile 模板已存在则永不覆盖。`tests\factory-seed.test.mjs` 18 项覆盖。
- 启动时：`FactorySeed.Seeded` 看到 `data\.factory-manifest.json` 就跳过复制/解压（便携/开发模式无 manifest 时才首启复制一次并写 `.factory-seeded`）。
- 实测耗时（本机 SSD，3 次）：`7za x factory.7z` 到空目录 1,045 / 1,027 / 1,025 ms（783 文件）；改前启动复制 `FactorySeed.Copy` 393 / 455 / 444 ms（578+202 文件，旧版首启一次）。安装阶段多约 1 秒，启动阶段不再有此开销；安装包内 factory 体积从 15.86 MB 降到 3.16 MB。
- 整包安装耗时：改前 77.8 s；共享 WebView2 已存在时 52 s；本轮共享 WebView2 缺失、主安装包实际执行 WebView2 安装包时 76.9 s（含 WebView2 14 s 左右安装与 payload 解压）。静默卸载 21 s（此前构建），退出码 0。

## 5.1 运行时只保留一份 node.exe（外层 runtime\node.exe 已去掉）+ exe 更名 + answer-me-with-html 出厂技能

- 用户后续两项要求已合入本轮：
  1. **壳 exe 从 `LinkBots-win7.exe` 改回 `LinkBots.exe`**：csproj 的 `AssemblyName` 改为 `LinkBots`，`build.ps1` 发布前清空 `dist\app` 避免残留旧 exe；单实例逻辑仍用 `Local\LinkBots-win7` 互斥量，`BringExistingToFront` 按主模块完整路径匹配（不会误raise用户正在运行的 D:\LinkBots Electron 版）；卸载按安装目录路径匹配子进程，不用 `taskkill /IM LinkBots.exe` 以免误杀。升级安装删除旧的 `LinkBots-win7.exe` 与 `.config`，快捷方式/卸载项 DisplayIcon 指向新 exe。
  2. **把 `answer-me-with-html` 0.6.5 做成出厂技能**：6 个文件（`SKILL.md`、`scripts/am.mjs`、`references/{codebase,settings,video}.md`、`licenses/OFL-Bangers.txt`）固化在仓库 `factory-skills\answer-me-with-html`，`build-runtime.ps1` 构建时覆盖到 `app\factory\skills`，随 factory.7z 安装时解压到 `data\skills`。安装后在 `D:\LinkBots-win7\data\skills\answer-me-with-html` 用唯一 node 跑 `am.mjs --version` 输出 `0.6.5`；真机 Bots 面板显示「17 个技能」（原 16 个）。

- 壳 `ShellPaths.FindNodeExe` / `MainForm`、`officecli.cmd`、安装器 `seed-factory.mjs` 调用、`build-runtime.ps1` / `build-installer.ps1` / `verify-runtime.ps1` 都改用 `runtime\primary-runtime\dependencies\node\bin\node.exe`；`DSH_PRIMARY_RUNTIME` 仍指向 `runtime\primary-runtime`，DSH 的 workspace-dependencies 路径和复制行为保持原样（不打补丁）。
- 构建期与安装后 `verify-runtime` 各 54 项全部通过（含 `runtime\node.exe` 不存在、无旧 `LinkBots-win7.exe`、answer 技能 6 文件与版本）。
- 数据保留：升级安装前备份 `data` 到 `D:\LinkBots-win7-backup-20261220-190558`；升级后原有文件无删除，新增 6 个 answer 技能文件与 1 个运行时缓存（`cache\bots\push-key.pem`），其余变化为出厂元数据与会话/凭据等运行时数据。
- 真机截图：`docs\evidence\installed\final-build-bots.png`（2026-12-20 19:07，最终构建安装版启动后进入 Bots 面板，显示 17 个技能）。

## 6. 说明

- 资料库（weknora）的数据需要环境变量 `WEKNORA_BASE_URL` / `WEKNORA_API_KEY` / `WEKNORA_TENANT_ID` 指向可用的 WeKnora 服务；本机未部署，因此只验证了插件加载与界面渲染。
- `dsh-screenshot` 已加载且插件页无报错；聊天内实际截图按钮未在本轮点击验证。
- Windows 10 真机未单独验证（用户决定：Win11 能跑即可）；Windows 7 SP1 x64 虚机验证**尚未完成**（Win7 镜像下载被网关限速中断，见 README 的「验证范围」），`.NET 4.5 前置缺失时静默安装、壳在 Win7 上启动` 还没有证据。
