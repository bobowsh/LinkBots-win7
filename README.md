# LinkBots-win7

LinkBots 的 Windows 7 轻量桌面壳：一个 .NET Framework 4.5 的 WinForms 程序（C# 6 / VS2015 语法），用 WebView2 显示 DSH 自带的 Web 界面，运行时内置 **dsh-win7 的 DSH 0.3.0-rc.3 Win7 补丁版内核**（不再需要 Electron）。浏览器内核：Windows 7 上始终用随包分发的 **WebView2 Fixed Version 109.0.1518.78**；Windows 10/11 上若系统装有更高版本的 WebView2（Evergreen）则优先用它，安装时也会跳过 444 MB 的 Fixed 包。

- 调研报告（方案取舍、Chromium 109 在 Win7 上的兼容性实测）：[docs/win7-lightweight-shell-research.md](docs/win7-lightweight-shell-research.md)
- 适配的 DSH：`@deepseek-ai/dsh` **0.3.0-rc.3**，来自 dsh-win7 的 `dsh-v0.3.0-rc.3-win7.1` 安装包
- 目标框架：**.NET Framework 4.5（net45）**，源码保持 **C# 6**（Visual Studio 2015 可编译）
- 浏览器内核：**Win7 固定用 WebView2 Fixed Version 109.0.1518.78**（随安装包，安装到 `%LOCALAPPDATA%\WebView2\109.0.1518.78`）；Win10/11 上系统 WebView2 高于 109 时改用 Evergreen（详见「Win7 / Win10 / Win11 与单一版本」）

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
- 磁盘空间：程序约 1.18 GB（解压后，不含 WebView2）+ 共享 WebView2 运行时 443.6 MB；首次启动会在安装根目录下建 `data\`（DSH home）。
- **不需要**单独安装 WebView2 Runtime：
  - 安装器读注册表 `HKLM/HKCU\SOFTWARE\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}\pv`；`pv >= 109.0.1518.78` 或 `%LOCALAPPDATA%\WebView2\109.0.1518.78` 已完整时跳过 444 MB 的安装，固定版安装包始终留在发布目录里作为 Win7/回退用。
  - 缺失时由主安装包静默调用独立的 WebView2 安装包装到 **`%LOCALAPPDATA%\WebView2\109.0.1518.78\`**（每用户共享、按版本号分目录，只装一次；以后重装/升级检测到就跳过，卸载也不删它，可手动删掉释放 444 MB）。`LINKBOTS_WIN7_INSTALL_FORCE_FIXED=1` 可强制安装随包 Fixed 版而不看注册表。
  - 启动时壳用 SDK 检测系统 WebView2 版本：仅当系统版本严格高于 109、且不是预 Win8 系统、且未设强制固定时，用 Evergreen `CoreWebView2Environment.CreateAsync(null, userDataFolder, options)`；否则显式加载 Fixed 109 目录（`LINKBOTS_WIN7_WEBVIEW2_DIR` → `%LOCALAPPDATA%\WebView2\109.0.1518.78` → 程序目录 `WebView2\`）。**Evergreen 初始化失败时：若本机装有 Fixed 109（Win7、或安装时未跳过随包安装）就自动回退它；若安装时因系统版本更高跳过了随包 Fixed（本机无 109），则给出明确错误并提示运行发布目录里的 `WebView2-Fixed-109.0.1518.78-Setup.exe` 后重试**，不会白屏死等。用户数据（缓存/Cookie/GPU 缓存）在 `%APPDATA%\LinkBots-win7\WebView2\`；每次加载哪个内核写入 `%APPDATA%\LinkBots-win7\logs\webview2.log`。

## 安装 / 卸载

```
; 发布目录里是 3 个文件，必须放在同一目录：
;   LinkBots-0.3.0-rc.3-Setup.exe
;   NDP451-KB2858728-x86-x64-AllOS-ENU.exe        （.NET Framework 4.5.1 离线安装器，独立文件）
;   WebView2-Fixed-109.0.1518.78-Setup.exe   （WebView2 Fixed Version 109 运行时，独立文件）
LinkBots-0.3.0-rc.3-Setup.exe                ; 交互安装（默认 %LOCALAPPDATA%\LinkBots-win7）
LinkBots-0.3.0-rc.3-Setup.exe /S             ; 静默安装
LinkBots-0.3.0-rc.3-Setup.exe /S /D=C:\Programs\LinkBots-win7
"%LOCALAPPDATA%\LinkBots-win7\app\uninstall.exe" /S   ; 静默卸载
```

- **前置检测（缺什么才装什么，两个安装包不再嵌进 Setup）**：
  - .NET：读 `NDP\v4\Full` 的 `Release`，`>= 378389`（4.5+，Win10/11 自带 4.8）直接跳过；缺失时运行**同目录**的 `NDP451-KB2858728-x86-x64-AllOS-ENU.exe /q /norestart`（需要管理员权限）。
  - WebView2：先读 `EdgeUpdate\Clients\{F3017226-…}\pv`，版本不低于 109.0.1518.78 就跳过安装（Win10/11 常见）；否则检查 `%LOCALAPPDATA%\WebView2\109.0.1518.78\msedgewebview2.exe` 与 `109.0.1518.78.manifest`，齐全也跳过；两者都不满足时静默运行**同目录**的 `WebView2-Fixed-109.0.1518.78-Setup.exe /S /D=<该目录>`（这个安装包单独运行也支持 `/S` 和 `/D=<目录>`，检测到运行时完整就跳过；目标路径含空格也已实测）。`LINKBOTS_WIN7_INSTALL_FORCE_FIXED=1` 可忽略 pv、强制走随包 Fixed 109（Win7 回退路径）。
  - 出厂内容：`factory.7z`（嵌入在 Setup 内）在安装步骤里解压到 `data\`——全新安装直接解到 `data` 并校验/记录 manifest（`seed-factory.mjs record`）；升级则解到临时目录后按 manifest 合并（`seed-factory.mjs merge`，规则见「壳做了什么」）。
  - 缺少同目录的前置文件时：静默返回错误码（.NET 缺文件 3、WebView2 缺文件或解压失败 4、出厂内容解压/校验失败 5），交互模式弹提示后中止。
  - 缺 `.NET` 且安装器返回需要重启（3010/1641）时：静默返回 3010，交互模式提示重启。
- 默认按当前用户安装到 `%LOCALAPPDATA%\LinkBots-win7`，布局：
  - `app\`：`LinkBots.exe`（旧版叫 `LinkBots-win7.exe`，升级安装会删掉旧文件）、`runtime\`、`factory\`、`boot\`、`uninstall.exe`（不再含 `WebView2\`；开发/便携模式可手动放 `app\WebView2\` 回退；DW-6 起不再含 `officecli\`）
  - `data\`：DSH home（profile `linkbot`、技能、工作区、会话与凭据）
  - `%LOCALAPPDATA%\WebView2\109.0.1518.78\`：共享的 WebView2 固定版运行时（安装一次，之后复用）
- 安装包按当前用户注册卸载项（`HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\LinkBots-win7`），并在开始菜单和桌面创建 `LinkBots-win7.lnk`。
- **安装和卸载都支持 `/S` 静默**：静默模式下不弹任何对话框（失败通过退出码与 `DetailPrint` 反映，交互模式才弹 MessageBox）。卸载会先结束正在运行的壳及其 `node.exe` / `msedgewebview2.exe` / `dsh-cua-windows.exe` 子进程（`LinkBots.exe` 按安装目录路径匹配，不会误杀 D:\LinkBots 的 Electron 版），再删除安装目录、`%APPDATA%\LinkBots-win7`、快捷方式和注册表项。**删除安装目录改用 PowerShell 助手 `app\install\remove-tree.ps1`（`Remove-Item -Recurse -Force`，支持深路径）**——NSIS 自带的 `RMDir /r` 在这棵 3 万文件的深树上会报错并留下整个目录（卸载器仍返回 0、注册表照删，所以以前看起来「卸载了」其实目录还在）；`RMDir /r` 保留作兜底。卸载前会先校验要删的目录确实含 `app\LinkBots.exe`，读不到 `InstallDir` 时不会盲目删除无关目录（`$EXEDIR` 在 NSIS 卸载器里是临时解压目录 `~\nsuX.tmp`，不能当安装目录用）。卸载不会移除 .NET Framework 4.5，也**不删除**共享的 `%LOCALAPPDATA%\WebView2\109.0.1518.78`（下次安装复用，可手动删）。
- 安装包与两个前置包都没有 `.pdb`。

## 壳做了什么

- **启动页**：与 Electron 版 LinkBots 相同的 `boot\boot.html`（LB 图标、标题、进度条、失败块；通过虚拟域名 `https://linkbotwin7.boot/` 提供），旁边带窗口控制按钮。
- **无边框窗口**：`FormBorderStyle.None` + 1px 边框（`WindowBorder`），页面上注入 40px 标题栏拖拽带与最小化/最大化/关闭按钮（消息由 `webMessage` 回传 `MainForm`）。
- **DSH Host**：启动 `runtime\primary-runtime\dependencies\node\bin\node.exe runtime\dsh-runtime\node_modules\@deepseek-ai\dsh\lib\bin.js --profile linkbot --port <p> --no-open`，从 stdout 读带 token 的 URL，回环地址之外不导航；日志写入 `%APPDATA%\LinkBots-win7\logs\host.log`（token 已脱敏）。
  - 启动时清理父进程残留的 `DSH_*` / `LINKBOT_*` 环境变量，设置 `DSH_HOME`（安装根目录的 `data\`）、`DSH_PRIMARY_RUNTIME`（`runtime\primary-runtime`）；Win7 上把 `runtime\pwsh` 加进 `PATH`。
  - 端口保存在 `%APPDATA%\LinkBots-win7\host-port.json`（同一端口保持同一 origin 存储）。
  - 运行时只有一份 node.exe：`runtime\primary-runtime\dependencies\node\bin\node.exe`（93,710,848 B，sha256 `5fb836bb4a8b09779a8d17ac529d256328ba1918ff00f00c6e28fe143a005d39`）。壳、安装器和构建脚本都直接用它；不再保留 `runtime\node.exe`（升级时安装器会删掉旧版留下的这个副本）。`DSH_PRIMARY_RUNTIME` 指向 `runtime\primary-runtime`，DSH 的 workspace-dependencies 路径与复制行为保持原样，无需打补丁。
  - **出厂内容由安装器放进 data，启动时不再复制/解压**：`factory.7z`（`app\factory\plugins` → `data\profiles\linkbot\node_modules`、`app\factory\skills` → `data\skills`，含 `answer-me-with-html` 0.6.5、以及 `linkbot` profile 模板 `package.json`/`cordis.patch.yml`/`pnpm-workspace.yaml`）在安装步骤里直接解压到 `<安装根>\data`；同时写入 `data\.factory-manifest.json`（每个出厂文件的 SHA-256）。启动时 `FactorySeed.Seeded` 看到 manifest 就什么都不拷，只保留 `ProfileBootstrap.Ensure`/`MergeBundles`（仅在缺 bundle 时补 `package.json`）。便携/开发运行（没有 manifest）才在首次启动复制一次并写 `data\.factory-seeded`。
  - **升级时的出厂覆盖策略**（`scripts/seed-factory.mjs`，安装时运行）：安装器把新 `factory.7z` 解到临时目录后逐文件比对——与新版相同的跳过；还是旧出厂内容的（hash 等于旧 manifest）更新为新版；**被用户改过的文件（hash 不等于旧 manifest）和用户自己放进去的文件一律保留**；旧版有、新版删掉的出厂文件只有在未被用户改过时才删除；profile 模板文件（`package.json`/`cordis.patch.yml`/`pnpm-workspace.yaml`）已存在时永不覆盖（新 bundle 由启动时 `MergeBundles` 补）；没有旧 manifest 的老安装（旧版首启复制的那种）按“出厂路径覆盖”升一次，之后就有 manifest 了。
  - 出厂 bundle 列表：`@deepseek-ai/dsh-base`、`@deepseek-ai/dsh-web-app`、`@kadaliao/dsh-bots`、`dsh-screenshot`、`dsh-weknora-library`、`dshmarket`、`@deepseek-ai/dsh-experimental-forge-bundle`。出厂技能有 `editorial-diagram-system`、`grilling`、`pele-diagram`、`skill-creator`、`skillhub-cli`、`svg-to-visio`、`answer-me-with-html` 0.6.5（6 个文件，构建时从仓库 `factory-skills\answer-me-with-html` 复制，安装时随 factory.7z 进入 `data\skills`）；DW-6 起 `officecli` 技能已随 officecli 工具一起移除。
- **桌面文件夹选择框桥接**（`inject/directory-picker.js` + `MainForm.PickDirectory`）：提供 `globalThis.__DSH_DIRECTORY_PICKER__ = { pick() → Promise<string|null> }`（Electron 版由 preload 提供）。DSH 自己的原生目录选择（技能/工作区等）和 dsh-bots 的「导入 bot → 选择文件夹…」（#141）都优先调用它；壳收到 webMessage 后在 UI 线程弹 WinForms `FolderBrowserDialog`，选中返回路径、取消返回 `null`，页面不会再报「这里打不开文件夹选择框，请直接输入或粘贴路径。」。
- **Chromium 109 兼容注入**（`AddScriptToExecuteOnDocumentCreatedAsync`，脚本在 `src\LinkBots-win7\inject\*.js`）：
  - **必需的 JS polyfill**（`inject/polyfill.js`）：`Promise.withResolvers`（Chrome 119+）、`AbortSignal.any`（Chrome 116+）——DSH 0.3.0-rc.3 的浏览器端 bundle 依赖它们，不注入会卡在「加载中…」；以及 `Promise.try`、`AbortSignal.timeout`、`Array.prototype.toReversed/toSorted/toSpliced/with`、`Object.groupBy`（按规范返回 null 原型对象，`__proto__`/`toString` 作为自有键）、`Map.groupBy`、`Array.fromAsync`、`URL.canParse`、`String.prototype.isWellFormed/toWellFormed`、`ArrayBuffer.prototype.transfer/transferToFixedLength`；
  - **CSS 降级**（`inject/css-fallback.js`）：Chromium 109 不认识 `color-mix()`（Chrome 111+）和 `light-dark()`（Chrome 123+），整条声明会被丢弃。DSH 0.3.0-rc.3 与其插件里有 123 处 `color-mix()`、11 处 `light-dark()`（标签/徽章底色、卡片色、文档选区色、hover 底色、按钮底色、代码高亮等）。该脚本在页面加载时扫描 `<style>` 块与同源样式表，展开 `var()` 链（含 `body` 上的 `--dsw-alias-*` 令牌）后把颜色混合成 109 认识的 `rgba()`，主题切换时重算；在新内核里自动跳过；
  - **dsh-bots 0.27.3 补丁**（`scripts/patch-dsh-bots-client.mjs`，构建时打进 `app\factory\plugins\@kadaliao\dsh-bots\client.js`）：插件的头像渐变、状态点边框和 `tint()` 用的是内联 `color-mix()` 字符串，运行时改不了已丢失的内联样式，所以改成在 JS 里算好的 rgb/rgba；
  - `window.dshDesktop = {}`（桌面壳标记，去掉 Web 欢迎引导）、隐藏侧栏菜单里的 DeepSeek 登录/反馈入口、无边框窗口标题栏、启动页桥接。
- **启动进入 Bots 并自动折叠左侧栏**（`inject/bots-startup.js`）：dsh-bots 的客户端会在布局服务就绪时自动进入 Bots 视图，并在“进入 Bots 面板”的切换里折叠左侧栏（#104）；但启动时自动进入可能早于该切换监听，结果 Bots 面板已经显示、左侧栏却还是展开的（或自动进入失败停在默认 home）。脚本在启动时做一次兜底：无面板时先点侧栏的 Bots 入口，若 Bots 面板已显示且左侧栏未折叠则点一次「收起侧边栏」；用户已点击/按键、当前是其它面板或没有 Bots 插件时不动（4 项 Node VM 测试）。
- **快捷键**：`Ctrl+Shift+F5` 重启 DSH Host，`Ctrl+Shift+D` 打开数据目录，`Ctrl+Shift+L` 打开日志目录，`Ctrl+R` 刷新，`F12` 开发者工具，`Ctrl+0/+/-` 缩放，`F11` 全屏，`Ctrl+Q` 退出。
- **单实例**：`Local\LinkBots-win7` 互斥量，第二次启动把已有窗口带到前台。

## 随包的 dsh-win7 补丁运行时

运行时全部来自 dsh-win7 的 0.3.0-rc.3 Win7 构建（不是官方未打补丁的版本），`scripts\verify-runtime.ps1` 会逐项校验：

| 位置 | 内容 |
|---|---|
| `app\runtime\primary-runtime\dependencies\node\bin\node.exe` | Node **24.22.3** 源码 + `win7-fixes/node/v24.22.3` 的 7 个补丁编译的 Win7 版 node（唯一一份 node.exe） |
| `app\runtime\primary-runtime\runtime.json` | 运行时元数据（desktopVersion、Python/Node/pnpm 版本与 Python 包版本）；`DSH_PRIMARY_RUNTIME` 指向 `app\runtime\primary-runtime` |
| `app\runtime\dsh-runtime\` | DSH **0.3.0-rc.3** 运行时（asar 里的 dsh 树 + 解包的原生模块） |
| ↳ `node_modules\@img\sharp-win32-x64\lib\` | `dshw7.dll`、替换后的 `libvips-42.dll`（`WaitOnAddress`/`ProcessPrng` 兼容层） |
| ~~LibreOffice 引擎三件套~~（DW-6 / #4 移除） | 原生引擎 `libreoffice-kit-win32-x64`（约 189.9 MB）、WASM 引擎 `libreoffice-kit-wasm`、`libreoffice-kit` 本体（约 3.8 MB）已从打包中删除；`dsh-office-kit` provider 保留，Office 工具在缺引擎时返回明确的 `unavailable` 提示（见「已知限制」） |
| ↳ `node_modules\sherpa-onnx-win-x64\` | `dsho.dll`、替换后的 `onnxruntime.dll` |
| ↳ `node_modules\@dsh-win7\pty-winpty\` | winpty 终端（代替 Win10+ 的 ConPTY） |
| ↳ `node_modules\@vscode\ripgrep-win32-x64\bin\rg.exe` | 用 Win7 目标编译的 ripgrep 15.0.0 |
| `app\runtime\primary-runtime\` | 自带 Node（`dependencies\node\bin\node.exe`）、pnpm 11.28.5、Python（PythonVista 3.12.14）+ 依赖；其中 PyMuPDF 的 `dshmu.dll`、cryptography 的 `dshw7.dll`、onnxruntime 的 `dsho.dll` 是 Win7 补丁版 wheel |
| `app\runtime\pwsh\` | PowerShell 7.2.24（Win7 自带 2.0 在沙箱里不可用） |
| `app\factory\` | LinkBots 的出厂插件（`@kadaliao/dsh-bots`、`dsh-screenshot`、`dsh-weknora-library`、`dshmarket` 等）与技能（含 `answer-me-with-html` 0.6.5） |
| ~~`app\officecli\`~~ | DW-6 / #4 移除：officecli 工具（原 `OFFICECLI_BIN` 指向 `runtime\officecli.exe`）及其 `officecli` 技能不再随包分发 |
| `app\install\remove-tree.ps1` | 卸载时删除安装树的 PowerShell 助手（NSIS `RMDir /r` 在这棵深树上会失败；见「安装 / 卸载」） |
| `WebView2-Fixed-109.0.1518.78-Setup.exe` → `%LOCALAPPDATA%\WebView2\109.0.1518.78\` | WebView2 Fixed Version **109.0.1518.78**（`msedgewebview2.exe` 文件版本即此值）；独立的 NSIS 安装包（`installer\WebView2-Fixed.nsi`），内嵌 `dist\stage\app\WebView2\` 的运行时文件，不随主 Setup 内嵌、不进 `payload.7z` |

## 构建

需要：.NET SDK（能构建 net45，本机 Development Pack / 4.5 引用程序集）、Node.js、7za、NSIS 3（`makensis.exe`）。

```powershell
# 1) 编译壳（net45 / C# 6）-> dist\app
powershell -ExecutionPolicy Bypass -File scripts\build.ps1

