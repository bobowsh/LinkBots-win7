# Win7 轻量桌面壳方案调研（DW-3）

> 日期：2026-12-20 · 调研范围：Win7 SP1 x64 上能否不用 Electron 做 DSH 桌面壳；浏览器内核能否用本机已装 Chrome。
> 本文只做调研与实测，没有改任何代码。所有“实测”都在本机（Windows 11 22631）上做的，**Win7 真机未验证**（本机没有可用的 Win7 虚机：VMware 安装目录为空、全盘没有 .vmx）。

## 一、结论先行

1. **有不用 Electron 的轻量壳，但 Win7 上所有 Chromium 系内核都封顶在 Chromium 109**（2023-01 的引擎）。
   Edge/WebView2 109、Chrome 109、CEF 109 都是同一个 109 内核；再往后的版本不支持 Win7。
2. **DSH 的 Web 前端现在不是为 Chromium 109 写的**。
   - **0.2.2-rc.5**（`D:\LinkBots` 运行时里装的那份）：CSS 用 `color-mix()`(111+)、`light-dark()`(123+)、anchor 定位(125+)、`@starting-style`(117+)，JS 用 `Promise.withResolvers`(119+)、`AbortSignal.any`(116+)。
   - **0.3.0 内核**（dsh-win7 的 `out\host-web-0.3.0-rc.3`，0.3.0-rc.3 运行时）：现代 CSS 已经没有了（扫描 CSS 无 color-mix/light-dark/anchor/@starting-style），**但 JS 仍缺 `Promise.withResolvers` / `AbortSignal.any`**（来自 `@deepseek-ai/dsh-api-gateway` 等包的 client bundle）。
   用 WebView2 固定版 109.0.1518.78 加载：**不注入补丁直接打开，两个版本都报 `Promise.withResolvers is not a function` / `AbortSignal.any is not a function`**（0.3.0 界面卡在「加载中…」，sidebar 槽位 crash）；注入 JS polyfill 后两个版本都正常渲染、菜单能开。0.2.2 还额外有上面那些 CSS 特性不支持（109 上 `CSS.supports` 全 false）。
3. **本机 Chrome 108 可以“当浏览器用”，不能“当控件用”**。Chrome 没有可嵌入的 WebView 接口（官方的只有 WebView2）。只能 `chrome.exe --app=...` 开一个独立窗口（`--user-data-dir` 隔离），要控制走 CDP（`--remote-debugging-port`）；嵌不进 WinForms 面板，也没有 JS↔C# 桥。另外 Chrome 109 已是 Win7 的最后一个版本（目标机 108 已在范围内），**已停更、无安全更新**，且引擎同样是 109，上面的前端兼容问题它一样有。
4. **结合 LinkBotsCs 的推荐**：继续 C# WinForms + WebView2，但要做三件事：
   - 把 `net8.0-windows` **改回 .NET Framework 4.8（net48）** —— .NET 6/7/8 的官方支持 OS 都不含 Win7（最低 Windows 10 1607）。这是硬门槛，现在这版 LinkBotsCs 在 Win7 上根本起不来；
   - WebView2 Runtime 改用 **Fixed Version 109.0.1518.78** 随包分发（Evergreen 在 Win7 上没有/不会更新到 109 以上）；
   - 壳里用 `AddScriptToExecuteOnDocumentCreatedAsync` 注入 JS polyfill，并给 CSS 做 109 的回退（或把前端升到 0.3.0-rc.4 重新验）。
   如果接受不了前端兼容补丁的成本，**唯一能让 DSH 前端“跑满”的 Win7 方案仍然是 Electron**（本仓 dsh-win7 的 44.2.0 补丁版 = Chromium 152）。

## 二、候选方案对照表

