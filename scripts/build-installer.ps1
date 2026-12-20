# Build the LinkBots-win7 installer (NSIS): the shell + the dsh-win7 0.3.0-rc.3 patched runtime +
# WebView2 Fixed Version 109 + the .NET Framework 4.5 offline prerequisite installer.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File scripts\build-installer.ps1
#   powershell -ExecutionPolicy Bypass -File scripts\build-installer.ps1 -OutFile dist\LinkBots-0.3.0-rc.3-Setup.exe
#
# Inputs:
#   dist\stage\app   the app tree assembled by scripts\build-runtime.ps1
#   dist\deps\NDP451-KB2858728-x86-x64-AllOS-ENU.exe  the .NET Framework 4.5 offline installer
#   ../../assets/LinkBots.ico
#
# Output (dist\): LinkBots-0.3.0-rc.3-Setup.exe + NDP451-KB2858728-x86-x64-AllOS-ENU.exe (standalone .NET
# 4.5.1 offline installer) + WebView2-Fixed-109.0.1518.78-Setup.exe (standalone WebView2 installer).
# The Setup no longer embeds either prerequisite: it runs the .NET installer from beside itself only
# when NDP\v4\Full Release < 378389, and runs the WebView2 installer (silently, into
# %LOCALAPPDATA%\WebView2\109.0.1518.78) only when that folder is missing. Per-user install, default
# %LOCALAPPDATA%\LinkBots-win7; app\ + data\; /S silent install and /S silent uninstall.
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
if (-not $OutFile) { $OutFile = Join-Path $root 'dist\LinkBots-0.3.0-rc.3-Setup.exe' }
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

# Factory package (7z, archive root = data\): plugins + skills + profile template, with its
# SHA-256 manifest and the install-time seed script under app\install\. The installer unpacks it
# into data\ during install; startup no longer copies factory content.
$stagePath = Split-Path -Parent $AppDir
$factoryPkg = Join-Path $stagePath 'factory.7z'
$factoryNode = Join-Path $AppDir 'runtime\primary-runtime\dependencies\node\bin\node.exe'
& $factoryNode (Join-Path $PSScriptRoot 'build-factory-package.mjs') $AppDir $factoryPkg $SevenZip
if ($LASTEXITCODE -ne 0) { throw "build-factory-package failed: $LASTEXITCODE" }

# Verify the staged runtime still carries every Win7-patched dsh-win7 piece before packing.
& (Join-Path $PSScriptRoot 'verify-runtime.ps1') -AppDir $AppDir
if ($LASTEXITCODE -ne 0) { throw "runtime verification failed: $LASTEXITCODE" }

# No debug symbols in the installer.
Get-ChildItem -LiteralPath $AppDir -Recurse -File -Filter *.pdb -ErrorAction SilentlyContinue | Remove-Item -Force

