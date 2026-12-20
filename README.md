# LinkBots-win7

LinkBots 的 Windows 7 轻量桌面壳：一个 .NET Framework 4.5 的 WinForms 程序（C# 6 / VS2015 语法），用随包分发的 **WebView2 Fixed Version 109.0.1518.78** 显示 DSH 自带的 Web 界面，运行时内置 **dsh-win7 的 DSH 0.3.0-rc.3 Win7 补丁版内核**（不再需要 Electron）。

- 调研报告（方案取舍、Chromium 109 在 Win7 上的兼容性实测）：[docs/win7-lightweight-shell-research.md](docs/win7-lightweight-shell-research.md)
- 适配的 DSH：`@deepseek-ai/dsh` **0.3.0-rc.3**，来自 dsh-win7 的 `dsh-v0.3.0-rc.3-win7.1` 安装包
- 目标框架：**.NET Framework 4.5（net45）**，源码保持 **C# 6**（Visual Studio 2015 可编译）
- 浏览器内核：**WebView2 Fixed Version 109.0.1518.78**（随包，不依赖系统的 WebView2 Evergreen）

## 系统要求与前置条件

- **Windows 7 SP1 x64**（32 位、无 SP1 不支持）。
- **.NET Framework 4.5 或更高**（4.5.1 / 4.6.1 / 4.7.x / 4.8 均可）。.NET Framework 4.x 向后兼容：**目标机已装 4.5 或更高版本（如 4.6.1、4.8）就直接运行，不再额外安装 4.5**。
  - **Windows 7 SP1 不自带 .NET Framework 4.5**：系统自带的是 .NET Framework 3.5.1，4.5 需要单独安装。
  - 安装包会检测注册表 `HKLM\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full` 的 `Release`（4.5 为 `378389`；4.5.1 为 378758/378675，4.6.1/4.7.x/4.8 更高）：**`Release >= 378389` 就跳过安装**，缺失或低于 4.5 时才自动静默运行随包附带的离线安装器 `NDP451-KB2858728-x86-x64-AllOS-ENU.exe /q /norestart`。
  - 随包的是官方 **.NET Framework 4.5.1 离线安装器**（KB2858728，安装后 `Release = 378758`，属于 4.5 家族、满足 `>= 378389`）：Microsoft Download Center 上纯 4.5 只提供 982 KB 的 web 引导器（`dotNetFx45_Full_setup.exe`，需要联网），不再提供离线包；4.5 家族可离线分发的官方包就是 4.5.1（KB2858728）与 4.5.2（KB2901907）。KB2888049 是 Windows 7 的一个更新，不是 .NET Framework 安装器。
  - 安装 .NET Framework 4.5.1 需要**管理员权限**；静默安装时请在管理员（提升权限）命令行里运行安装包。若安装器返回需要重启（3010/1641），安装包会记下并在静默模式返回 3010、交互模式提示重启。
- dsh-win7 运行时需要的系统更新与运行库（与 dsh-win7 相同，按顺序安装，装完按提示重启）：
  1. `KB2533623`（或替代它的 `KB3063858`）：提供 `AddDllDirectory` 等函数，Python 与 Office 转换需要。
  2. `KB4474419`（SHA-2 更新 v3）：更新后的 `advapi32` 提供 `EventSetInformation`，自带 `node.exe` 启动需要。
  3. `VC++ 2015–2022 x64 运行库 14.44.35211`（`vc_redist.x64.exe`）：带 UCRT（KB2999226）；不要用只支持 Win10/11 的新版 `vc14` 链接。
  4. 可选 `KB2670838`（平台更新）：真机 GPU 加速需要（虚拟机里没有作用）。