| 方案 | Win7 | 内核（版本） | 运行体积 | 许可证 | 维护状态 |
|---|---|---|---|---|---|
| WinForms/WPF + WebView2 **Evergreen** | ✗ | Chromium（随 Edge 滚） | 0（系统自带） | 免费 | 活跃，但官方支持 OS 已不含 Win7（只列 Win10 1709+/Win11） |
| WinForms/WPF + WebView2 **Fixed Version 109.0.1518.78** | ✓ 最后一个支持 Win7 的版本 | Chromium 109.0.1518.78 | nupkg 207,705,724 B，解压 **465,105,244 B / 170 个文件**（msedge.dll 240,089,032 B） | Microsoft（包内 LICENSE.txt = BSD-3 文本） | 停更（2023-02-02 之后无更新） |
| CEF 109.1.18（Chromium 109.0.5414.120） | ✓ | Chromium 109 | 官方 index：standard 272,236,687 B / minimal 168,318,857 B | BSD（CEF）；CefSharp 同 | 停更（CEF 110 起不支持 Win7） |
| CefSharp.WinForms 109.1.110 | ✓（net452 / net462） | 同上 | 包本身 197,295 B + CEF 二进制 | BSD | 停更 |
| Chrome（本机已装 108）`--app` / CDP | ✓（109 是最后一个 Win7 版） | Chromium 108/109 | 0（用户已装） | — | 已停更 |
| Electron 44.2.0（本仓补丁版，dsh-win7 现用） | ✓（已做到） | **Chromium 152.0.7977.76** | ~200 MB 级 | MIT | 活跃（自己维护补丁） |
| Tauri v2 | 官方 prerequisites 写 “Windows 7 and later”，但 Windows 上依赖 WebView2 → 只能配 Fixed 109 | Chromium 109（WebView2） | 壳 ~几 MB + fixed runtime 约 +180 MB | MIT/Apache | Rust 1.78 起 tier1 目标最低 Win10，Win7 只有 tier3（`x86_64-win7-windows-msvc`，需自己编） |
| Sciter | ✓（官网报价页在售） | **自有引擎**（非 Chromium） | 几 MB | 商业：Indie $310 终身 / Indie+ $620 | 商业维护 |
| miniblink（weolar/miniblink49） | ✓（README：支持 Windows XP 与 npapi） | 仓库里是 49 内核；108 内核（与华为欧拉 liteview 合作开源）、132 内核见 releases | 单文件、很小 | 开源（附商业支持渠道） | 作者全职维护中 |
| WinUI / UWP | ✗（Win10+） | — | — | — | — |
| NW.js 等 Chromium 壳 | ✗（同 Electron 级，且 >=110 不支持 Win7） | — | — | — | — |

> 说明：CeF/WebView2/Chrome 的 109 都是同一个 Chromium 109 内核，前端兼容性结论可通用。

## 三、重点核实

### 3.1 Win7 的 Chromium 天花板是 109（来源）

- Microsoft Edge 支持的操作系统（当前页）**只列 Windows 10 1709+ / Windows 11 / Server 2016+**，没有 Win7/8.1（Win7 已被移除）：
  <https://learn.microsoft.com/en-us/deployedge/microsoft-edge-supported-operating-systems>
- Edge 稳定版归档发行说明里 109 的最后一个是 **109.0.1518.78（2023-02-02）**，再往后是 110 起：
  <https://learn.microsoft.com/en-us/deployedge/microsoft-edge-relnote-archive-stable-channel>
- WebView2 的分发文档：Fixed Version 二进制 “over 250 MB” 且“只提供最新和第二新的两个大版本下载，要长期使用请自行存档”：
  <https://learn.microsoft.com/en-us/microsoft-edge/webview2/concepts/distribution>
