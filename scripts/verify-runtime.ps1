# Verify the staged LinkBots-win7 app tree carries every dsh-win7 Win7-patched runtime piece
# unchanged from the extracted dsh-win7 0.3.0-rc.3-win7.1 installer payload.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File scripts\verify-runtime.ps1 [-AppDir <dist\stage\app>] [-DshWin7AppDir <extracted dsh-win7 app dir>]
#
# Checks:
#   - shell: net45 exe (v4.5 config), boot page, WebView2 SDK, factory payload, officecli
#   - WebView2 Fixed Version 109.0.1518.78 (msedgewebview2.exe file version)
#   - dsh 0.3.0-rc.3 runtime + dsh-win7 patched node.exe v24.22.3, pwsh 7.2.24, primary-runtime (Python)
#   - every win7-runtime-overlay entry (dshw7/dshlo/dsho, dshlo/dsoffice, pty-winpty, rg.exe, libvips,
#     onnxruntime, libreoffice-kit lib) is present and identical to the dsh-win7 installer payload
#   - the Win7-patched Python native files in primary-runtime (cryptography dshw7, onnxruntime dsho,
#     pymupdf dshmu) are present and identical to the installer payload
#   - no .pdb anywhere
param(
  [string]$AppDir = '',
  [string]$DshWin7AppDir = 'E:\dsbot-work\_tmp\dsh-win7-app',
  [string]$DshWin7Out = 'E:\dsbot-work\dsh-win7-git\out'
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $AppDir) { $AppDir = Join-Path $root 'dist\stage\app' }