# 2) 组装 app 树 -> dist\stage\app（并调用 verify-runtime.ps1 校验补丁运行时）
powershell -ExecutionPolicy Bypass -File scripts\build-runtime.ps1 `
  -DshWin7AppDir <解开的 dsh-win7 0.3.0-rc.3 安装包：asar\dsh + app\resources\app.asar.unpacked\dsh + runtime\primary-runtime + runtime\pwsh + runtime\primary-runtime\dependencies\node\bin\node.exe> `
  -WebView2Dir <解压的 WebView2 Fixed Version 109.0.1518.78 目录（含 msedgewebview2.exe）> `
  -FactorySourceDir <LinkBotsCs 安装目录的 app（含 factory\；officecli 不再使用，被 build 脚本删除）> `
  -WeKnoraSourceDir <dsh-weknora-library 源码/包目录（复制其发布文件，排除 .git/.worktrees/node_modules）> `
  -DshBotsSourceDir <dsh-bots 仓库目录（默认 E:\dsbot-work\dsh-bots；取 origin/main 用 git archive 出包，叠加本地 lib/templates.mjs，再打 Chromium 109 补丁）> `
  -DshBotsRef origin/main `
  -DshWin7Out <dsh-win7 仓库的 out 目录（含 win7-runtime-overlay 与 win7-python-wheels）>

# 3) 打安装包 -> dist\LinkBots-0.3.0-rc.3-Setup.exe + NDP451-...exe + WebView2-Fixed-109.0.1518.78-Setup.exe（三个文件放一起发布）+ build-info.json；factory.7z 嵌入 Setup 内
powershell -ExecutionPolicy Bypass -File scripts\build-installer.ps1 `
  -NdpExe dist\deps\NDP451-KB2858728-x86-x64-AllOS-ENU.exe