- CEF 构建索引（<https://cef-builds.spotifycdn.com/index.json>，windows64 共 1260 个 build）：最低 Chromium 51，**109 的最后一个 build 是 `cef_binary_109.1.18+gf1c41e4+chromium-109.0.5414.120`（2023-02-02）**，之后 110+ 不再支持 Win7。
- Chrome：谷歌 2022-12 宣布 Chrome 109 是最后一个支持 Win7/8.1 的版本（110 起不支持）。目标机的 Chrome 是 **108**，在“最后可用”之内。
- Electron 版本↔Chromium（<https://releases.electronjs.org/releases.json>）：44.2.0 → **Chrome 152.0.7977.76** / Node 24.20.0；44.11.5 → Chrome 152.0.7977.169。

### 3.2 实测：WebView2 109 跑 DSH Web 前端

**拿到的 109 运行时**：NuGet `WebView2.Runtime.X64` 109.0.1518.78（第三方 ProKn1fe 打包的**微软 Fixed Version 运行时**，不是官方下载页——官方下载页只留最新两个大版本）。
- nupkg 207,705,724 B → 解压 465,105,244 B / 170 文件；
- `msedgewebview2.exe` FileVersion/ProductVersion = **109.0.1518.78**；
- 依赖 `Microsoft.Web.WebView2` SDK 1.0.1293.44；LICENSE.txt 是微软的 BSD-3 文本。

**用 WebView2 SDK 1.0.1108.44（就是 LinkBotsCs `lib\WebView2` 里那份）写了个小宿主**，`CoreWebView2Environment.CreateAsync(runtimeDir, userData)` 指到 109 目录，加载本地 DSH Web（`http://127.0.0.1:47311/?token=…`，DSH 0.2.2-rc.5）：

| 检查项 | 结果 |
|---|---|
| `Environment.BrowserVersionString` | 109.0.1518.78（UA `Chrome/109.0.0.0 … Edg/109.0.1518.78`） |
| 直接打开 DSH 页面 | `Uncaught TypeError: Promise.withResolvers is not a function`；`AbortSignal.any is not a function` |
| 注入 polyfill 后 | 错误清空（errors=[]），界面渲染完整，`新建 Bot` 菜单能开 |
| `CSS.supports('color: color-mix(...)')` | false |
| `CSS.supports('color: light-dark(...)')` | false |
| `CSS.supports('top: anchor(bottom)')` | false（`anchor-name`/`position-anchor` 同） |
| `@starting-style` | 不支持 |
| `:has()` / `dvh` / `backdrop-filter` / `structuredClone` / `Array.at` / `checkVisibility` / `ResizeObserver` | true（这些 109 有） |
| `Array.prototype.toSorted` / `Promise.withResolvers` / `RegExp v` 标志 | false |

**DSH 0.2.2-rc.5 前端 bundle 里这些特性的出现次数**（扫描 `dsh-web-frontend/dist/assets` 的 CSS/JS）：

```
CSS color-mix() 10   light-dark() 2   anchor() 18   anchor-name 1   position-anchor 2
CSS @starting-style 1   :has() 18   dvh 8   scrollbar-gutter 1
JS  Promise.withResolvers / AbortSignal.any（运行时错误，见上）
```

**菜单定位实测**：109 下 `anchor()` 不支持，但 `新建 Bot` 下拉菜单仍落到了触发器下方（gap≈6px，`position:absolute` 兜底），截图正常；依赖锚点定位的弹层/子菜单会退化，需要逐项走查。

### 3.2b 实测：用 dsh-win7 的 0.3.0 内核（`out\host-web-0.3.0-rc.3`）再测一遍

前面 3.2 测的是 `D:\LinkBots` 里的 0.2.2-rc.5 运行时。又用 dsh-win7 仓库的 0.3.0 内核（`out\host-web-0.3.0-rc.3`，`@deepseek-ai/dsh` 0.3.0-rc.3；`dsh-web-frontend` 产物 `index-DhwETCdw.js` 459,556 B / `index-B-Ft6Qw2.css` 4,242 B，与 npm 的 0.3.0-rc.4 前端同名同 hash）复测，起 `dsh web` 后同样用 109 固定版加载：

