; LinkBots-win7 NSIS installer.
;
; Installs the WinForms shell (net45) + the DSH 0.3.0-rc.3 runtime patched by dsh-win7
; (Win7-patched node.exe under primary-runtime, win7-runtime-overlay, Python, pwsh) + WebView2 Fixed Version
; 109.0.1518.78 + the LinkBots factory payload. Layout: install root <root>, with
;   <root>\app  - LinkBots.exe and its files (runtime\, factory\, boot\)
;   <root>\data - the DSH home (the shell's default DSH_HOME)
;
; Prerequisite: .NET Framework 4.5 (not preinstalled on Windows 7; Release >= 378389 under
; HKLM\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full). When missing, the bundled offline
; installer NDP451-KB2858728-x86-x64-AllOS-ENU.exe runs silently (/q /norestart). Installing it
; needs administrator rights: run this setup elevated (or from an administrator account) on a
; machine without .NET 4.5+.
;
; The payload travels as ONE 7z archive (built by scripts\build-installer.ps1) and is unpacked with
; the bundled 7za.exe: NSIS extracting tens of thousands of small files one by one is very slow,
; while one 7z archive is a single copy plus a fast multi-threaded unpack.
;
; Staged by the build script:
;   <stage>\payload.7z   -> $PLUGINSDIR\payload.7z   (the whole install tree: app\...)
;   <stage>\7za.exe      -> $PLUGINSDIR\7za.exe

Unicode true
!include "MUI2.nsh"
!include "LogicLib.nsh"
!include "WordFunc.nsh"   ; ${VersionCompare}: compare the system WebView2 pv with the bundled version

!ifndef STAGE_DIR
  !define STAGE_DIR "..\dist\stage"
!endif
!ifndef OUT_FILE
  !define OUT_FILE "..\dist\LinkBots-0.3.0-rc.3-Setup.exe"
!endif
; The app icon (assets\LinkBots.ico): the installer/uninstaller window icon and the shortcuts' icon.
!ifndef ICON_FILE
  !define ICON_FILE "${__FILEDIR__}\..\assets\LinkBots.ico"
!endif
; Separate packages shipped BESIDE the Setup exe (not embedded in it): the .NET Framework 4.5
; offline installer and the WebView2 Fixed Version 109 installer .exe. The installer only runs
; them when the target machine does not have them yet.
!define NDP_NAME "NDP451-KB2858728-x86-x64-AllOS-ENU.exe"
!define WEBVIEW2_VERSION "109.0.1518.78"
!define WEBVIEW2_PACKAGE "WebView2-Fixed-${WEBVIEW2_VERSION}-Setup.exe"
!define WEBVIEW2_SHARED "$LOCALAPPDATA\WebView2\${WEBVIEW2_VERSION}"
; EdgeUpdate client id whose "pv" holds the installed (Evergreen) WebView2 version.
!define WEBVIEW2_CLIENT_KEY "SOFTWARE\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}"

!define APP_NAME "LinkBots-win7"
!define APP_VERSION "0.1.0"
; .NET Framework 4.5 release key (4.5 or newer satisfies the shell).
!define NET45_RELEASE 378389
; The uninstall helper: deletes the install tree. NSIS's own `RMDir /r` fails on this tree (it reports
; an error and leaves ~30k files behind), so the deletion is done by PowerShell, which handles the
; deep paths; NSIS's RMDir stays as the fallback. The helper script is shipped in the payload
; (app\install\remove-tree.ps1) and written to a temp file at uninstall time.
!define REMOVE_TREE_NAME "remove-tree.ps1"

Name "${APP_NAME}"
OutFile "${OUT_FILE}"
; Per-user install, no elevation for the app itself: a silent /S install runs unattended without a
; UAC prompt when the prerequisite is already present. The .NET 4.5 installer (only when missing)
; needs administrator rights.
InstallDir "$LOCALAPPDATA\LinkBots-win7"
InstallDirRegKey HKCU "Software\LinkBots-win7" "InstallDir"
RequestExecutionLevel user
ShowInstDetails nevershow
ShowUnInstDetails nevershow

!define MUI_ICON "${ICON_FILE}"
!define MUI_UNICON "${ICON_FILE}"

!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"
!insertmacro MUI_LANGUAGE "SimpChinese"

Var RebootNeeded

