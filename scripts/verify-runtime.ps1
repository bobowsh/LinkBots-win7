# Verify the staged LinkBots-win7 app tree carries every dsh-win7 Win7-patched runtime piece
# unchanged from the extracted dsh-win7 0.3.0-rc.3-win7.1 installer payload.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File scripts\verify-runtime.ps1 [-AppDir <dist\stage\app>] [-DshWin7AppDir <extracted dsh-win7 app dir>]
#
# Checks:
#   - shell: net45 exe (v4.5 config), boot page, WebView2 SDK, factory payload (no officecli: DW-6)
#   - WebView2 Fixed Version 109.0.1518.78 (msedgewebview2.exe file version)
#   - dsh 0.3.0-rc.3 runtime + dsh-win7 patched node.exe v24.22.3, pwsh 7.2.24, primary-runtime (Python)
#   - every win7-runtime-overlay entry (dshw7/dsho, pty-winpty, rg.exe, libvips, onnxruntime) is
#     present and identical to the dsh-win7 installer payload; the LibreOffice overlay entries are
#     intentionally skipped because DW-6 removes the whole LibreOffice engine from the package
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
$nodeExe = Join-Path $AppDir 'runtime\primary-runtime\dependencies\node\bin\node.exe'
$dshRuntime = Join-Path $AppDir 'runtime\dsh-runtime'
$primary = Join-Path $AppDir 'runtime\primary-runtime'
$pwshDir = Join-Path $AppDir 'runtime\pwsh'
# WebView2 Fixed 109 lives in the staged app tree before packing; after installation it is the
# shared %LOCALAPPDATA%\WebView2\109.0.1518.78 copy (the installer no longer puts it under app\).
$wv2 = ''
$wvCandidates = @()
if ($env:LINKBOTS_WIN7_WEBVIEW2_DIR) { $wvCandidates += $env:LINKBOTS_WIN7_WEBVIEW2_DIR }
if ($env:LOCALAPPDATA) { $wvCandidates += (Join-Path $env:LOCALAPPDATA 'WebView2\109.0.1518.78') }
$wvCandidates += (Join-Path $AppDir 'WebView2')
$wv2 = $wvCandidates | Where-Object { Test-Path -LiteralPath (Join-Path $_ 'msedgewebview2.exe') } | Select-Object -First 1
if (-not $wv2) { $wv2 = Join-Path $AppDir 'WebView2' }