| 检查项 | DSH 0.2.2-rc.5 | DSH 0.3.0-rc.3 |
|---|---|---|
| 无 polyfill 打开 | `Promise.withResolvers is not a function` + `AbortSignal.any is not a function` | 同样两个错：`Promise.withResolvers is not a function`（页面加载）、`AbortSignal.any is not a function`（`session-status` 同步、`sidebar.panellist.trailing` 槽位 crash），页面卡在「加载中…」，侧栏显示「还没有 Bot」 |
| 注入 polyfill 后 | 正常渲染、菜单可开 | 正常渲染、菜单可开、无 console 错误（errors=[]） |
| CSS color-mix / light-dark / anchor / @starting-style | 有（10 / 2 / 18+2 / 1 处），109 全不支持 | **0 处**（0.3.0 前端已换掉这些 CSS） |
| `:has()` / `dvh` 等 109 已具备的 | 支持 | 支持 |

- **0.3.0 内核的结论**：CSS 兼容问题在 0.3.0 里已经没有了；**但 JS 仍要 polyfill** —— `Promise.withResolvers`、`AbortSignal.any` 在 0.3.0-rc.3 的浏览器端 bundle 里仍被使用（如 `@deepseek-ai/dsh-api-gateway/lib/client.browser.js`、`dsh-api-session-controller/lib/client.js`），所以「换 0.3.0 前端就天然没问题」的说法不成立。
- 0.3.0 下 109 的兼容面 = 只需两个 JS polyfill（`Promise.withResolvers`、`AbortSignal.any`，外加按需 `toSorted`/`Object.groupBy` 等），不用再补 CSS。
- 截图：`evidence\dw3-webview2-109-030-nopoly.png`（无 polyfill：加载中）、`evidence\dw3-webview2-109-030-polyfill.png`（加 polyfill：正常界面）。

**Win7 API 静态导入扫描**（对 109 运行时 41 个 PE 文件）：
- 出现 `api-ms-win-crt-*`（UCRT）→ Win7 需要 UCRT（KB2999226，VC++ 2015–2022 运行库会带）；
- `vccorlib140.dll` / `notification_helper.exe` 导入 `api-ms-win-core-winrt-*`（Win7 没有 WinRT）→ 静态检查会报，是否影响主流程要真机验证（大概率只影响通知路径）；
- 没有其它 Win8+/Win10 专属 API（`QueryThreadCycleTime`、`SetFileInformationByHandle` 是 Vista 就有的）。

### 3.3 能不能用本机已装的 Chrome 当内核

- **不能当控件嵌入**：Chrome 不提供可嵌入的 WebView 接口（只有 WebView2 / CEF 这类）。可做的只有：
  1. `chrome.exe --app=<dsh web url> --user-data-dir=<独立目录> --window-size=...` → 一个无地址栏的独立窗口，和 WinForms 壳是两个窗口；壳拿不到“嵌入”，也没法自绘标题栏/做 JS↔C# 互通；可以加 `--remote-debugging-port` 用 CDP 控制（切页/截图/执行 JS），但那是自动化通道，且开调试端口有安全面。
  2. 用 Win32 `SetParent` 把 Chrome 窗口塞进 WinForms 面板——不受支持，DPI/焦点/输入易碎，Chrome 每次更新都变，不建议。
- **Win7 上 Chrome 的版本上限就是 109**（目标机 108 已在范围内）。它是 2023 年初的引擎：**已停更、无安全补丁**，且与 WebView2 109 同代，第 3.2 节的前端兼容问题它一样有。
- Chrome 默认会自动升级，Win7 上到 109 就停；目标机停到 108 可能是没更新。

### 3.4 体积 / 成本