# 4) 测试
powershell -ExecutionPolicy Bypass -File scripts\test.ps1
```

- .NET Framework 4.5.1 离线安装器官方地址（Microsoft Download Center id=40779）：
  `https://download.microsoft.com/download/1/6/7/167f0d79-9317-48ae-aedb-17120579f8e2/NDP451-KB2858728-x86-x64-AllOS-ENU.exe`
  （70,087,104 B，SHA-256 `5ded8628ce233a5afa8e0efc19ad34690f05e9bb492f2ed0413508546af890fe`），放 `dist\deps\` 即可。
- WebView2 Fixed 109 来自 NuGet `WebView2.Runtime.X64` 109.0.1518.78（第三方重打包的微软 Fixed Version 运行时）；`build-installer.ps1` 用 `installer\WebView2-Fixed.nsi` 把它单独打成安装包 `WebView2-Fixed-109.0.1518.78-Setup.exe`（不再以 .7z 分发，也不再打进 `payload.7z`）。官方 Fixed Version 分发是 .cab 且只保留最新两个大版本，109 已从官方下载页下架。
- 安装器行为测试注意：`verify-runtime.ps1 -AppDir <安装目录>\app` 会自动在 `%LOCALAPPDATA%\WebView2\109.0.1518.78`、`LINKBOTS_WIN7_WEBVIEW2_DIR` 或 `app\WebView2` 中找到 WebView2 运行时；只对 `dist\stage\app` 才用 `app\WebView2`。
- `scripts\verify-runtime.ps1` 也可单独运行：`-AppDir dist\stage\app -DshWin7Out <dsh-win7 out>`。它还会核对：`LinkBots.exe`（且无旧 `LinkBots-win7.exe`）、dsh-bots 的打包 commit 是否等于 `origin/main`（旧了直接失败）、`dsh-bots-build.json`/本地专家模板 sha256、`#141` 文件夹选择框关键代码、`answer-me-with-html` 6 个文件与 `am.mjs --version` = `0.6.5`、`install\factory-manifest.json` 与 factory 树文件数一致、`factory.7z` 存在；DW-6 起还断言 LibreOffice 三件套与 officecli（tool + skill）均已移除、`dsh-office-kit` provider 仍在（保证 Office 工具给出 `unavailable` 提示），并跳过 LibreOffice 的 Win7 overlay 条目。共 52 项（原 54 项：去掉 4 条 LibreOffice overlay 校验、加上 3 条 LibreOffice 移除断言 + 1 条 provider 保留断言，再用 2 条 officecli 移除断言替换原来的 1 条 officecli 存在校验）。
- **dsh-bots 不再用旧拷贝**：`build-runtime.ps1` 每次先 `git fetch origin main`（网络不通时退回现有 `origin/main` 并在日志里警告），用 `git archive <commit>` 取该提交的包文件（工作区不动），叠加本地未跟踪的专家模板 `lib/templates.mjs`（sha256 记录在 package 内 `dsh-bots-build.json`），再跑 `scripts\patch-dsh-bots-client.mjs`。打包时的 `origin/main` commit sha、版本、模板 sha256 写进 `app\factory\plugins\@kadaliao\dsh-bots\dsh-bots-build.json`（随安装包分发）和 `dist\build-info.json`（含 Setup/NDP/WebView2 包大小与 sha256）。本机 GitHub 直连不稳，`git fetch` 失败/超时后改用 GitHub API 兜底：先用 `gh api repos/bobowsh/dsh-bots/commits/main` 取远端 main，与本地 `origin/main` 不同就直接下载该 commit 的 zipball 打包，相同则用本地 `origin/main` 归档并在 `dsh-bots-build.json` 的 `source` 字段写明来源（`github-git-fetch` / `github-api` / `github-api-verified (local origin/main archive)` / `local-origin/main`）；`verify-runtime.ps1` 也优先用 GitHub API 的 main 校验防旧包（无 gh 时回退本地 `origin/main`）。2026-12-20 打包时远端 main = `d7275b2`，与本地 `origin/main` 一致。