- 磁盘空间：程序约 1.7 GB（解压后）；首次启动会在安装根目录下建 `data\`（DSH home）。
- **不需要**单独安装 WebView2 Runtime：固定版 109.0.1518.78 已在 `app\WebView2\` 内，壳通过 `CoreWebView2Environment.CreateAsync(browserExecutableFolder, …)` 显式加载，用户数据在 `%APPDATA%\LinkBots-win7\WebView2\`。

## 安装 / 卸载

```
LinkBots-win7-Setup.exe                ; 交互安装（默认 %LOCALAPPDATA%\LinkBots-win7）
LinkBots-win7-Setup.exe /S             ; 静默安装
LinkBots-win7-Setup.exe /S /D=C:\Programs\LinkBots-win7
"%LOCALAPPDATA%\LinkBots-win7\app\uninstall.exe" /S   ; 静默卸载
```

- 默认按当前用户安装到 `%LOCALAPPDATA%\LinkBots-win7`，布局：
  - `app\`：`LinkBots-win7.exe`、`runtime\`、`WebView2\`、`factory\`、`officecli\`、`boot\`、`uninstall.exe`
  - `data\`：DSH home（profile `linkbot`、技能、工作区、会话与凭据）
- 安装包按当前用户注册卸载项（`HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\LinkBots-win7`），并在开始菜单和桌面创建 `LinkBots-win7.lnk`。
- **安装和卸载都支持 `/S` 静默**：静默模式下不弹任何对话框（失败通过退出码与 `DetailPrint` 反映，交互模式才弹 MessageBox）。卸载会先结束正在运行的壳及其 `node.exe` / `msedgewebview2.exe` / `dsh-cua-windows.exe` / `dsoffice.exe` 子进程，再删除安装目录、`%APPDATA%\LinkBots-win7`、快捷方式和注册表项。卸载不会移除 .NET Framework 4.5。
- 安装包里没有 `.pdb`。

## 壳做了什么

- **启动页**：与 Electron 版 LinkBots 相同的 `boot\boot.html`（LB 图标、标题、进度条、失败块；通过虚拟域名 `https://linkbotwin7.boot/` 提供），旁边带窗口控制按钮。
- **无边框窗口**：`FormBorderStyle.None` + 1px 边框（`WindowBorder`），页面上注入 40px 标题栏拖拽带与最小化/最大化/关闭按钮（消息由 `webMessage` 回传 `MainForm`）。
- **DSH Host**：启动 `runtime\node.exe runtime\dsh-runtime\node_modules\@deepseek-ai\dsh\lib\bin.js --profile linkbot --port <p> --no-open`，从 stdout 读带 token 的 URL，回环地址之外不导航；日志写入 `%APPDATA%\LinkBots-win7\logs\host.log`（token 已脱敏）。
  - 启动时清理父进程残留的 `DSH_*` / `LINKBOT_*` 环境变量，设置 `DSH_HOME`（安装根目录的 `data\`）、`DSH_PRIMARY_RUNTIME`（`runtime\primary-runtime`）、`OFFICECLI_BIN`；Win7 上把 `runtime\pwsh` 加进 `PATH`。
  - 端口保存在 `%APPDATA%\LinkBots-win7\host-port.json`（同一端口保持同一 origin 存储）。
  - 首次启动自动创建 `linkbot` profile，并把 `app\factory\plugins`（`@kadaliao/dsh-bots`、`dsh-screenshot`、`dsh-weknora-library`、`dshmarket`、依赖）与 `app\factory\skills` 写入 profile / `data\skills`；已有 DSH home 不覆盖已有文件，并会把 profile 里还没有的出厂 bundle 追加进 `package.json`（`ProfileBootstrap.MergeBundles`），老 profile 升级后也能加载后来新增的出厂插件（如 `dsh-weknora-library`）。
- **Chromium 109 兼容注入**（`AddScriptToExecuteOnDocumentCreatedAsync`，脚本在 `src\LinkBots-win7\inject\*.js`）：
  - **必需的 JS polyfill**（`inject/polyfill.js`）：`Promise.withResolvers`（Chrome 119+）、`AbortSignal.any`（Chrome 116+）——DSH 0.3.0-rc.3 的浏览器端 bundle 依赖它们，不注入会卡在「加载中…」；以及 `Promise.try`、`AbortSignal.timeout`、`Array.prototype.toReversed/toSorted/toSpliced/with`、`Object.groupBy`（按规范返回 null 原型对象，`__proto__`/`toString` 作为自有键）、`Map.groupBy`、`Array.fromAsync`、`URL.canParse`、`String.prototype.isWellFormed/toWellFormed`、`ArrayBuffer.prototype.transfer/transferToFixedLength`；
  - **CSS 降级**（`inject/css-fallback.js`）：Chromium 109 不认识 `color-mix()`（Chrome 111+）和 `light-dark()`（Chrome 123+），整条声明会被丢弃。DSH 0.3.0-rc.3 与其插件里有 123 处 `color-mix()`、11 处 `light-dark()`（标签/徽章底色、卡片色、文档选区色、hover 底色、按钮底色、代码高亮等）。该脚本在页面加载时扫描 `<style>` 块与同源样式表，展开 `var()` 链（含 `body` 上的 `--dsw-alias-*` 令牌）后把颜色混合成 109 认识的 `rgba()`，主题切换时重算；在新内核里自动跳过；
  - **dsh-bots 0.27.3 补丁**（`scripts/patch-dsh-bots-client.mjs`，构建时打进 `app\factory\plugins\@kadaliao\dsh-bots\client.js`）：插件的头像渐变、状态点边框和 `tint()` 用的是内联 `color-mix()` 字符串，运行时改不了已丢失的内联样式，所以改成在 JS 里算好的 rgb/rgba；
  - `window.dshDesktop = {}`（桌面壳标记，去掉 Web 欢迎引导）、隐藏侧栏菜单里的 DeepSeek 登录/反馈入口、无边框窗口标题栏、启动页桥接。
- **快捷键**：`Ctrl+Shift+F5` 重启 DSH Host，`Ctrl+Shift+D` 打开数据目录，`Ctrl+Shift+L` 打开日志目录，`Ctrl+R` 刷新，`F12` 开发者工具，`Ctrl+0/+/-` 缩放，`F11` 全屏，`Ctrl+Q` 退出。
- **单实例**：`Local\LinkBots-win7` 互斥量，第二次启动把已有窗口带到前台。

## 随包的 dsh-win7 补丁运行时

运行时全部来自 dsh-win7 的 0.3.0-rc.3 Win7 构建（不是官方未打补丁的版本），`scripts\verify-runtime.ps1` 会逐项校验：

| 位置 | 内容 |
|---|---|
| `app\runtime\node.exe` | Node **24.22.3** 源码 + `win7-fixes/node/v24.22.3` 的 7 个补丁编译的 Win7 版 node |
| `app\runtime\dsh-runtime\` | DSH **0.3.0-rc.3** 运行时（asar 里的 dsh 树 + 解包的原生模块） |
| ↳ `node_modules\@img\sharp-win32-x64\lib\` | `dshw7.dll`、替换后的 `libvips-42.dll`（`WaitOnAddress`/`ProcessPrng` 兼容层） |
| ↳ `node_modules\@deepseek-ai\libreoffice-kit-win32-x64\bin\` | `dshlo.dll`、替换后的 `dsoffice.exe`；`libreoffice-kit\lib\{index,cli}.js` |
| ↳ `node_modules\sherpa-onnx-win-x64\` | `dsho.dll`、替换后的 `onnxruntime.dll` |
| ↳ `node_modules\@dsh-win7\pty-winpty\` | winpty 终端（代替 Win10+ 的 ConPTY） |
| ↳ `node_modules\@vscode\ripgrep-win32-x64\bin\rg.exe` | 用 Win7 目标编译的 ripgrep 15.0.0 |
| `app\runtime\primary-runtime\` | 自带 Python（PythonVista 3.12.14）+ 依赖；其中 PyMuPDF 的 `dshmu.dll`、cryptography 的 `dshw7.dll`、onnxruntime 的 `dsho.dll` 是 Win7 补丁版 wheel |
| `app\runtime\pwsh\` | PowerShell 7.2.24（Win7 自带 2.0 在沙箱里不可用） |
| `app\factory\` | LinkBots 的出厂插件（`@kadaliao/dsh-bots`、`dsh-screenshot`、`dsh-weknora-library`、`dshmarket` 等）与技能 |
| `app\officecli\` | officecli 工具（`OFFICECLI_BIN` 指向 `runtime\officecli.exe`） |
| `app\WebView2\` | WebView2 Fixed Version **109.0.1518.78**（`msedgewebview2.exe` 文件版本即此值） |

## 构建

需要：.NET SDK（能构建 net45，本机 Development Pack / 4.5 引用程序集）、Node.js、7za、NSIS 3（`makensis.exe`）。

```powershell
# 1) 编译壳（net45 / C# 6）-> dist\app
powershell -ExecutionPolicy Bypass -File scripts\build.ps1