# ---- shell ----
Check (Test-Path -LiteralPath (Join-Path $AppDir 'LinkBots.exe')) 'shell: LinkBots.exe'
Check (-not (Test-Path -LiteralPath (Join-Path $AppDir 'LinkBots-win7.exe'))) 'shell: no stale LinkBots-win7.exe'
Check (Test-Path -LiteralPath (Join-Path $AppDir 'boot\boot.html')) 'shell: boot page'
Check (Test-Path -LiteralPath (Join-Path $AppDir 'Microsoft.Web.WebView2.Core.dll')) 'shell: WebView2 SDK'
$configText = ''
$configPath = Join-Path $AppDir 'LinkBots.exe.config'
if (Test-Path -LiteralPath $configPath) { $configText = Get-Content -LiteralPath $configPath -Raw }
Check ($configText -match 'v4\.5') 'shell: targets .NET Framework 4.5 (net45)'
Check (Test-Path -LiteralPath (Join-Path $AppDir 'factory\plugins\@kadaliao\dsh-bots\package.json')) 'factory: dsh-bots plugin'
Check (Test-Path -LiteralPath (Join-Path $AppDir 'factory\plugins\dshmarket\package.json')) 'factory: dshmarket plugin'
$answerSkill = Join-Path $AppDir 'factory\skills\answer-me-with-html'
$answerFiles = @('SKILL.md','scripts\am.mjs','references\codebase.md','references\settings.md','references\video.md','licenses\OFL-Bangers.txt')
Check ((@($answerFiles | Where-Object { -not (Test-Path -LiteralPath (Join-Path $answerSkill $_)) })).Count -eq 0) 'factory skill: answer-me-with-html files present'
$answerVersion = ''
if ((Test-Path -LiteralPath $nodeExe) -and (Test-Path -LiteralPath (Join-Path $answerSkill 'scripts\am.mjs'))) {
  $answerVersion = (& $nodeExe (Join-Path $answerSkill 'scripts\am.mjs') --version 2>$null | Select-Object -First 1)
}
Check ($answerVersion -eq '0.6.5') "factory skill: answer-me-with-html version 0.6.5 (got '$answerVersion')"
Check (Test-Path -LiteralPath (Join-Path $AppDir 'factory\plugins\dsh-weknora-library\package.json')) 'factory: dsh-weknora-library plugin'
Check (Test-Path -LiteralPath (Join-Path $AppDir 'factory\plugins\dsh-weknora-library\lib\client.js')) 'factory: dsh-weknora-library client bundle'
$dshBotsClient = Join-Path $AppDir 'factory\plugins\@kadaliao\dsh-bots\client.js'
$dshBotsPatched = $false
if (Test-Path -LiteralPath $dshBotsClient) {
  $clientText = [System.IO.File]::ReadAllText($dshBotsClient)
  $dshBotsPatched = $clientText.Contains('const mixColor =') -and -not $clientText.Contains('color-mix(in srgb, ${') -and -not $clientText.Contains('color-mix(in srgb, var(')
}
Check $dshBotsPatched 'factory: dsh-bots client patched for Chromium 109 (no CSS color-mix())'
# ---- dsh-bots provenance: packaged from the latest origin/main, local templates kept, key fixes in ----
$botsBuildPath = Join-Path $AppDir 'factory\plugins\@kadaliao\dsh-bots\dsh-bots-build.json'
$botsBuildOk = $false
$botsBuildMsg = 'factory: dsh-bots provenance (dsh-bots-build.json with origin/main commit)'
if (Test-Path -LiteralPath $botsBuildPath) {
  $botsBuild = Get-Content -LiteralPath $botsBuildPath -Raw | ConvertFrom-Json
  $botsBuildOk = $botsBuild.commit -match '^[0-9a-f]{40}$'
  $botsRepo = 'E:\dsbot-work\dsh-bots'
  $expectedMain = ''
  $expectedLabel = 'origin/main'
  # Prefer GitHub's current main when gh is available; fall back to the local origin/main ref.
  $ghCmd = Get-Command gh -ErrorAction SilentlyContinue
  if ($botsBuildOk -and $ghCmd) {
    try {
      $apiJson = (& gh api 'repos/bobowsh/dsh-bots/commits/main' 2>$null | Out-String)
      if ($LASTEXITCODE -eq 0 -and $apiJson) {
        $apiObj = $apiJson | ConvertFrom-Json
        if ($apiObj.sha -match '^[0-9a-f]{40}$') { $expectedMain = $apiObj.sha; $expectedLabel = 'GitHub main' }
      }
    } catch { }
  }
  if (-not $expectedMain -and (Test-Path -LiteralPath (Join-Path $botsRepo '.git'))) {
    $originMain = (& git -C $botsRepo rev-parse --verify origin/main 2>$null | Select-Object -First 1)
    if ($originMain -match '^[0-9a-f]{40}$') { $expectedMain = $originMain }
  }
  if ($botsBuildOk -and $expectedMain) {
    if ($expectedMain -ne $botsBuild.commit) {
      $botsBuildOk = $false
      $botsBuildMsg = "factory: dsh-bots is stale (packaged $($botsBuild.commit.Substring(0,7)), $expectedLabel is $($expectedMain.Substring(0,7)))"
    } else {
      $botsBuildMsg = "factory: dsh-bots from $expectedLabel $($botsBuild.commit.Substring(0,7)) (version $($botsBuild.version), fetched=$($botsBuild.fetched), source=$($botsBuild.source))"
    }
  }
  if ($botsBuildOk) {
    $tplPath = Join-Path $AppDir 'factory\plugins\@kadaliao\dsh-bots\lib\templates.mjs'
    $tplOk = (Test-Path -LiteralPath $tplPath) -and ((Get-FileHash -LiteralPath $tplPath -Algorithm SHA256).Hash.ToLowerInvariant() -eq $botsBuild.localTemplatesSha256)
    Check $tplOk 'factory: dsh-bots local expert templates (lib/templates.mjs) preserved and match the recorded sha256'
  }
}
Check $botsBuildOk $botsBuildMsg
$botsClient = ''
$botsIndex = ''
if (Test-Path -LiteralPath $dshBotsClient) { $botsClient = [System.IO.File]::ReadAllText($dshBotsClient) }
$botsIndexPath = Join-Path $AppDir 'factory\plugins\@kadaliao\dsh-bots\index.js'
if (Test-Path -LiteralPath $botsIndexPath) { $botsIndex = [System.IO.File]::ReadAllText($botsIndexPath) }
Check ($botsClient.Contains('function LegacyImportModal({ t, onClose, onDone, toast, canPick, env })') -and $botsClient.Contains('globalThis.__DSH_DIRECTORY_PICKER__') -and $botsClient.Contains('canPickDirectory')) 'factory: dsh-bots carries the #141 folder-picker fix (env.pickDirectory + __DSH_DIRECTORY_PICKER__)'
Check ($botsClient.Contains('dshb-board-card') -or $botsIndex.Length -gt 500000) 'factory: dsh-bots index/client bundles are the latest main build'
# ---- factory package (installer-time seeding): manifest matches the factory tree, seed script + 7z in place ----
$fmPath = Join-Path $AppDir 'install\factory-manifest.json'
$fmOk = $false
$fmMsg = 'factory package: manifest matches factory tree (plugins/skills), seed script present'
if (Test-Path -LiteralPath $fmPath) {
  $fm = Get-Content -LiteralPath $fmPath -Raw | ConvertFrom-Json
  $pluginCount = @(Get-ChildItem -LiteralPath (Join-Path $AppDir 'factory\plugins') -Recurse -File -ErrorAction SilentlyContinue).Count
  $skillCount = @(Get-ChildItem -LiteralPath (Join-Path $AppDir 'factory\skills') -Recurse -File -ErrorAction SilentlyContinue).Count
  $manifestPlugin = @($fm.files.PSObject.Properties | Where-Object { $_.Name -like 'profiles/linkbot/node_modules/*' }).Count
  $manifestSkill = @($fm.files.PSObject.Properties | Where-Object { $_.Name -like 'skills/*' }).Count
  $seedScript = Join-Path $AppDir 'install\seed-factory.mjs'
  $profileTpl = Join-Path $AppDir 'install\factory-manifest.json'
  $fmOk = ($manifestPlugin -eq $pluginCount) -and ($manifestSkill -eq $skillCount) -and ($manifestPlugin -gt 0) -and ($manifestSkill -gt 0) -and (Test-Path -LiteralPath $seedScript)
  $fmMsg = "factory package: manifest matches factory tree (plugins $manifestPlugin/$pluginCount, skills $manifestSkill/$skillCount) + seed-factory.mjs"
}
Check $fmOk $fmMsg
$factoryPkg = Join-Path (Split-Path -Parent $AppDir) 'factory.7z'
$installedData = Join-Path (Split-Path -Parent $AppDir) 'data\.factory-manifest.json'
Check ((Test-Path -LiteralPath $factoryPkg) -or (Test-Path -LiteralPath $installedData)) 'factory package: factory.7z in the stage dir or installed data manifest present'
# DW-6 / #4: officecli (binary + skill) is removed from the package.
Check (-not (Test-Path -LiteralPath (Join-Path $AppDir 'officecli\runtime\officecli.exe'))) 'DW-6: officecli tool removed (no officecli\runtime\officecli.exe)'
Check (-not (Test-Path -LiteralPath (Join-Path $AppDir 'factory\skills\officecli'))) 'DW-6: officecli skill removed (no factory\skills\officecli)'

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
} else { Check $false 'runtime\primary-runtime\dependencies\node\bin\node.exe' }
Check (-not (Test-Path -LiteralPath (Join-Path $AppDir 'runtime\node.exe'))) 'runtime: no duplicate runtime\node.exe'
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
    # DW-6: LibreOffice is intentionally not shipped; skip its overlay entries here and assert
    # absence explicitly below instead of treating the missing files as a verification failure.
    if ($rel -like '*libreoffice-kit*') { continue }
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
    if ($rel -like '*libreoffice-kit*') { continue }  # DW-6: intentionally removed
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
$nodeForCheck = Join-Path $AppDir 'runtime\primary-runtime\dependencies\node\bin\node.exe'
if ((Test-Path -LiteralPath $check109) -and (Test-Path -LiteralPath $nodeForCheck)) {
  $scanOutput = & $nodeForCheck $check109 $AppDir 2>&1
  $scanCode = $LASTEXITCODE
  Check ($scanCode -eq 0) 'chromium109: browser bundles covered (JS polyfills, CSS color-mix/light-dark fallback, dsh-bots patch)'
  if ($scanCode -ne 0) { $scanOutput | ForEach-Object { Write-Host "  $_" } }
}

