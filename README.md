# LinkBots-win7

LinkBots 的 Windows 7 轻量桌面壳：一个 .NET Framework 4.6.1 的 WinForms 程序（C# 6 / VS2015 语法），用随包分发的 **WebView2 Fixed Version 109.0.1518.78** 显示 DSH 自带的 Web 界面，运行时内置 **dsh-win7 的 DSH 0.3.0-rc.3 Win7 补丁版内核**（不再需要 Electron）。

- 调研报告（方案取舍、Chromium 109 在 Win7 上的兼容性实测）：[docs/win7-lightweight-shell-research.md](docs/win7-lightweight-shell-research.md)
- 适配的 DSH：`@deepseek-ai/dsh` **0.3.0-rc.3**，来自 dsh-win7 的 `dsh-v0.3.0-rc.3-win7.1` 安装包
- 目标框架：**.NET Framework 4.6.1（net461）**，源码保持 **C# 6**（Visual Studio 2015 可编译）
- 浏览器内核：**WebView2 Fixed Version 109.0.1518.78**（随包，不依赖系统的 WebView2 Evergreen）

## 系统要求与前置条件

- **Windows 7 SP1 x64**（32 位、无 SP1 不支持）。
- **.NET Framework 4.6.1 或更高**（4.7.x / 4.8 均可）。
  - **Windows 7 SP1 不自带 .NET Framework 4.6.1**：系统自带的是 .NET Framework 3.5.1，4.6.1 需要单独安装。
  - 安装包会检测注册表 `HKLM\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full` 的 `Release`（4.6.1 为 `394254`）：缺失或低于 4.6.1 时，自动静默运行随包附带的离线安装器 `NDP461-KB3102436-x86-x64-AllOS-ENU.exe /q /norestart`。
  - 安装 .NET Framework 4.6.1 需要**管理员权限**；静默安装时请在管理员（提升权限）命令行里运行安装包。若安装器返回需要重启（3010/1641），安装包会记下并在静默模式返回 3010、交互模式提示重启。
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
- **安装和卸载都支持 `/S` 静默**：静默模式下不弹任何对话框（失败通过退出码与 `DetailPrint` 反映，交互模式才弹 MessageBox）。卸载会先结束正在运行的壳及其 `node.exe` / `msedgewebview2.exe` / `dsh-cua-windows.exe` / `dsoffice.exe` 子进程，再删除安装目录、`%APPDATA%\LinkBots-win7`、快捷方式和注册表项。卸载不会移除 .NET Framework 4.6.1。
- 安装包里没有 `.pdb`。

## 壳做了什么

- **启动页**：与 Electron 版 LinkBots 相同的 `boot\boot.html`（LB 图标、标题、进度条、失败块；通过虚拟域名 `https://linkbotwin7.boot/` 提供），旁边带窗口控制按钮。
- **无边框窗口**：`FormBorderStyle.None` + 1px 边框（`WindowBorder`），页面上注入 40px 标题栏拖拽带与最小化/最大化/关闭按钮（消息由 `webMessage` 回传 `MainForm`）。
- **DSH Host**：启动 `runtime\node.exe runtime\dsh-runtime\node_modules\@deepseek-ai\dsh\lib\bin.js --profile linkbot --port <p> --no-open`，从 stdout 读带 token 的 URL，回环地址之外不导航；日志写入 `%APPDATA%\LinkBots-win7\logs\host.log`（token 已脱敏）。
  - 启动时清理父进程残留的 `DSH_*` / `LINKBOT_*` 环境变量，设置 `DSH_HOME`（安装根目录的 `data\`）、`DSH_PRIMARY_RUNTIME`（`runtime\primary-runtime`）、`OFFICECLI_BIN`；Win7 上把 `runtime\pwsh` 加进 `PATH`。
  - 端口保存在 `%APPDATA%\LinkBots-win7\host-port.json`（同一端口保持同一 origin 存储）。
  - 首次启动自动创建 `linkbot` profile，并把 `app\factory\plugins`（`@kadaliao/dsh-bots`、`dsh-screenshot`、`dshmarket`、依赖）与 `app\factory\skills` 写入 profile / `data\skills`；已有 DSH home 不覆盖。
- **Chromium 109 兼容注入**（`AddScriptToExecuteOnDocumentCreatedAsync`，脚本在 `src\LinkBots-win7\inject\*.js`）：
  - **必需的 JS polyfill**：`Promise.withResolvers`（Chrome 119+）、`AbortSignal.any`（Chrome 116+）——DSH 0.3.0-rc.3 的浏览器端 bundle 依赖它们，不注入会卡在「加载中…」；
  - 以及其它 109 之后的标准 API：`Promise.try`、`AbortSignal.timeout`、`Array.prototype.toReversed/toSorted/toSpliced/with`、`Object.groupBy`、`Map.groupBy`、`Array.fromAsync`、`URL.canParse`、`String.prototype.isWellFormed/toWellFormed`、`ArrayBuffer.prototype.transfer/transferToFixedLength`；
  - `window.dshDesktop = {}`（桌面壳标记，去掉 Web 欢迎引导）、隐藏侧栏菜单里的 DeepSeek 登录/反馈入口、无边框窗口标题栏、启动页桥接。
  - 0.3.0 的 CSS 已不再使用 `color-mix()`/`light-dark()`/anchor 定位/`@starting-style`（0.2.x 才需要 CSS 回退），所以 109 上只需 JS polyfill。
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
| `app\factory\` | LinkBots 的出厂插件（`@kadaliao/dsh-bots`、`dsh-screenshot`、`dshmarket` 等）与技能 |
| `app\officecli\` | officecli 工具（`OFFICECLI_BIN` 指向 `runtime\officecli.exe`） |
| `app\WebView2\` | WebView2 Fixed Version **109.0.1518.78**（`msedgewebview2.exe` 文件版本即此值） |

## 构建

需要：.NET SDK（能构建 net461，本机 Development Pack / 4.6.1 引用程序集）、Node.js、7za、NSIS 3（`makensis.exe`）。

```powershell
# 1) 编译壳（net461 / C# 6）-> dist\app
powershell -ExecutionPolicy Bypass -File scripts\build.ps1