## 测试

- `tests\LinkBots-win7.Tests`：net45 / C# 6 的离线测试执行器（不用测试框架包），覆盖 `DshOutput`、`HostPort`、`ShellPaths`、`DshHost.BuildArguments`、`ProfileBootstrap`、`FactorySeed`、`PageInjection` 内容、`WindowBorder`、`BootPage`、`TaskTimeout`、`AppIcon`，以及 `WebView2Selection` 的版本比较、Win7 强制 Fixed 109、强制开关与 Evergreen 选择。
- `tests\factory-seed.test.mjs`：用临时目录验证 `scripts\seed-factory.mjs` 的 record（校验/记录 manifest、被篡改会失败）与 merge（老安装覆盖、未改动出厂文件更新、用户改过的插件/技能保留、新增文件、未改动旧文件清理、profile 文件不覆盖）。
- `tests\inject.test.mjs`：在去掉这些 API 的独立 VM realm 里运行 `inject\polyfill.js`，验证 `Promise.withResolvers`、`AbortSignal.any`、数组/分组/字符串/ArrayBuffer 等 polyfill 行为；用假 DOM 验证 `inject/css-fallback.js`（color-mix/light-dark/var 链/嵌套混合）和 `inject/bots-startup.js`（启动折叠侧栏/点 Bots 入口/用户已操作时不抢）；以及 `desktop-marker.js`。共 51 项。
- `tests\webview2-install.test.mjs`：静态核对安装器的 pv 检测/版本比较/强制固定/非法 pv 防护，并用参考实现覆盖「Win7 无 pv → 装随包 109、系统 158 → 跳过、低版本 → 装、强制固定 → 装」等分支。
- `scripts\test.ps1` 一次跑完以上全部并对 `inject\*.js` 做 `node --check`。

