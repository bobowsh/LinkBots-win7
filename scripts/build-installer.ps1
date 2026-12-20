# Build the LinkBots-win7 installer (NSIS): the shell + the dsh-win7 0.3.0-rc.3 patched runtime +
# WebView2 Fixed Version 109 + the .NET Framework 4.5 offline prerequisite installer.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File scripts\build-installer.ps1
#   powershell -ExecutionPolicy Bypass -File scripts\build-installer.ps1 -OutFile dist\LinkBots-win7-Setup.exe
#
# Inputs:
#   dist\stage\app   the app tree assembled by scripts\build-runtime.ps1
#   dist\deps\NDP451-KB2858728-x86-x64-AllOS-ENU.exe  the .NET Framework 4.5 offline installer
#   ../../assets/LinkBots.ico
#
# Output: dist\LinkBots-win7-Setup.exe (per-user install, default %LOCALAPPDATA%\LinkBots-win7;
# app\ + data\; /S silent install and /S silent uninstall).
param(
  [string]$AppDir = '',
  [string]$NdpExe = '',
  [string]$OutFile = '',
  [string]$SevenZip = '',
  [string]$Makensis = '',
  [string]$IconFile = ''
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $AppDir) { $AppDir = Join-Path $root 'dist\stage\app' }
if (-not $NdpExe) { $NdpExe = Join-Path $root 'dist\deps\NDP451-KB2858728-x86-x64-AllOS-ENU.exe' }
if (-not $OutFile) { $OutFile = Join-Path $root 'dist\LinkBots-win7-Setup.exe' }
if (-not $IconFile) { $IconFile = Join-Path $root 'assets\LinkBots.ico' }
if (-not (Test-Path -LiteralPath $AppDir)) { throw "missing app tree: $AppDir (run scripts\build-runtime.ps1 first)" }
if (-not (Test-Path -LiteralPath $NdpExe)) { throw "missing .NET 4.5 offline installer: $NdpExe" }
if (-not (Test-Path -LiteralPath $IconFile)) { throw "missing app icon: $IconFile" }

if (-not $SevenZip) {
  $candidates = @(
    'D:\LinkBots\app\resources\tools\7za.exe',
    (Join-Path $root 'tools\7za.exe'),
    'C:\Program Files\7-Zip\7z.exe'
  )
  $SevenZip = $candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
  if (-not $SevenZip) {
    $cmd = Get-Command 7za.exe -ErrorAction SilentlyContinue
    if ($cmd) { $SevenZip = $cmd.Source }
  }
}
if (-not $SevenZip -or -not (Test-Path -LiteralPath $SevenZip)) { throw '7za.exe not found. Pass -SevenZip <path to 7za.exe>.' }

if (-not $Makensis) {
  $Makensis = @('C:\Program Files (x86)\NSIS\makensis.exe', 'D:\tools\NSIS\makensis.exe') | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
  if (-not $Makensis) {
    $cmd = Get-Command makensis.exe -ErrorAction SilentlyContinue
    if ($cmd) { $Makensis = $cmd.Source }
  }
}
if (-not $Makensis) { throw 'makensis.exe (NSIS) not found.' }

Write-Host "app:      $AppDir"
Write-Host "ndp45:   $NdpExe"
Write-Host "7za:      $SevenZip"
Write-Host "makensis: $Makensis"

# Verify the staged runtime still carries every Win7-patched dsh-win7 piece before packing.
& (Join-Path $PSScriptRoot 'verify-runtime.ps1') -AppDir $AppDir
if ($LASTEXITCODE -ne 0) { throw "runtime verification failed: $LASTEXITCODE" }

# No debug symbols in the installer.
Get-ChildItem -LiteralPath $AppDir -Recurse -File -Filter *.pdb -ErrorAction SilentlyContinue | Remove-Item -Force

$stage = Join-Path $root 'dist\stage'
$payload = Join-Path $stage 'payload.7z'
if (Test-Path -LiteralPath $payload) { Remove-Item -LiteralPath $payload -Force }
Write-Host 'packing payload.7z ...'
# Pack the app\ folder itself (archive root = app\...), so the installer's
# `7za x payload.7z -o"$INSTDIR"` yields $INSTDIR\app\LinkBots-win7.exe.
$pack = Start-Process -FilePath $SevenZip -ArgumentList @('a', '-t7z', '-mx=5', "`"$payload`"", 'app', '-bsp0', '-bso0') -WorkingDirectory $stage -Wait -PassThru -NoNewWindow
if ($pack.ExitCode -ne 0) { throw "7za payload failed: $($pack.ExitCode)" }
Copy-Item -LiteralPath $SevenZip -Destination (Join-Path $stage '7za.exe') -Force

& $Makensis "/DSTAGE_DIR=$stage" "/DOUT_FILE=$OutFile" "/DICON_FILE=$IconFile" "/DNDP_FILE=$NdpExe" (Join-Path $root 'installer\LinkBots-win7.nsi')
if ($LASTEXITCODE -ne 0) { throw "makensis failed: $LASTEXITCODE" }

$built = Get-Item -LiteralPath $OutFile
$sha = (Get-FileHash -LiteralPath $OutFile -Algorithm SHA256).Hash.ToLowerInvariant()
Write-Host "installer -> $OutFile ($($built.Length) bytes, sha256 $sha)"