# 2) 组装 app 树 -> dist\stage\app（并调用 verify-runtime.ps1 校验补丁运行时）
powershell -ExecutionPolicy Bypass -File scripts\build-runtime.ps1 `
  -DshWin7AppDir <解开的 dsh-win7 0.3.0-rc.3 安装包：asar\dsh + app\resources\app.asar.unpacked\dsh + runtime\primary-runtime + runtime\pwsh + runtime\primary-runtime\dependencies\node\bin\node.exe> `
  -WebView2Dir <解压的 WebView2 Fixed Version 109.0.1518.78 目录（含 msedgewebview2.exe）> `
  -FactorySourceDir <LinkBotsCs 安装目录的 app（含 factory\ 与 officecli\）> `
  -WeKnoraSourceDir <dsh-weknora-library 源码/包目录（复制其发布文件，排除 .git/.worktrees/node_modules）> `
  -DshWin7Out <dsh-win7 仓库的 out 目录（含 win7-runtime-overlay 与 win7-python-wheels）>

# 3) 打安装包 -> dist\LinkBots-win7-Setup.exe（含 .NET Framework 4.5 离线安装器）
powershell -ExecutionPolicy Bypass -File scripts\build-installer.ps1 `
  -NdpExe dist\deps\NDP451-KB2858728-x86-x64-AllOS-ENU.exe