## 已知限制

- **WebView2 Fixed 109 / Chromium 109 已停更**（2023-02 之后无安全更新），.NET Framework 4.5 也已于 2016 年停止支持。壳只加载本机回环地址上的 DSH 页面，外部链接交给系统默认浏览器，但仍不要把该内嵌浏览器当作浏览不可信网站的安全浏览器。
- 以后 DSH 前端若再使用 109 之后的新 Web API，需要继续在 `inject\polyfill.js` 里补，或改用 Electron 版。
- 固定版运行时不会自动更新，需随安装包升级。
- Win7 虚拟机没有 GPU 加速（未装 `KB2670838` 或没有 3D 驱动时界面走软件渲染）；功能不受影响。
- 自带 Python 的二进制包（cryptography、onnxruntime、PyMuPDF）是 Win7 适配过的 wheel，不要用 pip 升级它们。
- **DW-6 / #4：不再随包分发 LibreOffice 引擎**（原生 `libreoffice-kit-win32-x64`、WASM `libreoffice-kit-wasm`、`libreoffice-kit` 本体，未压缩约 193.7 MB）。因此 **Office 文档预览 / 转换格式 / 重算公式 / 旧格式（doc/xls/ppt）打开这四项不可用**：`dsh-office-kit` provider 仍会注册，调用时返回明确 `unavailable`/「不可用」提示，不崩溃、也不静默失败。上游 `dsh-office-kit` README 要求「原生引擎缺失时打包应拒绝、不能静默回退 WASM」——这里是经用户拍板的显式裁剪：`build-runtime.ps1` 明确删除三件套并在日志中记录，`verify-runtime.ps1` 断言三者均不存在（WASM 也不保留，杜绝静默回退），provider 本身保留以给出清晰错误。poppler 的 PDF 渲染不依赖 LibreOffice，仍可用。
- **DW-6 / #4：也不再随包分发 officecli**（`app\officecli\`，约 11.5 MB 的 `officecli.exe` + runtime，以及 `factory\skills\officecli` 技能）。用户核实它不支持编辑/打开/转格式，只能从自然语言生成新文档，补不了 LibreOffice 的缺口。壳不再设置 `OFFICECLI_BIN`、也不再往 PATH 里加 officecli；`build-runtime.ps1` 不再复制 officecli 并删掉 factory 里的 officecli 技能，`verify-runtime.ps1` 断言其不存在。
- 0.3.0-rc.3 的 dsh-win7 安装包带有「电脑操作」所需的 `.NET Framework 4.8`（可选功能，本壳自己的目标框架是 4.5；需要电脑操作时再装 4.8）。