# ---- DW-6: the LibreOffice engine is intentionally absent (issue #4) ----
# dsh-office-kit itself stays mounted so Office tools fail cleanly with an "unavailable" message
# instead of crashing; only the engine packages are removed. The WASM package must not be present,
# otherwise Kit could silently fall back to it, which the removal decision forbids.
$loAbsent = @(
  'node_modules\@deepseek-ai\libreoffice-kit-win32-x64',
  'node_modules\@deepseek-ai\libreoffice-kit-wasm',
  'node_modules\@deepseek-ai\libreoffice-kit'
)
foreach ($rel in $loAbsent) {
  Check (-not (Test-Path -LiteralPath (Join-Path $dshRuntime $rel))) "DW-6: removed $rel"
}
Check (Test-Path -LiteralPath (Join-Path $dshRuntime 'node_modules\@deepseek-ai\dsh-office-kit\package.json')) 'DW-6: dsh-office-kit provider kept for a clean "unavailable" tool result'

# ---- no debug symbols ----
$pdbCount = @(Get-ChildItem -LiteralPath $AppDir -Recurse -File -Filter *.pdb -ErrorAction SilentlyContinue).Count
Check ($pdbCount -eq 0) "no .pdb files in the app tree (found $pdbCount)"

Write-Host "verify-runtime: $($script:passed) passed, $($script:failed) failed"
if ($script:failed -eq 0) { exit 0 } else { exit 1 }