# 4) 测试
powershell -ExecutionPolicy Bypass -File scripts\test.ps1
```

- .NET Framework 4.5.1 离线安装器官方地址（Microsoft Download Center id=40779）：
  `https://download.microsoft.com/download/1/6/7/167f0d79-9317-48ae-aedb-17120579f8e2/NDP451-KB2858728-x86-x64-AllOS-ENU.exe`
  （70,087,104 B，SHA-256 `5ded8628ce233a5afa8e0efc19ad34690f05e9bb492f2ed0413508546af890fe`），放 `dist\deps\` 即可。
- WebView2 Fixed 109 来自 NuGet `WebView2.Runtime.X64` 109.0.1518.78（第三方重打包的微软 Fixed Version 运行时）。
- `scripts\verify-runtime.ps1` 也可单独运行：`-AppDir dist\stage\app -DshWin7Out <dsh-win7 out>`。

## 测试

- `tests\LinkBots-win7.Tests`：net45 / C# 6 的离线测试执行器（不用测试框架包），覆盖 `DshOutput`、`HostPort`、`ShellPaths`、`DshHost.BuildArguments`、`ProfileBootstrap`、`FactorySeed`、`PageInjection` 内容、`WindowBorder`、`BootPage`、`TaskTimeout`、`AppIcon`。
- `tests\inject.test.mjs`：在去掉这些 API 的独立 VM realm 里运行 `inject\polyfill.js`，验证 `Promise.withResolvers`、`AbortSignal.any`、数组/分组/字符串/ArrayBuffer 等 polyfill 行为，以及 `desktop-marker.js`。
- `scripts\test.ps1` 一次跑完以上全部并对 `inject\*.js` 做 `node --check`。

## 已知限制

- **WebView2 Fixed 109 / Chromium 109 已停更**（2023-02 之后无安全更新），.NET Framework 4.5 也已于 2016 年停止支持。壳只加载本机回环地址上的 DSH 页面，外部链接交给系统默认浏览器，但仍不要把该内嵌浏览器当作浏览不可信网站的安全浏览器。
- 以后 DSH 前端若再使用 109 之后的新 Web API，需要继续在 `inject\polyfill.js` 里补，或改用 Electron 版。
- 固定版运行时不会自动更新，需随安装包升级。
- Win7 虚拟机没有 GPU 加速（未装 `KB2670838` 或没有 3D 驱动时界面走软件渲染）；功能不受影响。
- 自带 Python 的二进制包（cryptography、onnxruntime、PyMuPDF）是 Win7 适配过的 wheel，不要用 pip 升级它们。
- 0.3.0-rc.3 的 dsh-win7 安装包带有「电脑操作」所需的 `.NET Framework 4.8`（可选功能，本壳自己的目标框架是 4.5；需要电脑操作时再装 4.8）。

## Win7 / Win10 / Win11 与单一版本

- **一套代码、一个安装包同时覆盖 Win7 SP1 x64 / Win10 / Win11**：
  - 壳目标框架是 .NET Framework 4.5，.NET Framework 4.x 向后兼容；Win10/Win11 自带 4.8（`Release` 远大于 4.5 的 `378389`），安装器检测到 4.5+ 会**跳过 .NET 前置安装**，不需要再装 4.5/4.5.1。
  - 浏览器内核是随包的 WebView2 Fixed Version 109.0.1518.78，壳用 `CoreWebView2Environment.CreateAsync(browserExecutableFolder, ...)` 显式加载；它不依赖系统的 WebView2 Evergreen，在 Win10/Win11 上同样能作为固定内核加载（在 Windows 11 22631 上已实测）。
  - DSH 0.3.0-rc.3 的 Win7 补丁运行时（Win7 版 node.exe、兼容层 DLL、winpty、补丁 Python wheel、pwsh 7.2.24）在 Win10/Win11 上照常运行（补丁只扩展 Win7 上缺的 API，不替换新系统已有的系统 DLL）。
- **验证范围**：Windows 11 22631 真机已用本安装包装到 `D:\LinkBots-win7` 并实测界面/插件（见 `docs/evidence/installed/`）；Windows 10 真机未单独验证（按用户决定以 Win11 实测为准，Win10 与 Win11 同属 .NET 4.8 + WebView2 的受支持平台）；**Windows 7 SP1 x64 虚机验证尚未完成**：Win7 SP1 镜像从可达的 IPFS 网关（ipfs.forma.art）下载到 2,043.9 MB / 3,262.2 MB 时被网关限速中断、断点续传拿不到后续数据，因此「.NET 4.5 前置缺失时静默安装、壳在 Win7 上启动」这一项还**没有**实机/虚机证据，待拿到完整镜像后补做；不要把它当作已验证。
- **建议取代 LinkBotsCs**：用 `LinkBots-win7` 作为唯一维护版本，不再分别维护 LinkBotsCs（net8.0-windows，Win10+）与 LinkBots-win7（net45，Win7+）两套壳。迁移影响：
  - 安装位置：LinkBotsCs 默认按用户装到 `D:\LinkBots-cs`（`app\` + `data\`），LinkBots-win7 默认 `%LOCALAPPDATA%\LinkBots-win7`，也可 `/D=D:\LinkBots-win7`；同样按用户注册卸载项、开始菜单/桌面快捷方式。
  - 数据目录：两边 DSH home 都是安装根目录下的 `data\`（DSH home / profile 名同为 `linkbot`）。旧 LinkBotsCs 的 `data\` 可直接复制/移动到新安装根（或用 `LINKBOTS_WIN7_DSH_HOME` 指向旧目录）继续用；注意 DSH 内核从 LinkBotsCs 的 0.2.2-rc.5 升级到 0.3.0-rc.3，旧 profile 里 `dsh-weknora-library` 等出厂 bundle 会由 `ProfileBootstrap.MergeBundles` 自动补齐，第三方插件需按 0.3.0-rc.3 兼容性逐个确认（见下节）。
  - 包体：LinkBots-win7 安装包约 558 MB（含 WebView2 Fixed 109、约 1.7 GB 解压后的补丁运行时、.NET 4.5.1 离线安装器），LinkBotsCs 约 67 MB（复用系统 Evergreen WebView2 与裁剪后的 0.2.2-rc.5 运行时）。
  - 功能差异：LinkBots-win7 当前没有 LinkBotsCs 的「数据迁移向导 / 自动检查更新」等壳层功能，也没有系统 Evergreen WebView2 的自动更新（固定 109）；LinkBotsCs 的出厂插件（含 weknora）已全部带过来。

## 出厂插件兼容性（DSH 0.3.0-rc.3 + WebView2 109）

| 插件 | 版本 | 兼容性 | 说明 |
|---|---|---|---|
| `@kadaliao/dsh-bots` | 0.27.3 | 兼容 | 侧栏 Bots 面板、团队模板、项目/需求/任务/连接器、用量、团队记忆/模板都正常渲染与显示。 |
| `dsh-screenshot` | 2.1.4 | 兼容 | 已加载无报错，聊天输入区截图入口在（需在会话里实际点击截图才算完整验证）。 |
| `dsh-weknora-library` | 0.1.0 | 兼容 | 侧栏「资料库」入口和资料库面板（最近/我的资料/团队资料/新建知识库）正常渲染；数据依赖 `WEKNORA_BASE_URL` / `WEKNORA_API_KEY` / `WEKNORA_TENANT_ID`（不设时默认 `http://localhost:8080/api/v1`），本机未部署 WeKnora 时列表为空/加载中，属预期。 |
| `dshmarket` | 1.88.3 | 兼容 | 「插件」页和「插件市场」页正常加载，社区目录（16.6k 条）能拉取。 |
| `@deepseek-ai/dsh-experimental-forge-bundle` | 内置 | 兼容 | 实验性插件列表（语音输入、自动授权审查、变更请求与工作树等）正常显示。 |
| `officecli` | 随包 | 兼容（加载） | `OFFICECLI_BIN` 指向随包 `officecli\runtime\officecli.exe`，技能已复制到 `data\skills`；未在本轮实际跑文档转换。 |
| 技能：`editorial-diagram-system`、`grilling`、`pele-diagram`、`skill-creator`、`skillhub-cli`、`svg-to-visio`、`officecli` | — | 已就位 | 随包复制到 `data\skills`，由 DSH 技能机制加载。 |