## Win7 / Win10 / Win11 与单一版本

- **一套代码、一个安装包同时覆盖 Win7 SP1 x64 / Win10 / Win11**：
  - 壳目标框架是 .NET Framework 4.5，.NET Framework 4.x 向后兼容；Win10/Win11 自带 4.8（`Release` 远大于 4.5 的 `378389`），安装器检测到 4.5+ 会**跳过 .NET 前置安装**，不需要再装 4.5/4.5.1。
  - 浏览器内核分两种：**Win7 SP1 x64 上始终用随包 WebView2 Fixed Version 109.0.1518.78**（微软在 Win7 上最高只到 109，没有 Evergreen），安装器按版本装到 `%LOCALAPPDATA%\WebView2\109.0.1518.78`（只装一次，重装/升级检测到就跳过），壳用 `CoreWebView2Environment.CreateAsync(browserExecutableFolder, ...)` 显式加载；**Win10/Win11 上系统 WebView2 严格高于 109 时改用 Evergreen**（`CreateAsync(null, ...)`），安装器检测注册表 pv 后跳过 444 MB 的 Fixed 安装，但随包安装包仍保留供回退。壳在预 Win8 系统、版本不更高、或设了 `LINKBOTS_WIN7_WEBVIEW2_FORCE_FIXED=1` 时走 Fixed 109；Evergreen 初始化失败时，本机有 Fixed 109 就回退，没有（安装时跳过了随包安装）则显示明确错误并提示运行发布目录的 Fixed 安装包。**Win7 主路径不受影响：安装器在 Win7 上读不到 pv，始终安装随包 Fixed 109。**
  - DSH 0.3.0-rc.3 的 Win7 补丁运行时（Win7 版 node.exe、兼容层 DLL、winpty、补丁 Python wheel、pwsh 7.2.24）在 Win10/Win11 上照常运行（补丁只扩展 Win7 上缺的 API，不替换新系统已有的系统 DLL）。
