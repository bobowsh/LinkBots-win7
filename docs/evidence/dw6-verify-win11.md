# DW-6 验证记录：砍 LibreOffice + officecli，修卸载残留（issue #4）

> 日期：2026-12-20 · 机器：本机 Windows 11 22631 x64（已装 .NET Framework 4.8、WebView2 Evergreen 158）
> 交付：`LinkBots-0.3.0-rc.3-Setup.exe`（267,971,318 B，sha256 `49f35178b448dffa6d192a1e52d432e4e6b71f7399dac101eef2730020d4128f`）

## 1. 减重范围与实测体积

| 项目 | 改前 | 改后 | 差值 |
|---|---|---|---|
| 主安装包 | 321,388,283 B（306.5 MB） | 267,971,318 B（255.6 MB） | **−50.9 MB（−16.6%）** |
| 未压缩 app 树 | 1,628.0 MB / 30,190 文件 | 979.9 MB / 29,138 文件（安装后） | **−648 MB 量级**（含 WebView2 移出 app 树的口径差异，见下） |
| LibreOffice 三件套 | 原生 189.9 MB + 本体 3.8 MB（本包无 WASM） | 0 | −193.7 MB（未压缩） |
| officecli | `app\officecli` 约 11.5 MB | 0 | −11.5 MB（未压缩） |

> 说明：改前 staged app 1,628 MB 里还含 `WebView2\`（约 444 MB，本就不进 payload），安装后 app 为 979.9 MB；口径以「主安装包字节数」为准。

## 2. 测试

`powershell -ExecutionPolicy Bypass -File scripts\test.ps1` → 全部通过：
C# 131 / inject 51 / factory-seed 18 / LibreOffice+改名 21 / 卸载清理 22，`node --check` 全过。

`scripts\verify-runtime.ps1 -AppDir dist\stage\app` → **52 passed, 0 failed**，其中新增：
- `DW-6: removed @deepseek-ai\libreoffice-kit-win32-x64` / `-wasm` / `-kit`（三件套均不存在，WASM 也删，杜绝静默回退）
- `DW-6: dsh-office-kit provider kept for a clean "unavailable" tool result`
- `DW-6: officecli tool removed` / `officecli skill removed`

## 3. 静默安装（干净目录）

```
LinkBots-0.3.0-rc.3-Setup.exe /S /D=D:\LinkBots-win7-accept
```

- 退出码 **0**，76.7 s；无窗口/弹窗。
- 安装后：`app` 29,138 文件 / 979.9 MB；`data` 778 文件 / 16.5 MB；**0 个 .pdb**。
- 安装后 `verify-runtime.ps1 -AppDir D:\LinkBots-win7-accept\app` → **52 passed, 0 failed**。
- `answer-me-with-html`：7 个出厂技能中可见，`am.mjs --version` = **0.6.5**。
- 确认不存在：`app\officecli`、`libreoffice-kit*`、`data\skills\officecli`。

## 4. 界面（真机截图）

- 启动 `D:\LinkBots-win7-accept\app\LinkBots.exe`，Host 输出 `dsh web: http://127.0.0.1:23348/?token=<hidden>`（token 已脱敏）。
- 截图 `docs/evidence/installed/dw6-final-bots.png`：真实 LinkBots 窗口，Bots 面板正常显示团队（LinkBot研发组 / 通用开发组 / 运维组）与新建 Bot 入口，插件渲染正常，无报错。
- 不因缺 officecli / LibreOffice 报错：页面正常进入 Bots，控制台无相关异常。

## 5. 卸载（重点修复项）

### 根因
用户反馈「卸载后 D 盘目录没删干净」。实测复现：卸载器退出码 0、注册表两项都删除，但安装目录 30,807 个文件一个不少。用独立 NSIS 探针只做 `RMDir /r` 删同一目录，**NSIS 自身报错并留下整棵树**（`data`、`dsh-runtime`、`primary-runtime`、`pwsh` 各子树都一样）。排除：文件锁、长路径(>260)、保留名、junction/reparse、只读、ACL、权限——逐项检查均为 0/正常。

