; WebView2 Fixed Version 109.0.1518.78 standalone installer (NSIS).
;
; Installs the Fixed Version runtime (the last WebView2 release that supports Windows 7) into the
; per-user shared folder %LOCALAPPDATA%\WebView2\<version>, where the LinkBots-win7 shell loads it
; from. This replaces the earlier bare .7z archive: the release directory now ships an ordinary
; installer .exe that runs silently with /S (and optionally /D=<dir>) and skips the copy when the
; runtime files are already present and complete.
;
; Staged by scripts\build-installer.ps1:
;   -DWV_DIR=<staged app\WebView2 folder>  (msedgewebview2.exe + 109.0.1518.78.manifest + support files)
;   -DOUT_FILE=<output Setup exe>
;   -DICON_FILE=<assets\LinkBots.ico>
Unicode true
!include "MUI2.nsh"
!include "LogicLib.nsh"

!ifndef WV_DIR
  !define WV_DIR "..\dist\stage\app\WebView2"
!endif
!ifndef OUT_FILE
  !define OUT_FILE "..\dist\WebView2-Fixed-109.0.1518.78-Setup.exe"
!endif
!ifndef ICON_FILE
  !define ICON_FILE "${__FILEDIR__}\..\assets\LinkBots.ico"
!endif
!define WV_VERSION "109.0.1518.78"

Name "WebView2 Fixed Version ${WV_VERSION}"
Caption "WebView2 Fixed Version ${WV_VERSION} 安装"
OutFile "${OUT_FILE}"
; Per-user install; same default folder the shell and the main LinkBots-win7 Setup use.
InstallDir "$LOCALAPPDATA\WebView2\${WV_VERSION}"
RequestExecutionLevel user
SetCompressor /SOLID lzma
SetCompressorDictSize 32
ShowInstDetails nevershow

!define MUI_ICON "${ICON_FILE}"
!define MUI_UNICON "${ICON_FILE}"
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_LANGUAGE "English"
!insertmacro MUI_LANGUAGE "SimpChinese"

Section "WebView2 Fixed Version ${WV_VERSION}" SecInstall
  SectionIn RO
  SetDetailsPrint none

  ${If} ${FileExists} "$INSTDIR\msedgewebview2.exe"
  ${AndIf} ${FileExists} "$INSTDIR\${WV_VERSION}.manifest"
    DetailPrint "WebView2 Fixed Version ${WV_VERSION} 已存在，跳过安装。"
    Goto done
  ${EndIf}

  DetailPrint "正在安装 WebView2 Fixed Version ${WV_VERSION}…"
  SetOverwrite on
  SetOutPath "$INSTDIR"
  File /r "${WV_DIR}\*.*"

  ${IfNot} ${FileExists} "$INSTDIR\msedgewebview2.exe"
    Goto failed
  ${EndIf}
  ${IfNot} ${FileExists} "$INSTDIR\${WV_VERSION}.manifest"
    Goto failed
  ${EndIf}
  DetailPrint "WebView2 Fixed Version ${WV_VERSION} 安装完成。"
  Goto done

  failed:
  SetErrorLevel 4
  ${IfNot} ${Silent}
    MessageBox MB_ICONSTOP|MB_OK "WebView2 运行时安装失败：$INSTDIR 中缺少 msedgewebview2.exe 或 ${WV_VERSION}.manifest。"
  ${EndIf}
  Abort

  done:
SectionEnd