; Returns 1 only when the input is a dotted numeric version (digits and dots, at least one digit).
; A malformed registry pv must never be treated as "newer" and skip the bundled Win7 fallback.
Function IsDottedVersion
  Exch $0
  Push $1
  Push $2
  Push $3
  StrCpy $1 0
  StrCpy $3 0
  isdv_loop:
    StrCpy $2 $0 1 $1
    StrCmp $2 "" isdv_done
    StrCmp $2 0 isdv_digit
    StrCmp $2 1 isdv_digit
    StrCmp $2 2 isdv_digit
    StrCmp $2 3 isdv_digit
    StrCmp $2 4 isdv_digit
    StrCmp $2 5 isdv_digit
    StrCmp $2 6 isdv_digit
    StrCmp $2 7 isdv_digit
    StrCmp $2 8 isdv_digit
    StrCmp $2 9 isdv_digit
    StrCmp $2 . isdv_next
    goto isdv_bad
  isdv_digit:
    IntOp $3 $3 + 1
  isdv_next:
    IntOp $1 $1 + 1
    goto isdv_loop
  isdv_done:
    ${If} $3 > 0
      StrCpy $0 1
    ${Else}
      StrCpy $0 0
    ${EndIf}
    goto isdv_end
  isdv_bad:
    StrCpy $0 0
  isdv_end:
  Pop $3
  Pop $2
  Pop $1
  Exch $0
FunctionEnd