- WebView2 Fixed 109：压缩 207.7 MB → 解压 465.1 MB / 170 文件。
- CEF 109：standard 272.2 MB / minimal 168.3 MB（tar.bz2）。
- Tauri 的 `webviewInstallMode: fixedRuntime` 官方说安装包约 +180 MB。
- LinkBotsCs 现行安装包 66.6 MB（不含 WebView2）；Electron 版走的是「app.asar ~38 KB + dsh-runtime 7z ~147 MB」那套。
- **“轻量”要打个折扣**：WebView2 Fixed 109 解压后比 Electron 的 Chromium 小不了太多，真正省的是“不用自己编译/补丁 Chromium”。若只看壳进程，Tauri/WinForms 壳本身几 MB。

## 四、结合 LinkBotsCs 的推荐方案

**现状**（代码依据）：`src/LinkBotsCs/LinkBotsCs.csproj` → `TargetFramework=net8.0-windows`、`UseWindowsForms`、引用 `lib\WebView2` 的 WebView2 SDK **1.0.1108.44**（nupkg 里带 `lib/net45` 与 `lib/netcoreapp3.0` 两份）；`MainForm` 用 `WebView2` 控件，`DshHost` 起 `node.exe … @deepseek-ai/dsh/lib/bin.js --profile linkbot --port … --no-open`，从 stdout 读带 token 的 URL。

**硬门槛（先解决）**

| # | 问题 | 事实 | 处理 |
|---|---|---|---|
| 1 | `.NET 8` 不支持 Win7 | .NET 8/7/6 的 supported-os 表 Windows 最低是 10 1607（<https://github.com/dotnet/core/blob/main/release-notes/8.0/supported-os.md>） | 改回 **net48**（.NET Framework 4.8 支持 Win7 SP1）；SDK 有 net45 程序集，net48 可直接用 |
| 2 | WebView2 Evergreen 在 Win7 上没有/不更新 | Edge 支持 OS 表已不含 Win7 | 用 **Fixed Version 109.0.1518.78**，`CoreWebView2Environment.CreateAsync(browserExecutableFolder: …)` 指定目录 |
| 3 | Chromium 109 跑不动现在的 DSH 前端 | 见 3.2 / 3.2b 实测：0.2.2 缺 CSS 特性 + 2 个 JS API；0.3.0 只缺 2 个 JS API | 壳里 `AddScriptToExecuteOnDocumentCreatedAsync` 注入 polyfill（`Promise.withResolvers`、`AbortSignal.any`）即可让 0.3.0 前端在 109 正常渲染；对 0.2.2 还要加 color-mix/light-dark/anchor/@starting-style 的 CSS 回退 |
| 4 | 109 已停更 3 年 | 2023-02-02 后无更新 | 接受安全风险（DSH 只加载本机 127.0.0.1 页面，暴露面主要在本地内容）；在 README 写明 |

**推荐顺序**
1. **主推**：LinkBotsCs → net48 + WebView2 Fixed 109 + JS polyfill。用 0.3.0 内核时只需 polyfill（`Promise.withResolvers`、`AbortSignal.any`）两行注入即可在 109 正常渲染；如仍用 0.2.2 前端还要补 CSS 回退。壳体积基本不变，只多 207 MB 压缩（465 MB 解压）的固定运行时。
2. **备选（要“跑满”现代前端时）**：Electron 44.2.0 补丁版（本仓 dsh-win7 已做到，Chromium 152）——重，但唯一不用前端兼容补丁的方案。
3. **零体积降级**：本机 Chrome 108 `--app` 起独立窗口 + WinForms 只做启动器/托盘。缺点：不能嵌入、无 IPC、引擎 109 同样要兼容补丁、停更。
4. **不建议**：CEF 109（CefSharp 109.1.110 可行但同样 Chromium 109，还多带 ~250 MB，没比 WebView2 多出优势）；Sciter / miniblink（引擎不是 Chromium，DSH 的 React 前端跑不了，要重写 UI）。