另一个隐患：卸载段兜底用 `"$EXEDIR\.."`，但 NSIS 卸载器的 `$EXEDIR` 是临时副本目录 `~\nsuX.tmp`，不是安装目录；注册表读不到时会指向 `%TEMP%`，有误删风险。

### 修复
1. 删除改由随包 `app\install\remove-tree.ps1` 完成：`Remove-Item -Recurse -Force`（支持深路径，`\\?\` 前缀）+ 只读属性清理 + 重试；失败时输出 `LEFTOVER:` 并 `exit 1`，不再静默成功。NSIS `RMDir /r` 保留为兜底。
2. 删除前校验目标目录确实含 `app\LinkBots.exe`；否则不删，只清快捷方式/注册表，避免误删无关目录。兜底路径改为「注册表 InstallDir → 卸载器所在目录的父目录 → 注册表 InstallLocation」，不再用 `$EXEDIR\..` 当兜底。
3. 进程清理移入 `remove-tree.ps1`：按**进程自身可执行文件路径**是否位于安装目录来匹配（LinkBots.exe / node.exe / msedgewebview2.exe / dsh-cua-windows.exe / python.exe / pwsh.exe），绝不按命令行文本匹配（否则会误杀只在参数里提到该路径的调用方）。

### 真机验证（卸载时壳仍在运行）

```
D:\LinkBots-win7-accept\app\uninstall.exe /S
```

- 退出码 **0**，24.5 s。
- 卸载后：安装目录、`%APPDATA%\LinkBots-win7`、`HKCU\Software\LinkBots-win7`、卸载注册表项、桌面/开始菜单快捷方式 —— **全部不存在**；无残留进程。
- 对照：修复前同一操作留下 30,807 文件 / 1.2 GB；修复后 helper 直接处理真实残留树 30,807 文件 / 1.2 GB，16.7 s 删净、退出码 0。

## 6. 其它复核

- dsh-runtime 循环依赖/重复打包核查：0 个 reparse point（无循环/无 junction），9 组「同包多份」均为 npm 版本共存（zod 4.6.6/4.6.7 等，版本不同不能安全删），不属于可减重的重复打包。
- 安装包更名：`LinkBots-win7-Setup.exe` → `LinkBots-0.3.0-rc.3-Setup.exe`（去掉 win7、带内核版本号）。

## 7. 审查反馈修复（PR #5 / #6 review）

- **#5 需改（进程清理仍按命令行匹配）**：删除 NSIS 里旧的内联 kill（它按 `CommandLine.IndexOf` 匹配，且在 helper 之前执行，有误杀调用方风险）；进程清理统一由 `remove-tree.ps1` 按**可执行文件路径前缀**（带尾部反斜杠，避免同前缀目录过匹配）完成。
- **#6 需改（跳过随包 Fixed 后「Evergreen 失败回退 Fixed」不成立）**：不再声称无条件回退。现在 Evergreen 初始化失败时，本机有 Fixed 109 就回退；若安装时已跳过随包安装（本机无 109），则抛出明确错误并提示运行发布目录的 `WebView2-Fixed-109.0.1518.78-Setup.exe`。README 与 DW-5 证据文档已按此修正，并注明 4.2 的验证是在已有 Fixed 的机器上取的。
- **次要项**：`$EXEDIR\..` 兜底（实际指向 %TEMP%）已删除，改为从卸载器自身目录的父目录解析；`remove-tree.ps1` 即使安装树删不净也会继续清理 %APPDATA%，最后统一以 `exit 1` 报告；NSI 增加 BOM 回归单测（makensis 需要 UTF-8 BOM）。

## 8. 修复后复验（同一台 Win11）

- 重建后主包 sha256 ` 4b7f68f8546b6abaefc298725872ab7461579cc4dcfea1a0fb2ecbd341f26dba `。
- 单测：C# 150 / inject 51 / factory 18 / WebView2 18 / DW-6 25 / 卸载 28，全过；verify-runtime 52/0。
- 端到端：` /S ` 安装退出码 0、0 个 .pdb；启动壳（PID 存活）后 ` uninstall.exe /S ` 退出码 0；安装目录、` %APPDATA%\LinkBots-win7 `、两项注册表、桌面快捷方式全部无残留，无残留进程。