Section "LinkBots-win7" SecInstall
  SectionIn RO
  SetDetailsPrint none
  StrCpy $RebootNeeded 0

  ; ---- prerequisite: .NET Framework 4.5 (or newer) ----
  StrCpy $0 ""
  SetRegView 64
  ReadRegDWORD $0 HKLM "SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full" "Release"
  ${If} $0 == ""
    SetRegView 32
    ReadRegDWORD $0 HKLM "SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full" "Release"
    SetRegView 64
  ${EndIf}
  ${If} $0 == ""
    StrCpy $0 0
  ${EndIf}
  SetRegView 64
  ${If} $0 < ${NET45_RELEASE}
    DetailPrint "Installing .NET Framework 4.5..."
    ${IfNot} ${FileExists} "$EXEDIR\${NDP_NAME}"
      ${If} ${Silent}
        SetErrorLevel 3
      ${Else}
        MessageBox MB_ICONSTOP|MB_OK "缺少 .NET Framework 4.5 安装程序：$\r$\n$EXEDIR\${NDP_NAME}$\r$\n请把它与安装包放在同一目录后重试。"
      ${EndIf}
      Abort
    ${EndIf}
    nsExec::ExecToLog '"$EXEDIR\${NDP_NAME}" /q /norestart'
    Pop $1
    ${If} $1 == 0
      DetailPrint ".NET Framework 4.5 installed."
    ${ElseIf} $1 == 3010
      DetailPrint ".NET Framework 4.5 installed; a restart is required."
      StrCpy $RebootNeeded 1
    ${ElseIf} $1 == 1641
      DetailPrint ".NET Framework 4.5 installed; a restart is required."
      StrCpy $RebootNeeded 1
    ${Else}
      DetailPrint ".NET Framework 4.5 installer failed (exit code $1)."
      ${If} ${Silent}
        SetErrorLevel 3
      ${Else}
        MessageBox MB_ICONSTOP|MB_OK ".NET Framework 4.5 安装失败（退出码 $1）。请以管理员身份运行安装程序，或先手动安装 .NET Framework 4.5 后重试。"
      ${EndIf}
      Abort
    ${EndIf}
  ${EndIf}

  ; ---- WebView2: skip the 444 MB bundled Fixed 109 when a newer system runtime is present ----
  ; Win7 has no Evergreen WebView2, so no pv is found and the bundled Fixed 109 is still installed
  ; exactly as before. The bundled installer exe always ships beside Setup for that fallback.
  ; LINKBOTS_WIN7_INSTALL_FORCE_FIXED=1 forces the bundled runtime even when a newer pv exists.
  InitPluginsDir
  SetOutPath "$PLUGINSDIR"
  File "/oname=$PLUGINSDIR\7za.exe" "${STAGE_DIR}\7za.exe"
  StrCpy $7 ""  ; system WebView2 pv (empty = none installed)
  StrCpy $6 ""  ; ${VersionCompare} result
  ReadEnvStr $8 "LINKBOTS_WIN7_INSTALL_FORCE_FIXED"
  ${If} $8 != "1"
    SetRegView 64
    ReadRegStr $7 HKLM "${WEBVIEW2_CLIENT_KEY}" "pv"
    SetRegView 32
    ${If} $7 == ""
      ReadRegStr $7 HKLM "${WEBVIEW2_CLIENT_KEY}" "pv"
    ${EndIf}
    SetRegView 64
    ${If} $7 == ""
      ReadRegStr $7 HKCU "${WEBVIEW2_CLIENT_KEY}" "pv"
    ${EndIf}
  ${EndIf}
  StrCpy $3 "install"
  ${If} $7 != ""
    Push $7
    Call IsDottedVersion
    Pop $0
    ${If} $0 == 1
      ; WordFunc's VersionCompare: 1 = first newer, 2 = second newer, 0 = equal.
      ${VersionCompare} "$7" "${WEBVIEW2_VERSION}" $6
      ${If} $6 == 0
        StrCpy $3 "skip"
      ${ElseIf} $6 == 1
        StrCpy $3 "skip"
      ${EndIf}
      ${If} $3 == "skip"
        DetailPrint "系统 WebView2 $7 不低于随包的 ${WEBVIEW2_VERSION}，跳过 444 MB 的 Fixed 运行时安装。"
      ${EndIf}
    ${EndIf}
  ${EndIf}
  ; The shared Fixed 109 folder from a previous install also satisfies the requirement.
  ${If} $3 == "install"
    ${If} ${FileExists} "${WEBVIEW2_SHARED}\msedgewebview2.exe"
      ${If} ${FileExists} "${WEBVIEW2_SHARED}\${WEBVIEW2_VERSION}.manifest"
        StrCpy $3 "skip"
      ${EndIf}
    ${EndIf}
  ${EndIf}
  ${If} $3 == "install"
    ${IfNot} ${FileExists} "$EXEDIR\${WEBVIEW2_PACKAGE}"
      ${If} ${Silent}
        SetErrorLevel 4
      ${Else}
        MessageBox MB_ICONSTOP|MB_OK "缺少 WebView2 运行时安装包：$\r$\n$EXEDIR\${WEBVIEW2_PACKAGE}$\r$\n请把它与安装包放在同一目录后重试。"
      ${EndIf}
      Abort
    ${EndIf}
    DetailPrint "正在安装 WebView2 运行时 ${WEBVIEW2_VERSION}…"
    nsExec::ExecToLog '"$EXEDIR\${WEBVIEW2_PACKAGE}" /S /D=${WEBVIEW2_SHARED}'
    Pop $2
    ${If} $2 != 0
      ${If} ${Silent}
        SetErrorLevel 4
      ${Else}
        MessageBox MB_ICONSTOP|MB_OK "运行 WebView2 运行时安装包失败（退出码 $2）。请检查磁盘空间后重试。"
      ${EndIf}
      Abort
    ${EndIf}
    ${IfNot} ${FileExists} "${WEBVIEW2_SHARED}\msedgewebview2.exe"
      ${If} ${Silent}
        SetErrorLevel 4
      ${Else}
        MessageBox MB_ICONSTOP|MB_OK "WebView2 运行时不完整：没有找到 ${WEBVIEW2_SHARED}\msedgewebview2.exe。"
      ${EndIf}
      Abort
    ${EndIf}
  ${Else}
    DetailPrint "已满足 WebView2 要求（系统 pv=$7 / 随包 Fixed ${WEBVIEW2_VERSION}），跳过安装。"
  ${EndIf}

  ; ---- app payload (one 7z archive without WebView2, unpacked with the bundled 7za) ----
  SetOutPath "$PLUGINSDIR"
  File "/oname=$PLUGINSDIR\payload.7z" "${STAGE_DIR}\payload.7z"

  CreateDirectory "$INSTDIR"
  DetailPrint "正在解压…"
  ; A transient lock or an antivirus scan can make 7za fail once (observed as "exit 2" with only
  ; part of the tree extracted, even though the embedded archive is intact), so retry a couple of
  ; times before declaring the install broken.
  StrCpy $R1 0
  payload_retry:
  nsExec::ExecToLog '"$PLUGINSDIR\7za.exe" x "$PLUGINSDIR\payload.7z" -o"$INSTDIR" -y -bso0 -bsp0'
  Pop $0
  ${If} $0 != 0
    IntOp $R1 $R1 + 1
    ${If} $R1 < 3
      DetailPrint "解压安装文件失败（7z 退出码 $0），1.5 秒后重试（第 $R1 次）…"
      Sleep 1500
      Goto payload_retry
    ${EndIf}
  ${EndIf}
  ${If} $0 != 0
    ${If} ${Silent}
      SetErrorLevel 1
    ${Else}
      MessageBox MB_ICONSTOP|MB_OK "解压安装文件失败（7z 退出码 $0）。请检查磁盘空间后重试。"
    ${EndIf}
    Abort
  ${EndIf}
  ${IfNot} ${FileExists} "$INSTDIR\app\LinkBots.exe"
    ${If} ${Silent}
      SetErrorLevel 2
    ${Else}
      MessageBox MB_ICONSTOP|MB_OK "安装不完整：没有找到 $INSTDIR\app\LinkBots.exe。请检查磁盘空间后重试。"
    ${EndIf}
    Abort
  ${EndIf}

  ; Older installs kept a second copy at runtime\node.exe; the shell now uses primary-runtime's node.
  Delete "$INSTDIR\app\runtime\node.exe"
  ; Older installs used LinkBots-win7.exe; remove the stale image and its config after the rename.
  Delete "$INSTDIR\app\LinkBots-win7.exe"
  Delete "$INSTDIR\app\LinkBots-win7.exe.config"

  ; ---- factory payload (plugins / skills / profile template) into data\ during install ----
  ; factory.7z's archive root is the data\ layout (profiles\linkbot\node_modules, skills, profile
  ; files). Fresh install: extract straight into data\ and record the SHA-256 manifest. Upgrade:
  ; extract to a temp folder and let seed-factory.mjs update factory files while keeping
  ; user-modified ones (it compares against data\.factory-manifest.json). Startup copies nothing.
  CreateDirectory "$INSTDIR\data"
  SetOutPath "$PLUGINSDIR"
  File "/oname=$PLUGINSDIR\factory.7z" "${STAGE_DIR}\factory.7z"
  StrCpy $5 "fresh"
  ${If} ${FileExists} "$INSTDIR\data\.factory-manifest.json"
    StrCpy $5 "merge"
  ${ElseIf} ${FileExists} "$INSTDIR\data\profiles\linkbot\node_modules\@kadaliao\dsh-bots\package.json"
    StrCpy $5 "merge"
  ${EndIf}
  ${If} $5 == "fresh"
    DetailPrint "正在解压出厂插件和技能到 data…"
    StrCpy $R2 0
    factory_fresh_retry:
    nsExec::ExecToLog '"$PLUGINSDIR\7za.exe" x "$PLUGINSDIR\factory.7z" -o"$INSTDIR\data" -y -bso0 -bsp0'
    Pop $4
    ${If} $4 != 0
      IntOp $R2 $R2 + 1
      ${If} $R2 < 3
        DetailPrint "解压出厂内容失败（7z 退出码 $4），1.5 秒后重试（第 $R2 次）…"
        Sleep 1500
        Goto factory_fresh_retry
      ${EndIf}
    ${EndIf}
    ${If} $4 != 0
      ${If} ${Silent}
        SetErrorLevel 5
      ${Else}
        MessageBox MB_ICONSTOP|MB_OK "解压出厂插件/技能失败（7z 退出码 $4）。请检查磁盘空间后重试。"
      ${EndIf}
      Abort
    ${EndIf}
    nsExec::ExecToLog '"$INSTDIR\app\runtime\primary-runtime\dependencies\node\bin\node.exe" "$INSTDIR\app\install\seed-factory.mjs" record "$INSTDIR\app" "$INSTDIR\data"'
    Pop $4
    ${If} $4 != 0
      ${If} ${Silent}
        SetErrorLevel 5
      ${Else}
        MessageBox MB_ICONSTOP|MB_OK "校验出厂插件/技能失败（seed-factory 退出码 $4）。"
      ${EndIf}
      Abort
    ${EndIf}
  ${Else}
    DetailPrint "正在更新出厂插件和技能（保留用户修改）…"
    StrCpy $R2 0
    factory_merge_retry:
    nsExec::ExecToLog '"$PLUGINSDIR\7za.exe" x "$PLUGINSDIR\factory.7z" -o"$PLUGINSDIR\factory-new" -y -bso0 -bsp0'
    Pop $4
    ${If} $4 != 0
      IntOp $R2 $R2 + 1
      ${If} $R2 < 3
        DetailPrint "解压新出厂内容失败（7z 退出码 $4），1.5 秒后重试（第 $R2 次）…"
        Sleep 1500
        Goto factory_merge_retry
      ${EndIf}
    ${EndIf}
    ${If} $4 != 0
      ${If} ${Silent}
        SetErrorLevel 5
      ${Else}
        MessageBox MB_ICONSTOP|MB_OK "解压新出厂插件/技能失败（7z 退出码 $4）。"
      ${EndIf}
      Abort
    ${EndIf}
    nsExec::ExecToLog '"$INSTDIR\app\runtime\primary-runtime\dependencies\node\bin\node.exe" "$INSTDIR\app\install\seed-factory.mjs" merge "$INSTDIR\app" "$INSTDIR\data" "$PLUGINSDIR\factory-new"'
    Pop $4
    ${If} $4 != 0
      ${If} ${Silent}
        SetErrorLevel 5
      ${Else}
        MessageBox MB_ICONSTOP|MB_OK "更新出厂插件/技能失败（seed-factory 退出码 $4）。"
      ${EndIf}
      Abort
    ${EndIf}
  ${EndIf}
  CreateDirectory "$SMPROGRAMS"
  CreateShortCut "$SMPROGRAMS\LinkBots-win7.lnk" "$INSTDIR\app\LinkBots.exe" "" "$INSTDIR\app\LinkBots.ico" 0
  CreateShortCut "$DESKTOP\LinkBots-win7.lnk" "$INSTDIR\app\LinkBots.exe" "" "$INSTDIR\app\LinkBots.ico" 0

  WriteUninstaller "$INSTDIR\app\uninstall.exe"
  WriteRegStr HKCU "Software\LinkBots-win7" "InstallDir" "$INSTDIR"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\LinkBots-win7" "DisplayName" "LinkBots-win7"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\LinkBots-win7" "DisplayVersion" "${APP_VERSION}"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\LinkBots-win7" "DisplayIcon" "$INSTDIR\app\LinkBots.exe,0"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\LinkBots-win7" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\LinkBots-win7" "UninstallString" "$\"$INSTDIR\app\uninstall.exe$\" /S"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\LinkBots-win7" "QuietUninstallString" "$\"$INSTDIR\app\uninstall.exe$\" /S"
  WriteRegDWORD HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\LinkBots-win7" "NoModify" 1
  WriteRegDWORD HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\LinkBots-win7" "NoRepair" 1

  ${If} $RebootNeeded == 1
    ${If} ${Silent}
      SetErrorLevel 3010
    ${Else}
      MessageBox MB_ICONINFORMATION|MB_OK "已安装 .NET Framework 4.5，需要重启电脑后生效。"
    ${EndIf}
  ${EndIf}
  SetDetailsPrint both