- **验证范围**：Windows 11 22631 真机已用本安装包装到 `D:\LinkBots-win7` 并实测界面/插件（见 `docs/evidence/installed/`）；Windows 10 真机未单独验证（按用户决定以 Win11 实测为准，Win10 与 Win11 同属 .NET 4.8 + WebView2 的受支持平台）；**Windows 7 SP1 x64 虚机验证尚未完成**：Win7 SP1 镜像从可达的 IPFS 网关（ipfs.forma.art）下载到 2,043.9 MB / 3,262.2 MB 时被网关限速中断、断点续传拿不到后续数据，因此「.NET 4.5 前置缺失时静默安装、壳在 Win7 上启动」这一项还**没有**实机/虚机证据，待拿到完整镜像后补做；不要把它当作已验证。
- **建议取代 LinkBotsCs**：用 `LinkBots-win7` 作为唯一维护版本，不再分别维护 LinkBotsCs（net8.0-windows，Win10+）与 LinkBots-win7（net45，Win7+）两套壳。迁移影响：
  - 安装位置：LinkBotsCs 默认按用户装到 `D:\LinkBots-cs`（`app\` + `data\`），LinkBots-win7 默认 `%LOCALAPPDATA%\LinkBots-win7`，也可 `/D=D:\LinkBots-win7`；同样按用户注册卸载项、开始菜单/桌面快捷方式。
  - 数据目录：两边 DSH home 都是安装根目录下的 `data\`（DSH home / profile 名同为 `linkbot`）。旧 LinkBotsCs 的 `data\` 可直接复制/移动到新安装根（或用 `LINKBOTS_WIN7_DSH_HOME` 指向旧目录）继续用；注意 DSH 内核从 LinkBotsCs 的 0.2.2-rc.5 升级到 0.3.0-rc.3，旧 profile 里 `dsh-weknora-library` 等出厂 bundle 会由 `ProfileBootstrap.MergeBundles` 自动补齐，第三方插件需按 0.3.0-rc.3 兼容性逐个确认（见下节）。
  - 包体：LinkBots-win7 发布目录 3 个文件合计约 561 MB（Setup 327.5 MiB 内含约 1.2 GB 解压后的补丁运行时与 factory.7z；另附 WebView2 Fixed 109 包 140.3 MB、.NET 4.5.1 离线安装器 66.8 MB），安装后 `app\` 约 1.2 GB + 共享 WebView2 约 444 MB；LinkBotsCs 约 67 MB（复用系统 Evergreen WebView2 与裁剪后的 0.2.2-rc.5 运行时）。
  - 功能差异：LinkBots-win7 当前没有 LinkBotsCs 的「数据迁移向导 / 自动检查更新」等壳层功能，也没有系统 Evergreen WebView2 的自动更新（固定 109）；LinkBotsCs 的出厂插件（含 weknora）已全部带过来。

## 出厂插件兼容性（DSH 0.3.0-rc.3 + WebView2 109）

| 插件 | 版本 | 兼容性 | 说明 |
|---|---|---|---|
| `@kadaliao/dsh-bots` | 0.27.3 | 兼容 | 侧栏 Bots 面板、团队模板、项目/需求/任务/连接器、用量、团队记忆/模板都正常渲染与显示。 |
| `dsh-screenshot` | 2.1.4 | 兼容 | 已加载无报错，聊天输入区截图入口在（需在会话里实际点击截图才算完整验证）。 |
| `dsh-weknora-library` | 0.1.0 | 兼容 | 侧栏「资料库」入口和资料库面板（最近/我的资料/团队资料/新建知识库）正常渲染；数据依赖 `WEKNORA_BASE_URL` / `WEKNORA_API_KEY` / `WEKNORA_TENANT_ID`（不设时默认 `http://localhost:8080/api/v1`），本机未部署 WeKnora 时列表为空/加载中，属预期。 |
| `dshmarket` | 1.88.3 | 兼容 | 「插件」页和「插件市场」页正常加载，社区目录（16.6k 条）能拉取。 |
| `@deepseek-ai/dsh-experimental-forge-bundle` | 内置 | 兼容 | 实验性插件列表（语音输入、自动授权审查、变更请求与工作树等）正常显示。 |
| ~~`officecli`~~ | — | DW-6 移除 | 不再随包分发（见「已知限制」）。 |
| 技能：`editorial-diagram-system`、`grilling`、`pele-diagram`、`skill-creator`、`skillhub-cli`、`svg-to-visio`、`answer-me-with-html` 0.6.5 | — | 已就位 | 安装时由 `factory.7z` 解压到 `data\skills`（升级按 manifest 合并），由 DSH 技能机制加载；`answer-me-with-html` 的 `scripts\am.mjs --version` 输出 `0.6.5`。 |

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

