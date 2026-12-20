# Assemble the LinkBots-win7 app tree under dist\stage\app:
#   shell (dist\app) + runtime (dsh-win7 0.3.0-rc.3 patched) + WebView2 Fixed 109 + factory + officecli.
#
# Inputs (all from the dsh-win7 0.3.0-rc.3 Win7 build and the LinkBotsCs install):
#   -DshWin7AppDir   extracted Electron app of dsh-win7-0.3.0-rc.3-win7.1-installer.exe
#                    (resources\app.asar extracted to asar\, resources\runtime, resources\app.asar.unpacked)
#   -WebView2Dir     extracted WebView2 Fixed Version 109.0.1518.78 runtime (contains msedgewebview2.exe)
#   -FactorySourceDir  app dir of a LinkBotsCs install (factory\ + officecli\)
#   -OutDir          default <root>\dist\stage\app
param(
  [string]$DshWin7AppDir = 'E:\dsbot-work\_tmp\dsh-win7-app',
  [string]$WebView2Dir = 'E:\dsbot-work\_tmp\webview2-109-109.0.1518.78',
  [string]$FactorySourceDir = 'D:\LinkBots-cs\app',
  # dsh-weknora-library is a link to its dev checkout in LinkBotsCs; copy what the package ships.
  [string]$WeKnoraSourceDir = 'E:\dsbot-work\dsh-plugins-dev\dsh-weknora-library',
  [string]$DshWin7Out = 'E:\dsbot-work\dsh-win7-git\out',
  [string]$OutDir = ''
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $OutDir) { $OutDir = Join-Path $root 'dist\stage\app' }

$app = $DshWin7AppDir
$runtimeSrc = Join-Path $app 'app\resources\runtime'
$asarDsh = Join-Path $app 'asar\dsh'
$unpackedDsh = Join-Path $app 'app\resources\app.asar.unpacked\dsh'
$nodeExe = Join-Path $runtimeSrc 'primary-runtime\dependencies\node\bin\node.exe'
foreach ($p in @($asarDsh, $unpackedDsh, $nodeExe, (Join-Path $WebView2Dir 'msedgewebview2.exe'), (Join-Path $FactorySourceDir 'factory'), (Join-Path $FactorySourceDir 'officecli'))) {
  if (-not (Test-Path -LiteralPath $p)) { throw "missing input: $p" }
}

if (Test-Path $OutDir) { Remove-Item $OutDir -Recurse -Force }
New-Item -ItemType Directory -Force -Path $OutDir, (Join-Path $OutDir 'runtime') | Out-Null

function Copy-Tree([string]$from, [string]$to) {
  New-Item -ItemType Directory -Force -Path $to | Out-Null
  $rc = Start-Process -FilePath 'robocopy' -ArgumentList @("`"$from`"", "`"$to`"", '/E', '/NFL', '/NDL', '/NJH', '/NJS', '/NP', '/R:1', '/W:1') -Wait -PassThru -NoNewWindow
  if ($rc.ExitCode -ge 8) { throw "robocopy failed ($($rc.ExitCode)): $from -> $to" }
}

# 1. the shell (already published to dist\app by scripts\build.ps1)
Copy-Tree (Join-Path $root 'dist\app') $OutDir

# 2. DSH 0.3.0-rc.3 runtime: the asar's dsh tree + the native files that were unpacked beside it
$runtimeDst = Join-Path $OutDir 'runtime\dsh-runtime'
Copy-Tree $asarDsh $runtimeDst
Copy-Tree $unpackedDsh $runtimeDst

# 3. the dsh-win7 patched node.exe (Node 24.22.3 with the Win7 patches) + primary runtime (Python, wheels)
Copy-Item -LiteralPath $nodeExe -Destination (Join-Path $OutDir 'runtime\node.exe') -Force
Copy-Tree (Join-Path $runtimeSrc 'primary-runtime') (Join-Path $OutDir 'runtime\primary-runtime')

# 4. dsh-win7's bundled PowerShell 7 (prepended to PATH on Windows 7 by the shell)
Copy-Tree (Join-Path $runtimeSrc 'pwsh') (Join-Path $OutDir 'runtime\pwsh')

# 5. WebView2 Fixed Version 109.0.1518.78 (the last Win7-compatible Chromium: 109)
Copy-Tree $WebView2Dir (Join-Path $OutDir 'WebView2')

# 6. LinkBots factory payload and officecli (same as LinkBotsCs)
Copy-Tree (Join-Path $FactorySourceDir 'factory') (Join-Path $OutDir 'factory')
Copy-Tree (Join-Path $FactorySourceDir 'officecli') (Join-Path $OutDir 'officecli')
# dsh-weknora-library (left sidebar "资料库"): its package files, without the repo furniture.
if ($WeKnoraSourceDir -and (Test-Path -LiteralPath $WeKnoraSourceDir)) {
  $wkDst = Join-Path $OutDir 'factory\plugins\dsh-weknora-library'
  if (Test-Path -LiteralPath $wkDst) { Remove-Item -LiteralPath $wkDst -Recurse -Force }
  $wk = Start-Process -FilePath 'robocopy' -ArgumentList @("`"$WeKnoraSourceDir`"", "`"$wkDst`"", '/E', '/NFL', '/NDL', '/NJH', '/NJS', '/NP', '/R:1', '/W:1', '/XD', '.git', '.worktrees', 'node_modules', '.npm-cache', '/XF', '*.pdb') -Wait -PassThru -NoNewWindow
  if ($wk.ExitCode -ge 8) { throw "robocopy failed ($($wk.ExitCode)): dsh-weknora-library" }
}
# dsh-bots 0.27.3 colours its UI with CSS color-mix() (Chromium 111+); WebView2 Fixed 109 drops
# those declarations (transparent avatars, missing tints), so patch the bundled client bundle.
$dshBotsDir = Join-Path $OutDir 'factory\plugins\@kadaliao\dsh-bots'
$stageNode = Join-Path $OutDir 'runtime\node.exe'
if ((Test-Path -LiteralPath $dshBotsDir) -and (Test-Path -LiteralPath $stageNode)) {
  & $stageNode (Join-Path $root 'scripts\patch-dsh-bots-client.mjs') $dshBotsDir
  if ($LASTEXITCODE -ne 0) { throw "patch-dsh-bots-client failed: $LASTEXITCODE" }
}
$cmd = "@echo off`r`n`"%~dp0..\..\runtime\node.exe`" `"%~dp0officecli.js`" %*`r`n"
Set-Content -Path (Join-Path $OutDir 'officecli\bin\officecli.cmd') -Value $cmd -Encoding ASCII

# No debug symbols in the shipped tree.
Get-ChildItem $OutDir -Recurse -File -Filter *.pdb -ErrorAction SilentlyContinue | Remove-Item -Force

Write-Host "staged -> $OutDir"
& (Join-Path $PSScriptRoot 'verify-runtime.ps1') -AppDir $OutDir -DshWin7AppDir $DshWin7AppDir -DshWin7Out $DshWin7Out
if ($LASTEXITCODE -ne 0) { throw "runtime verification failed: $LASTEXITCODE" }