$script:failed = 0
$script:passed = 0
function Check([bool]$Condition, [string]$Name) {
  if ($Condition) { $script:passed++; Write-Host "PASS $Name" }
  else { $script:failed++; Write-Host "FAIL $Name" }
}
function Sha256([string]$Path) {
  if (-not (Test-Path -LiteralPath $Path)) { return $null }
  return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

if (-not (Test-Path -LiteralPath $AppDir)) { Write-Host "missing app dir: $AppDir"; exit 1 }
$nodeExe = Join-Path $AppDir 'runtime\node.exe'
$dshRuntime = Join-Path $AppDir 'runtime\dsh-runtime'
$primary = Join-Path $AppDir 'runtime\primary-runtime'
$pwshDir = Join-Path $AppDir 'runtime\pwsh'
$wv2 = Join-Path $AppDir 'WebView2'

# ---- shell ----
Check (Test-Path -LiteralPath (Join-Path $AppDir 'LinkBots-win7.exe')) 'shell: LinkBots-win7.exe'
Check (Test-Path -LiteralPath (Join-Path $AppDir 'boot\boot.html')) 'shell: boot page'
Check (Test-Path -LiteralPath (Join-Path $AppDir 'Microsoft.Web.WebView2.Core.dll')) 'shell: WebView2 SDK'
$configText = ''
$configPath = Join-Path $AppDir 'LinkBots-win7.exe.config'
if (Test-Path -LiteralPath $configPath) { $configText = Get-Content -LiteralPath $configPath -Raw }
Check ($configText -match 'v4\.5') 'shell: targets .NET Framework 4.5 (net45)'
Check (Test-Path -LiteralPath (Join-Path $AppDir 'factory\plugins\@kadaliao\dsh-bots\package.json')) 'factory: dsh-bots plugin'
Check (Test-Path -LiteralPath (Join-Path $AppDir 'factory\plugins\dshmarket\package.json')) 'factory: dshmarket plugin'
Check (Test-Path -LiteralPath (Join-Path $AppDir 'factory\plugins\dsh-weknora-library\package.json')) 'factory: dsh-weknora-library plugin'
Check (Test-Path -LiteralPath (Join-Path $AppDir 'factory\plugins\dsh-weknora-library\lib\client.js')) 'factory: dsh-weknora-library client bundle'
$dshBotsClient = Join-Path $AppDir 'factory\plugins\@kadaliao\dsh-bots\client.js'
$dshBotsPatched = $false
if (Test-Path -LiteralPath $dshBotsClient) {
  $clientText = [System.IO.File]::ReadAllText($dshBotsClient)
  $dshBotsPatched = $clientText.Contains('const mixColor =') -and -not $clientText.Contains('color-mix(in srgb, ${') -and -not $clientText.Contains('color-mix(in srgb, var(')
}
Check $dshBotsPatched 'factory: dsh-bots client patched for Chromium 109 (no CSS color-mix())'
Check (Test-Path -LiteralPath (Join-Path $AppDir 'officecli\runtime\officecli.exe')) 'factory: officecli'

# ---- WebView2 Fixed Version 109 ----
$wv2Exe = Join-Path $wv2 'msedgewebview2.exe'
if (Test-Path -LiteralPath $wv2Exe) {
  $wvVersion = (Get-Item -LiteralPath $wv2Exe).VersionInfo.FileVersion
  Check ($wvVersion -eq '109.0.1518.78') "WebView2 Fixed Version 109.0.1518.78 (found $wvVersion)"
} else { Check $false 'WebView2 Fixed Version: msedgewebview2.exe' }

# ---- DSH 0.3.0-rc.3 ----
$dshPkg = Join-Path $dshRuntime 'node_modules\@deepseek-ai\dsh\package.json'
if (Test-Path -LiteralPath $dshPkg) {
  $dshVersion = (Get-Content -LiteralPath $dshPkg -Raw | ConvertFrom-Json).version
  Check ($dshVersion -eq '0.3.0-rc.3') "DSH runtime 0.3.0-rc.3 (found $dshVersion)"
} else { Check $false 'DSH runtime package.json' }
$frontend = Join-Path $dshRuntime 'node_modules\@deepseek-ai\dsh-web-frontend\package.json'
if (Test-Path -LiteralPath $frontend) {
  $feVersion = (Get-Content -LiteralPath $frontend -Raw | ConvertFrom-Json).version
  Check ($feVersion -eq '0.3.0-rc.3') "DSH web frontend 0.3.0-rc.3 (found $feVersion)"
} else { Check $false 'DSH web frontend package.json' }

# ---- dsh-win7 patched Node.js / PowerShell / Python ----
if (Test-Path -LiteralPath $nodeExe) {
  $nodeVersion = (& $nodeExe --version 2>$null | Out-String).Trim()
  Check ($nodeVersion -eq 'v24.22.3') "patched node.exe runs and is v24.22.3 (found $nodeVersion)"
} else { Check $false 'runtime\node.exe' }
if (Test-Path -LiteralPath $DshWin7AppDir) {
  $srcNode = Join-Path $DshWin7AppDir 'app\resources\runtime\primary-runtime\dependencies\node\bin\node.exe'
  Check ((Sha256 $nodeExe) -ne $null -and (Sha256 $nodeExe) -eq (Sha256 $srcNode)) 'patched node.exe matches the dsh-win7 installer payload'
}
$pwshExe = Join-Path $pwshDir 'pwsh.exe'
if (Test-Path -LiteralPath $pwshExe) {
  $pwshVersion = (& $pwshExe -NoProfile -Command '$PSVersionTable.PSVersion.ToString()' 2>$null | Out-String).Trim()
  Check ($pwshVersion -eq '7.2.24') "bundled pwsh is 7.2.24 (found $pwshVersion)"
} else { Check $false 'runtime\pwsh\pwsh.exe' }
Check (Test-Path -LiteralPath (Join-Path $primary 'dependencies\python\python.exe')) 'primary-runtime: Python (PythonVista)'

# Helper: the dsh-win7 installer payload has the dsh tree split between asar\dsh and
# app\resources\app.asar.unpacked\dsh (unpacked native files override the asar tree).
function SourceDshFile([string]$rel) {
  foreach ($base in @('app\resources\app.asar.unpacked\dsh', 'asar\dsh')) {
    $p = Join-Path (Join-Path $DshWin7AppDir $base) $rel
    if (Test-Path -LiteralPath $p) { return $p }
  }
  return $null
}

# ---- Win7 runtime overlay: the patched files from out\win7-runtime-overlay\manifest.json ----
$overlayDir = Join-Path $DshWin7Out 'win7-runtime-overlay'
$manifestPath = Join-Path $overlayDir 'manifest.json'
if (Test-Path -LiteralPath $manifestPath) {
  $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
  foreach ($entry in $manifest.entries) {
    $rel = $entry.path -replace '^node_modules/', ''
    if ($rel -like '*pty-winpty') {
      foreach ($f in @('index.js', 'package.json', 'bin\winpty.dll', 'bin\winpty-agent.exe')) {
        $target = Join-Path $dshRuntime ('node_modules\' + $rel + '\' + $f)
        $source = SourceDshFile ('node_modules\' + $rel + '\' + $f)
        Check ($source -and ((Sha256 $target) -ne $null) -and ((Sha256 $target) -eq (Sha256 $source))) "overlay: $rel\$f matches the dsh-win7 installer payload"
      }
    } else {
      $target = Join-Path $dshRuntime ('node_modules\' + $rel)
      $source = SourceDshFile ('node_modules\' + $rel)
      $name = Split-Path -Leaf $rel
      if ($source) {
        Check ((Sha256 $target) -ne $null -and (Sha256 $target) -eq (Sha256 $source)) "overlay: $rel matches the dsh-win7 installer payload"
      } else {
        Check ((Sha256 $target) -ne $null) "overlay: $rel present (payload dir unavailable)"
      }
    }
  }
}
# The patched shim DLLs must not be the upstream files either (replaces hashes are the upstream hashes).
if (Test-Path -LiteralPath $manifestPath) {
  foreach ($entry in $manifest.entries) {
    if (-not $entry.replaces) { continue }
    $rel = $entry.path -replace '^node_modules/', ''
    $target = Join-Path $dshRuntime ('node_modules\' + $rel)
    $targetHash = Sha256 $target
    Check ($targetHash -ne $null -and $targetHash -ne $entry.replaces) "overlay: $rel is the Win7-patched file (differs from upstream $($entry.replaces.Substring(0,12))…)"
  }
}

# ---- Win7-patched Python native files in primary-runtime ----
$pySiteRel = 'dependencies\python\Lib\site-packages'
$pySite = Join-Path $primary $pySiteRel
$pyChecks = @(
  'cryptography\hazmat\bindings\dshw7.dll',
  'onnxruntime\capi\dsho.dll',
  'pymupdf\dshmu.dll'
)
foreach ($rel in $pyChecks) {
  $dst = Join-Path $pySite $rel
  $src = Join-Path $DshWin7AppDir ('app\resources\runtime\primary-runtime\' + $pySiteRel + '\' + $rel)
  if (Test-Path -LiteralPath $DshWin7AppDir) {
    Check ((Sha256 $dst) -ne $null -and (Sha256 $dst) -eq (Sha256 $src)) "python overlay: $rel matches the dsh-win7 installer payload"
  } else {
    Check ((Sha256 $dst) -ne $null) "python overlay: $rel present"
  }
}
Check (Test-Path -LiteralPath (Join-Path $pySite 'cryptography\hazmat\bindings\_rust.pyd')) 'primary-runtime: cryptography _rust.pyd'
Check (Test-Path -LiteralPath (Join-Path $pySite 'onnxruntime\capi\onnxruntime_pybind11_state.pyd')) 'primary-runtime: onnxruntime native module'
Check (Test-Path -LiteralPath (Join-Path $pySite 'pymupdf\_mupdf.pyd')) 'primary-runtime: PyMuPDF native module'

# ---- Chromium 109 browser-bundle inventory (CSS color-mix/light-dark fallback, JS polyfills, dsh-bots patch) ----
$check109 = Join-Path $root 'scripts\check-chromium109.mjs'
$nodeForCheck = Join-Path $AppDir 'runtime\node.exe'
if ((Test-Path -LiteralPath $check109) -and (Test-Path -LiteralPath $nodeForCheck)) {
  $scanOutput = & $nodeForCheck $check109 $AppDir 2>&1
  $scanCode = $LASTEXITCODE
  Check ($scanCode -eq 0) 'chromium109: browser bundles covered (JS polyfills, CSS color-mix/light-dark fallback, dsh-bots patch)'
  if ($scanCode -ne 0) { $scanOutput | ForEach-Object { Write-Host "  $_" } }
}

# ---- no debug symbols ----
$pdbCount = @(Get-ChildItem -LiteralPath $AppDir -Recurse -File -Filter *.pdb -ErrorAction SilentlyContinue).Count
Check ($pdbCount -eq 0) "no .pdb files in the app tree (found $pdbCount)"

Write-Host "verify-runtime: $($script:passed) passed, $($script:failed) failed"
if ($script:failed -eq 0) { exit 0 } else { exit 1 }