未发现不兼容的出厂插件；未列入出厂清单的第三方插件（例如 `dsh-plugins-dev` 里的其它插件）未做批量验证，安装前需按各自对 0.3.0-rc.3 的兼容性确认。

## Chromium 109 兼容盘点与降级（`scripts/check-chromium109.mjs`）

`verify-runtime.ps1` 每次都会扫描随包的 98 个浏览器端 bundle（DSH 各 `dsh-client-*`/`dsh-experimental-client-*` 的 `lib/client.js` + 出厂插件的 client bundle，跳过语法高亮语法文件这类非页面 CSS 数据），盘点 109 之后才有的 CSS/JS 特性并核对补救措施是否到位：

| 特性（出现次数） | 109 上的影响 | 处理 |
|---|---|---|
| `color-mix()`（123）、`light-dark()`（11） | 整条声明丢弃：标签/徽章底色、卡片色、选区色、hover/按钮底色等变透明或回到默认色 | `inject/css-fallback.js` 运行时重写（解析 `var()` 链后预混成 `rgba()`，主题切换重算）；dsh-bots 的内联颜色由 `patch-dsh-bots-client.mjs` 在 JS 里算 |
| `Promise.withResolvers`（17）、`AbortSignal.any`（19）、`.toSorted`/`.toReversed`（14）、`URL.canParse`（8）、`.toWellFormed`（1）、`AbortSignal.timeout`（4） | 调用即 `TypeError`，页面可能卡在加载 | `inject/polyfill.js` 已覆盖（37 项 Node 测试） |
| `scrollbar-width/color`（32）、`subgrid`（5）、`animation-timeline`（7）、`@starting-style`（3）、`anchor-name`/`position-anchor`（16）、`popover`（13） | 仅样式降级或浏览器忽略；DSH 菜单有 JS 定位兜底（实测「更多」菜单在 109 上位置正确） | 无需补丁；盘点报告标为 safe |
| `@container`（51）、`:has()`（208） | Chrome 105 已支持 | 无需处理 |