**风险清单**
- Chromium 109 已停更 → 安全风险 + 以后 DSH 前端再加新特性会越来越难。
- Fixed Version 不自动更新，必须跟版本发；官方下载页只留最新两个大版本，**109 需提前存档**（NuGet `WebView2.Runtime.X64` 109.0.1518.78 是第三方重打包，长期可用性不如微软官方）。
- `vccorlib140.dll` / `notification_helper.exe` 导入 WinRT API（Win7 没有），静态导入检查会报，需真机确认不影响主流程。
- Win7 前置条件同 dsh-win7：SP1 x64、KB4474419（SHA-2）、KB2533623、VC++ 2015–2022 运行库（带 UCRT）、可选 KB2670838（GPU 加速）。

## 五、真机验证步骤（待执行）

> 本机没有 Win7 虚机，下面没有跑过；请按序执行并留截图/命令输出。

1. 准备 Win7 SP1 x64 虚机/实机，装 dsh-win7 README 列的必装更新（SP1、KB4474419、KB2533623、VC++ 14.44 运行库；可选 KB2670838）。
2. 取 WebView2 Fixed Version 109.0.1518.78（`WebView2.Runtime.X64` 109.0.1518.78 nupkg 或存档的 .cab），解压到 `app\WebView2\`；核对 `msedgewebview2.exe` 版本 = 109.0.1518.78 并记录 sha256。
3. 用 net48 的 WebView2 宿主（或改后的 LinkBotsCs）`CreateAsync(browserExecutableFolder: <该目录>)` 启动；打印 `Environment.BrowserVersionString`，应为 `109.0.1518.78`。
4. 加载 DSH Web（token URL）：确认能起、界面渲染；记录 console 错误（应看到 withResolvers/AbortSignal.any）。
5. 注入 polyfill 复测：菜单、输入框、发消息界面可用；抓截图。用 `CSS.supports` 复核 3.2 那张表。
6. 静态导入检查：`scripts\check-win7-rtm-imports.ps1 -Root <app 目录>`；人工确认 vccorlib140/notification_helper 是否影响。
7. 安装包体积/安装时长复测（+207 MB 压缩；解压 465 MB）。
8. **对照基线**：同机用 dsh-win7 的 Electron 44.2.0 版（Chromium 152）跑同一页面，确认“前端兼容问题”只出现在 109 路线上。

## 六、证据与来源

**本机实测（2026-12-20，Windows 11 22631）**
- 本机 Chrome 141.0.7390.77（`C:\Program Files\Google\Chrome\Application\chrome.exe`）；WebView2 Evergreen 158.0.4370.61（`HKLM\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\Clients\{F3017226-…}`）；dotnet 8.0.405。
- 目标机 Win7 的 Chrome：用户告知为 **108**。
- 被测前端：`D:\LinkBots\app\resources\dsh-runtime\node_modules\@deepseek-ai\dsh-web-frontend`（package.json version 0.2.2-rc.5，`dist/assets/index-Ciz7DZxv.js` 1,093,870 B、`index-CSAdOBx6.css` 92,252 B）。
- WebView2 109：`WebView2.Runtime.X64` 109.0.1518.78 nupkg → 解压 465,105,244 B / 170 文件；`msedgewebview2.exe` 109.0.1518.78；`msedge.dll` 240,089,032 B。
- 三个实测小程序（WebView2 宿主 + 特征探针、UI 探针、菜单定位探针）与日志/截图在本次任务的临时目录 `tmp\`（未入库）；截图存本目录 `evidence\`：
  - `evidence\dw3-webview2-109-no-polyfill.png` —— WebView2 109 直接打 DSH 0.2.2 页面（无 polyfill，控制台报 withResolvers / AbortSignal.any）
  - `evidence\dw3-webview2-109-with-polyfill.png` —— 注入 polyfill 后，界面渲染 + 菜单可开
  - `evidence\dw3-webview2-109-menu.png` —— `新建 Bot` 菜单在 109 下的位置（gap≈6px 兜底生效）
  - `evidence\dw3-webview2-109-030-nopoly.png` —— DSH 0.3.0-rc.3 内核在 109 下无 polyfill：卡在「加载中…」
  - `evidence\dw3-webview2-109-030-polyfill.png` —— DSH 0.3.0-rc.3 内核在 109 下加 polyfill：正常
- 0.3.0 内核：`E:\dsbot-work\dsh-win7-git\out\host-web-0.3.0-rc.3`（`@deepseek-ai/dsh` 0.3.0-rc.3）；起法：`node node_modules\@deepseek-ai\dsh\lib\bin.js --profile linkbot --port 47411 --no-open`（DSH_HOME 用复制的 linkbot profile）；`dsh-web-frontend` 0.3.0-rc.3 的 dist 与 npm 0.3.0-rc.4 前端同名同 hash（`index-DhwETCdw.js` 459,556 B）。
- 0.3.0 里 `Promise.withResolvers` / `AbortSignal.any` 来自浏览器端 client bundle（如 `@deepseek-ai/dsh-api-gateway/lib/client.browser.js`、`dsh-api-session-controller/lib/client.js`、`dsh-api-terminal-controller/lib/client.js`）。

**外部来源**
- Edge 支持的操作系统：<https://learn.microsoft.com/en-us/deployedge/microsoft-edge-supported-operating-systems>
- Edge 稳定版归档发行说明（109.0.1518.78，2023-02-02）：<https://learn.microsoft.com/en-us/deployedge/microsoft-edge-relnote-archive-stable-channel>
- WebView2 分发文档（Fixed Version >250MB、只留最新两个大版本）：<https://learn.microsoft.com/en-us/microsoft-edge/webview2/concepts/distribution>
- WebView2 Evergreen vs Fixed：<https://learn.microsoft.com/en-us/microsoft-edge/webview2/concepts/evergreen-vs-fixed-version>
- WebView2 Runtime 109 发行说明：<https://learn.microsoft.com/en-us/microsoft-edge/webview2/release-notes/runtime/109>
- NuGet WebView2.Runtime.X64（109.0.1518.78）：<https://www.nuget.org/packages/WebView2.Runtime.X64/109.0.1518.78>（API：<https://api.nuget.org/v3-flatcontainer/webview2.runtime.x64/index.json>）
- CEF 构建索引：<https://cef-builds.spotifycdn.com/index.json>（109.1.18 / chromium 109.0.5414.120）
- CefSharp.WinForms 109.1.110（net452 / net462）：<https://www.nuget.org/packages/CefSharp.WinForms/109.1.110>
- Electron 版本与 Chromium 对应：<https://releases.electronjs.org/releases.json>（44.2.0 → Chrome 152.0.7977.76）
- .NET 8 / 7 / 6 supported OS（Windows 最低 10 1607）：<https://github.com/dotnet/core/blob/main/release-notes/8.0/supported-os.md>
- Rust 1.78 起 Windows 最低 Win10、Win7 为 tier3：<https://blog.rust-lang.org/2024/02/26/Windows-7/>
- Tauri v2 前置条件（Windows 7 and later，Windows 上用 WebView2）：<https://v2.tauri.app/start/prerequisites/>；fixedRuntime：<https://v2.tauri.app/distribute/windows-installer/>
- MDN 浏览器兼容数据（color-mix Chrome 111、light-dark 123、anchor()/anchor-name 125、position-anchor 125、@starting-style 117、:has 105）：<https://github.com/mdn/browser-compat-data>（<https://developer.mozilla.org/en-US/docs/Web/CSS/color_value/color-mix>）
- miniblink 仓库：<https://github.com/weolar/miniblink49>（README：支持 Windows XP；仓库 49 内核，108 内核与华为欧拉 liteview 合作开源，132 内核见 releases）
- Sciter 价格：<https://sciter.com/prices/>（Indie $310 终身 / Indie+ $620）