# 2) 组装 app 树 -> dist\stage\app（并调用 verify-runtime.ps1 校验补丁运行时）
powershell -ExecutionPolicy Bypass -File scripts\build-runtime.ps1 `
  -DshWin7AppDir <解开的 dsh-win7 0.3.0-rc.3 安装包：asar\dsh + app\resources\app.asar.unpacked\dsh + runtime\primary-runtime + runtime\pwsh + runtime\primary-runtime\dependencies\node\bin\node.exe> `
  -WebView2Dir <解压的 WebView2 Fixed Version 109.0.1518.78 目录（含 msedgewebview2.exe）> `
  -FactorySourceDir <LinkBotsCs 安装目录的 app（含 factory\ 与 officecli\）> `
  -DshWin7Out <dsh-win7 仓库的 out 目录（含 win7-runtime-overlay 与 win7-python-wheels）>

# 3) 打安装包 -> dist\LinkBots-win7-Setup.exe（含 .NET Framework 4.6.1 离线安装器）
powershell -ExecutionPolicy Bypass -File scripts\build-installer.ps1 `
  -NdpExe dist\deps\NDP461-KB3102436-x86-x64-AllOS-ENU.exe

# 4) 测试
powershell -ExecutionPolicy Bypass -File scripts\test.ps1
```

- .NET Framework 4.6.1 离线安装器官方地址：`https://download.microsoft.com/download/e/4/1/e4173890-a24a-4936-9fc9-af930fe3fa40/NDP461-KB3102436-x86-x64-AllOS-ENU.exe`
  （67,681,000 B，SHA-256 `beaa901e07347d056efe04e8961d5546c7518fab9246892178505a7ba631c301`），放 `dist\deps\` 即可。
- WebView2 Fixed 109 来自 NuGet `WebView2.Runtime.X64` 109.0.1518.78（第三方重打包的微软 Fixed Version 运行时）。
- `scripts\verify-runtime.ps1` 也可单独运行：`-AppDir dist\stage\app -DshWin7Out <dsh-win7 out>`。

## 测试

- `tests\LinkBots-win7.Tests`：net461 / C# 6 的离线测试执行器（不用测试框架包），覆盖 `DshOutput`、`HostPort`、`ShellPaths`、`DshHost.BuildArguments`、`ProfileBootstrap`、`FactorySeed`、`PageInjection` 内容、`WindowBorder`、`BootPage`、`TaskTimeout`、`AppIcon`。
- `tests\inject.test.mjs`：在去掉这些 API 的独立 VM realm 里运行 `inject\polyfill.js`，验证 `Promise.withResolvers`、`AbortSignal.any`、数组/分组/字符串/ArrayBuffer 等 polyfill 行为，以及 `desktop-marker.js`。
- `scripts\test.ps1` 一次跑完以上全部并对 `inject\*.js` 做 `node --check`。

## 已知限制

- **WebView2 Fixed 109 / Chromium 109 已停更**（2023-02 之后无安全更新），.NET Framework 4.6.1 也已于 2022 年停止支持。壳只加载本机回环地址上的 DSH 页面，外部链接交给系统默认浏览器，但仍不要把该内嵌浏览器当作浏览不可信网站的安全浏览器。
- 以后 DSH 前端若再使用 109 之后的新 Web API，需要继续在 `inject\polyfill.js` 里补，或改用 Electron 版。
- 固定版运行时不会自动更新，需随安装包升级。
- Win7 虚拟机没有 GPU 加速（未装 `KB2670838` 或没有 3D 驱动时界面走软件渲染）；功能不受影响。
- 自带 Python 的二进制包（cryptography、onnxruntime、PyMuPDF）是 Win7 适配过的 wheel，不要用 pip 升级它们。
- 0.3.0-rc.3 的 dsh-win7 安装包带有「电脑操作」所需的 `.NET Framework 4.8`（可选功能，本壳自己的目标框架是 4.6.1；需要电脑操作时再装 4.8）。

## 目录结构

```
assets/            LinkBots.ico、LinkBots.svg
docs/              方案调研（Win7 轻量桌面壳）与实测证据截图
installer/         LinkBots-win7.nsi（NSIS 安装器）
lib/WebView2/      WebView2 SDK 1.0.1108.44（net45 程序集，离线引用）
scripts/           build.ps1、build-runtime.ps1、build-installer.ps1、verify-runtime.ps1、test.ps1
src/LinkBots-win7/ 壳源码（net461 / C# 6），inject/*.js 为注入页面的脚本
tests/             C# 测试执行器 + 注入脚本 Node 测试
```