`node scripts/check-chromium109.mjs <appDir>` 可单独运行；验证不通过（例如 dsh-bots 补丁丢了、polyfill 少覆盖某个 API、exe 没嵌入 `css-fallback.js`）时 verify-runtime 会失败。

## 实测记录

- Windows 11 22631 真机：`LinkBots-win7-Setup.exe /S /D=D:\LinkBots-win7` 退出码 0（78 秒，30,182 文件 / 1.7 GB），快捷方式与卸载注册项创建；启动后 WebView2 109（UA `Edg/109.0.1518.78`）加载 DSH `0.3.0-rc.3-ea9a6d4`，polyfill（`Promise.withResolvers`、`AbortSignal.any` 等）生效；截图 `docs/evidence/installed/`。
- 渲染修复实测（同一台机器、同一安装）：头像修复前后截图 `installed-bots-avatar-fixed.png`；CSS 降级生效后 `getComputedStyle(document.body)` 的 `--dsw-alias-bg-document-selection` = `rgba(59, 130, 246, 0.4)`、`--dsw-alias-card-tile-fill` = `rgba(255, 255, 255, 0.5)`，页面无残留 `color-mix()` 样式块，浏览器控制台无 ERROR/EXCEPTION；菜单截图 `menu-probe.png`。
- Windows 7 SP1 x64 虚机：**待验证（未完成）**——原因见「Win7 / Win10 / Win11 与单一版本」一节的验证范围；待办是 .NET 4.5 前置缺失时静默安装随包 4.5.1 离线安装器、壳在 Win7 SP1 上启动并显示 109 界面。

## 目录结构

```
assets/            LinkBots.ico、LinkBots.svg
docs/              方案调研（Win7 轻量桌面壳）与实测证据截图
installer/         LinkBots-win7.nsi（NSIS 安装器）
lib/WebView2/      WebView2 SDK 1.0.1108.44（net45 程序集，离线引用）
scripts/           build.ps1、build-runtime.ps1、build-installer.ps1、verify-runtime.ps1、test.ps1
src/LinkBots-win7/ 壳源码（net45 / C# 6），inject/*.js 为注入页面的脚本
tests/             C# 测试执行器 + 注入脚本 Node 测试
```
