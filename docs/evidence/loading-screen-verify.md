# 启动加载页美化验证（issue #8）

> 日期：2026-12-20 · 机器：本机 Windows 11 22631 x64 · 安装：`D:\LinkBots-win7-ui`（ASCII 路径）

## 1. 改前

DSH 前端自己的全屏加载态：白底，「正在加载设置…」贴在窗口最上方，其余空白，与壳的启动页风格割裂。

- 截图：`docs/evidence/installed/loading-before.png`
- 实测 DOM：`div.U23Wba_onboardingOverlay`（fixed, 白底）> `div.U23Wba_onboardingStage`（flex, justify-content:center）> `div[role=status]`（高度撑满整页 → 文案落在顶部）

## 2. 改后

新增注入脚本 `inject/loading-screen.js`（随 `PageInjection.InitScript` 注入），只在「overlay 里只有一个 `[role=status]`」的 loading 态生效（`:has()` 精确限定，不碰其它 onboarding 页面）：

- 背景改为启动页同款 `#0f1115`，文案 `#98a1b3`、14px/1.6，水平+垂直居中；
- 加同款 56px `LB` 标记和 3px 不确定进度条（`background-position` 动画）；
- 深色背景下窗口控制按钮改为 `#e8ebf2`，不再「消失」。

- 截图：`docs/evidence/installed/loading-after.png`
- 参考页（壳的启动页）：`docs/evidence/installed/loading-reference-boot.png`

## 3. 测试

- `tests\inject.test.mjs` 新增 6 项：脚本在 VM 里执行后安装且只安装一个 `#__linkbot-loading-screen` 样式、包含 `_onboardingOverlay` 与 `#0f1115`、包含居中规则、选择器只命中 loading 态。
- `tests\LinkBots-win7.Tests` 新增断言：`InitScript` 含 `__linkbot-loading-screen`。
- `scripts\test.ps1` 全过（C# / inject / factory / WebView2 / DW-6 / 卸载 / 解压重试）。

## 4. 采集方法

真机启动安装版壳，开 `WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS=--remote-debugging-port=...`，用 CDP 在页面切换时轮询 `body.innerText` 并在文案出现时抓 `Page.captureScreenshot`（脚本 `tmp\frames.mjs`），因此改前/改后都是真实 LinkBots 窗口里的实际加载态，不是夹具页面。