SectionEnd

Section "Uninstall"
  SetDetailsPrint none
  ; ---- resolve the install directory ----
  ; NSIS starts the uninstaller with $INSTDIR = the folder the uninstaller was written to
  ; (...\app); $EXEDIR is NSIS's temporary copy (~\nsuX.tmp), so it must never be used as the
  ; install root. Prefer what the installer wrote, then the parent of the uninstaller's own folder,
  ; and only accept a candidate that really holds app\LinkBots.exe - without that check a missing
  ; registry value could make the cleanup target an unrelated folder.
  StrCpy $R0 $INSTDIR            ; ...\app - the uninstaller's own folder
  ReadRegStr $INSTDIR HKCU "Software\LinkBots-win7" "InstallDir"
  ${IfNot} ${FileExists} "$INSTDIR\app\LinkBots.exe"
    StrCpy $0 "$R0\.."           ; ...\app -> install root
    ${If} ${FileExists} "$0\app\LinkBots.exe"
      StrCpy $INSTDIR $0
    ${Else}
      ; Last resort: the recorded install path from the registry's Uninstall key.
      ReadRegStr $1 HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\LinkBots-win7" "InstallLocation"
      ${If} $1 != ""
      ${AndIf} ${FileExists} "$1\app\LinkBots.exe"
        StrCpy $INSTDIR $1
      ${EndIf}
      ; Nothing that looks like our install: leave the tree alone rather than delete blindly.
      ${IfNot} ${FileExists} "$INSTDIR\app\LinkBots.exe"
        DetailPrint "未找到 LinkBots-win7 安装目录（跳过删除）：$INSTDIR"
        Delete "$DESKTOP\LinkBots-win7.lnk"
        Delete "$SMPROGRAMS\LinkBots-win7.lnk"
        DeleteRegKey HKCU "Software\LinkBots-win7"
        DeleteRegKey HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\LinkBots-win7"
        Abort
      ${EndIf}
    ${EndIf}
  ${EndIf}
  ; The running shell and its DSH Host / WebView2 / CUA children are stopped inside
  ; remove-tree.ps1, which matches them by their own executable path - never by command line (a
  ; command line mentioning the install path belongs to an unrelated caller). The install dir goes
  ; through the environment, so quotes in the path are safe.
  ; The helper must run on the SYSTEM PowerShell, NOT the bundled pwsh: that one lives inside the
  ; tree being deleted, so it would match its own removal rule and its DLLs would stay locked.
  System::Call 'Kernel32::SetEnvironmentVariableW(w "LINKBOTS_UNINST_DIR", w "$INSTDIR")'
  StrCpy $9 "$SYSDIR\WindowsPowerShell\v1.0\powershell.exe"
  Delete "$DESKTOP\LinkBots-win7.lnk"
  Delete "$SMPROGRAMS\LinkBots-win7.lnk"
  ; ---- delete the install tree and the per-user state ----
  ; NSIS's RMDir /r reports an error and leaves the whole tree behind on this payload (30k files,
  ; deep paths), so the deletion runs in PowerShell (Remove-Item -Recurse -Force, which handles the
  ; deep paths) and RMDir /r stays as the fallback. The helper script comes from the payload
  ; (app\install\remove-tree.ps1); if it is missing we fall back to plain RMDir /r.
  System::Call 'Kernel32::SetEnvironmentVariableW(w "LINKBOTS_UNINST_APPDATA", w "$APPDATA")'
  System::Call 'Kernel32::SetEnvironmentVariableW(w "LINKBOTS_UNINST_SCRIPT", w "$PLUGINSDIR\${REMOVE_TREE_NAME}")'
  ${If} ${FileExists} "$INSTDIR\app\install\${REMOVE_TREE_NAME}"
    CopyFiles "$INSTDIR\app\install\${REMOVE_TREE_NAME}" "$PLUGINSDIR\${REMOVE_TREE_NAME}"
  ${EndIf}
  ${If} ${FileExists} "$PLUGINSDIR\${REMOVE_TREE_NAME}"
    ; Always the system PowerShell: the bundled pwsh lives inside the tree being deleted (its DLLs
    ; would stay locked, and its process would match the helper's own removal rule).
    StrCpy $8 "$SYSDIR\WindowsPowerShell\v1.0\powershell.exe"
    ${IfNot} ${FileExists} "$8"
      StrCpy $8 "$9"
    ${EndIf}
    nsExec::ExecToLog '"$8" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$PLUGINSDIR\${REMOVE_TREE_NAME}"'
    Pop $7
    ${If} $7 == 0
      DetailPrint "已删除安装目录。"
    ${Else}
      DetailPrint "删除安装目录失败（退出码 $7），改用内置方式。"
    ${EndIf}
  ${EndIf}
  ; Fallback / retry: NSIS's own removal (a killed process can hold files for a moment).
  RMDir /r "$INSTDIR"
  RMDir /r "$APPDATA\LinkBots-win7"
  Sleep 1500
  RMDir /r "$INSTDIR"
  RMDir /r "$APPDATA\LinkBots-win7"
  Sleep 1500
  RMDir /r "$INSTDIR"
  RMDir /r "$APPDATA\LinkBots-win7"
  ; The shared WebView2 Fixed Version runtime in %LOCALAPPDATA%\WebView2\<version> is left in place
  ; (like a system runtime): the next install detects it and skips the 444 MB extraction.
  DeleteRegKey HKCU "Software\LinkBots-win7"
  DeleteRegKey HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\LinkBots-win7"
SectionEnd