$outDir = Split-Path -Parent $OutFile
$stage = Join-Path $root 'dist\stage'
$payload = Join-Path $stage 'payload.7z'
if (Test-Path -LiteralPath $payload) { Remove-Item -LiteralPath $payload -Force }
Write-Host 'packing payload.7z (without app\WebView2) ...'
# Pack the app\ folder itself (archive root = app\...), so the installer's
# `7za x payload.7z -o"$INSTDIR"` yields $INSTDIR\app\LinkBots.exe. WebView2 ships as a
# standalone installer exe. There is a single node.exe, under app\runtime\primary-runtime\dependencies.
$pack = Start-Process -FilePath $SevenZip -ArgumentList @('a', '-t7z', '-mx=5', "`"$payload`"", 'app', '-xr!WebView2', '-bsp0', '-bso0') -WorkingDirectory $stage -Wait -PassThru -NoNewWindow
if ($pack.ExitCode -ne 0) { throw "7za payload failed: $($pack.ExitCode)" }
Copy-Item -LiteralPath $SevenZip -Destination (Join-Path $stage '7za.exe') -Force

# Standalone WebView2 Fixed Version 109 installer exe (NSIS, embeds the fixed-version runtime files).
$wvSrc = Join-Path $AppDir 'WebView2'
$wvPkg = Join-Path $outDir 'WebView2-Fixed-109.0.1518.78-Setup.exe'
$wvOld7z = Join-Path $outDir 'WebView2-Fixed-109.0.1518.78.7z'
if (-not (Test-Path -LiteralPath (Join-Path $wvSrc 'msedgewebview2.exe'))) { throw "missing WebView2 runtime: $wvSrc" }
if (Test-Path -LiteralPath $wvOld7z) { Remove-Item -LiteralPath $wvOld7z -Force }
# The WebView2 NSIS package embeds 465 MB of runtime files and takes ~4.5 min to LZMA-compress;
# reuse an existing exe when it is newer than the script and the staged msedgewebview2.exe.
$wvNeedBuild = $true
if (Test-Path -LiteralPath $wvPkg) {
  $wvBuilt = (Get-Item -LiteralPath $wvPkg).LastWriteTimeUtc
  $wvSources = @((Join-Path $root 'installer\WebView2-Fixed.nsi'), (Join-Path $wvSrc 'msedgewebview2.exe'), (Join-Path $wvSrc '109.0.1518.78.manifest'))
  $wvStale = $false
  foreach ($s in $wvSources) { if ((Test-Path -LiteralPath $s) -and ((Get-Item -LiteralPath $s).LastWriteTimeUtc -gt $wvBuilt)) { $wvStale = $true } }
  if (-not $wvStale) { $wvNeedBuild = $false; Write-Host 'reusing up-to-date WebView2-Fixed-109.0.1518.78-Setup.exe' }
}
if ($wvNeedBuild) {
  if (Test-Path -LiteralPath $wvPkg) { Remove-Item -LiteralPath $wvPkg -Force }
  Write-Host 'building WebView2-Fixed-109.0.1518.78-Setup.exe ...'
  & $Makensis "/DWV_DIR=$wvSrc" "/DOUT_FILE=$wvPkg" "/DICON_FILE=$IconFile" (Join-Path $root 'installer\WebView2-Fixed.nsi')
  if ($LASTEXITCODE -ne 0) { throw "makensis (WebView2 installer) failed: $LASTEXITCODE" }
}

# Standalone .NET Framework 4.5.1 offline installer beside the Setup exe.
$ndpOut = Join-Path $outDir 'NDP451-KB2858728-x86-x64-AllOS-ENU.exe'
if ([System.IO.Path]::GetFullPath($NdpExe) -ne [System.IO.Path]::GetFullPath($ndpOut)) {
  Copy-Item -LiteralPath $NdpExe -Destination $ndpOut -Force
}

& $Makensis "/DSTAGE_DIR=$stage" "/DOUT_FILE=$OutFile" "/DICON_FILE=$IconFile" (Join-Path $root 'installer\LinkBots-win7.nsi')
if ($LASTEXITCODE -ne 0) { throw "makensis failed: $LASTEXITCODE" }

# Record build provenance beside the installer outputs: which dsh-bots origin/main commit went in
# (the same file also ships inside the payload at app\factory\plugins\@kadaliao\dsh-bots).
$botsBuildSrc = Join-Path $AppDir 'factory\plugins\@kadaliao\dsh-bots\dsh-bots-build.json'
$botsBuild = $null
if (Test-Path -LiteralPath $botsBuildSrc) { $botsBuild = Get-Content -LiteralPath $botsBuildSrc -Raw | ConvertFrom-Json }
$buildInfo = [ordered]@{
  builtAt = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
  dshBots = $botsBuild
  outputs = @()
}
foreach ($f in @($OutFile, $ndpOut, $wvPkg)) {
  $item = Get-Item -LiteralPath $f
  $sha = (Get-FileHash -LiteralPath $f -Algorithm SHA256).Hash.ToLowerInvariant()
  $buildInfo.outputs += [ordered]@{ file = $item.Name; bytes = $item.Length; sha256 = $sha }
  Write-Host "output -> $f ($($item.Length) bytes, sha256 $sha)"
}
$buildInfo | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $outDir 'build-info.json') -Encoding UTF8
Write-Host "build info -> $(Join-Path $outDir 'build-info.json') (dsh-bots $($botsBuild.commit))"