- Windows 11 22631 真机：`LinkBots-0.3.0-rc.3-Setup.exe /S /D=D:\LinkBots-win7` 退出码 0（本轮共享 WebView2 缺失时 76.9 秒，含独立 WebView2 安装；共享已存在时 52 秒；静默卸载 21 秒），快捷方式与卸载注册项创建；安装后 `app\` 30,016 文件 / 1,183.2 MB，`data\` 794 文件 / 16,013,261 B；启动后 WebView2 109（UA `Edg/109.0.1518.78`）加载 DSH `0.3.0-rc.3-ea9a6d4`，polyfill（`Promise.withResolvers`、`AbortSignal.any` 等）生效；「导入 bot → 选择文件夹…」弹出系统「浏览文件夹」对话框（`docs/evidence/installed/single-node-import-folder-dialog.png`），启动进入 Bots（`single-node-installed-bots.png`）；截图 `docs/evidence/installed/`。
- 安装耗时口径：改前 77.8 秒（旧 Setup 内嵌 WebView2 与 .NET，解压 30,182 文件 / 1.7 GB）；共享 WebView2 已存在时 52 秒；共享缺失、主安装包实际执行 WebView2 独立安装包时 76.9 秒（WebView2 单独安装约 14.2 秒）。factory 内容安装时解压约 1 秒；单看 factory：`factory.7z` 约 3.16 MB（本轮新增 `answer-me-with-html` 后 783 文件），安装时 `7za x` 约 1 秒，改前首次启动 `FactorySeed.Copy` 约 0.44 秒（本机 SSD 实测，3 次）。详见 `docs/evidence/dw4-verify-win11.md`。
- 渲染修复实测（同一台机器、同一安装）：头像修复前后截图 `installed-bots-avatar-fixed.png`；CSS 降级生效后 `getComputedStyle(document.body)` 的 `--dsw-alias-bg-document-selection` = `rgba(59, 130, 246, 0.4)`、`--dsw-alias-card-tile-fill` = `rgba(255, 255, 255, 0.5)`，页面无残留 `color-mix()` 样式块，浏览器控制台无 ERROR/EXCEPTION；菜单截图 `menu-probe.png`。
- Windows 7 SP1 x64 虚机：**待验证（未完成）**——原因见「Win7 / Win10 / Win11 与单一版本」一节的验证范围；待办是 .NET 4.5 前置缺失时静默安装随包 4.5.1 离线安装器、壳在 Win7 SP1 上启动并显示 109 界面。

## 目录结构

```
assets/            LinkBots.ico、LinkBots.svg
factory-skills/    仓库固化的出厂技能（answer-me-with-html 0.6.5）
docs/              方案调研（Win7 轻量桌面壳）与实测证据截图
installer/         LinkBots-win7.nsi（NSIS 安装器）
lib/WebView2/      WebView2 SDK 1.0.1108.44（net45 程序集，离线引用）
scripts/           build.ps1、build-runtime.ps1、build-installer.ps1、verify-runtime.ps1、test.ps1、build-factory-package.mjs、seed-factory.mjs、check-chromium109.mjs、patch-dsh-bots-client.mjs
src/LinkBots-win7/ 壳源码（net45 / C# 6），inject/*.js 为注入页面的脚本
tests/             C# 测试执行器 + 注入脚本 Node 测试
```
