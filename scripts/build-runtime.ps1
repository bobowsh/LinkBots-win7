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
  # dsh-bots: the latest main (includes #141 folder picker, #138/#139/#142/#146/#147/#148) plus the
  # local lib/templates.mjs expert templates. Copied over the older copy in the LinkBotsCs factory.
  [string]$DshBotsSourceDir = 'E:\dsbot-work\dsh-bots',
  [string]$DshBotsRef = 'origin/main',
  [string]$DshWin7Out = 'E:\dsbot-work\dsh-win7-git\out',
  [string]$SevenZip = '',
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
foreach ($p in @($asarDsh, $unpackedDsh, $nodeExe, (Join-Path $WebView2Dir 'msedgewebview2.exe'), (Join-Path $FactorySourceDir 'factory'))) {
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

# DW-6 / issue #4: remove the LibreOffice engine from the shipped tree. The dsh-office-kit README
# says application packaging must reject a missing native engine instead of silently falling back
# to WASM; here the removal is an explicit product decision (the shell gives up Office preview /
# conversion / recalculation / legacy-format opening). All three engine packages are removed, so no
# WASM engine is left to be silently selected. verify-runtime asserts all three are absent.
$libreOfficePackages = @(
  'node_modules\@deepseek-ai\libreoffice-kit-win32-x64',
  'node_modules\@deepseek-ai\libreoffice-kit-wasm',
  'node_modules\@deepseek-ai\libreoffice-kit'
)
foreach ($rel in $libreOfficePackages) {
  $target = Join-Path $runtimeDst $rel
  if (Test-Path -LiteralPath $target) {
    Write-Host "DW-6: removing LibreOffice package $rel"
    Remove-Item -LiteralPath $target -Recurse -Force
  }
}

# 3. the dsh-win7 primary runtime (Win7-patched node.exe, Python, pnpm, wheels). The shell and
# officecli use its node.exe directly; there is no second runtime\node.exe copy.
Copy-Tree (Join-Path $runtimeSrc 'primary-runtime') (Join-Path $OutDir 'runtime\primary-runtime')

# 4. dsh-win7's bundled PowerShell 7 (prepended to PATH on Windows 7 by the shell)
Copy-Tree (Join-Path $runtimeSrc 'pwsh') (Join-Path $OutDir 'runtime\pwsh')

# 5. WebView2 Fixed Version 109.0.1518.78 (the last Win7-compatible Chromium: 109)
Copy-Tree $WebView2Dir (Join-Path $OutDir 'WebView2')

# 6. LinkBots factory payload (the officecli tool is not shipped: DW-6 / issue #4)
Copy-Tree (Join-Path $FactorySourceDir 'factory') (Join-Path $OutDir 'factory')
# DW-6 / issue #4: officecli (the OfficeCLI binary and its skill) is not shipped any more. The skill
# points at a tool that no longer exists, so drop it from the factory tree too.
$officeCliSkill = Join-Path $OutDir 'factory\skills\officecli'
if (Test-Path -LiteralPath $officeCliSkill) {
  Write-Host 'DW-6: removing the officecli skill from factory\skills'
  Remove-Item -LiteralPath $officeCliSkill -Recurse -Force
}
$officeCliDir = Join-Path $OutDir 'officecli'
if (Test-Path -LiteralPath $officeCliDir) { Remove-Item -LiteralPath $officeCliDir -Recurse -Force }
# 6b. factory skills vendored in this repo (answer-me-with-html 0.6.5). Copy each skill directory
# over the LinkBotsCs factory so the installer's factory.7z seeds it into data\skills on install.
$repoSkills = Join-Path $root 'factory-skills'
if (Test-Path -LiteralPath $repoSkills) {
  Get-ChildItem -LiteralPath $repoSkills -Directory | ForEach-Object {
    $skillDst = Join-Path $OutDir ('factory\skills\' + $_.Name)
    if (Test-Path -LiteralPath $skillDst) { Remove-Item -LiteralPath $skillDst -Recurse -Force }
    Copy-Tree $_.FullName $skillDst
  }
}
# dsh-weknora-library (left sidebar "资料库"): its package files, without the repo furniture.
if ($WeKnoraSourceDir -and (Test-Path -LiteralPath $WeKnoraSourceDir)) {
  $wkDst = Join-Path $OutDir 'factory\plugins\dsh-weknora-library'
  if (Test-Path -LiteralPath $wkDst) { Remove-Item -LiteralPath $wkDst -Recurse -Force }
  $wk = Start-Process -FilePath 'robocopy' -ArgumentList @("`"$WeKnoraSourceDir`"", "`"$wkDst`"", '/E', '/NFL', '/NDL', '/NJH', '/NJS', '/NP', '/R:1', '/W:1', '/XD', '.git', '.worktrees', 'node_modules', '.npm-cache', '/XF', '*.pdb') -Wait -PassThru -NoNewWindow
  if ($wk.ExitCode -ge 8) { throw "robocopy failed ($($wk.ExitCode)): dsh-weknora-library" }
}
# dsh-bots: ALWAYS package the latest origin/main (all merged PRs) from the dsh-bots repo, never a
# stale copy from the LinkBotsCs factory. The ref is extracted with `git archive` (the working tree
# is left alone), the local expert templates (untracked lib/templates.mjs) are overlaid, the
# Chromium 109 client patch is applied below, and the commit sha is recorded in the package and in
# dist\build-info.json. A blocked `git fetch` falls back to the existing origin/main ref and says so.
if ($DshBotsSourceDir -and (Test-Path -LiteralPath $DshBotsSourceDir)) {
  $dbDst = Join-Path $OutDir 'factory\plugins\@kadaliao\dsh-bots'
  if (Test-Path -LiteralPath $dbDst) { Remove-Item -LiteralPath $dbDst -Recurse -Force }
  New-Item -ItemType Directory -Path $dbDst -Force | Out-Null
  $dbRef = $DshBotsRef
  $dbCommit = ''
  $dbFetched = $false
  $dbSource = 'local-tree'
  $dbRepoUrl = ''
  $dbSrc = $DshBotsSourceDir
  $dbTmp = ''
  if (Test-Path -LiteralPath (Join-Path $DshBotsSourceDir '.git')) {
    $dbRepoUrl = (& git -C $DshBotsSourceDir remote get-url origin 2>$null | Select-Object -First 1)
    $dbLocalCommit = (& git -C $DshBotsSourceDir rev-parse --verify $dbRef 2>$null | Select-Object -First 1)
    if ($dbRef -like 'origin/*') {
      $oldPrompt = $env:GIT_TERMINAL_PROMPT
      $env:GIT_TERMINAL_PROMPT = '0'
      $fetchArgs = @('-C', "`"$DshBotsSourceDir`"", '-c', 'http.sslBackend=openssl', '-c', 'http.sslCAInfo=c:/Program Files/Git/mingw64/ssl/certs/ca-bundle.crt', '-c', 'http.lowSpeedLimit=1000', '-c', 'http.lowSpeedTime=8', 'fetch', 'origin', 'main', '--quiet')
      $fp = Start-Process -FilePath 'git' -ArgumentList $fetchArgs -PassThru -WindowStyle Hidden
      if (-not $fp.WaitForExit(30000)) { try { $fp.Kill() } catch { }; Write-Host 'warning: git fetch origin main timed out; trying GitHub API fallback' }
      else { $dbFetched = ($fp.ExitCode -eq 0); if (-not $dbFetched) { Write-Host 'warning: git fetch origin main failed; trying GitHub API fallback' } }
      $env:GIT_TERMINAL_PROMPT = $oldPrompt
      if ($dbFetched) { $dbLocalCommit = (& git -C $DshBotsSourceDir rev-parse --verify $dbRef 2>$null | Select-Object -First 1); $dbSource = 'github-git-fetch' }
    }
    if ($dbFetched -or $dbRef -notlike 'origin/*') {
      $dbCommit = $dbLocalCommit
      if (-not $dbCommit -or $dbCommit -notmatch '^[0-9a-f]{40}$') { throw "cannot resolve $dbRef in $DshBotsSourceDir (got '$dbCommit')" }
      $dbTmp = Join-Path ([System.IO.Path]::GetTempPath()) ('dsh-bots-' + [guid]::NewGuid().ToString('N'))
      New-Item -ItemType Directory -Path $dbTmp -Force | Out-Null
      $zip = Join-Path $dbTmp 'src.zip'
      & git -C $DshBotsSourceDir archive --format=zip "--output=$zip" $dbCommit
      if ($LASTEXITCODE -ne 0) { throw "git archive $dbCommit failed: $LASTEXITCODE" }
      Expand-Archive -LiteralPath $zip -DestinationPath $dbTmp -Force
      Remove-Item -LiteralPath $zip -Force
      $dbSrc = $dbTmp
    } else {
      # git fetch failed (GitHub HTTPS often times out here): ask GitHub API for main and download
      # its zipball when it moved; only fall back to the local origin/main ref when gh is unavailable.
      $slug = ''
      if ($dbRepoUrl -match 'github\.com[:/]+([^/]+)/([^/]+?)(?:\.git)?$') { $slug = "$($Matches[1])/$($Matches[2])" }
      $ghCmd = Get-Command gh -ErrorAction SilentlyContinue
      $remoteMain = ''
      if ($slug -and $ghCmd) {
        try {
          $apiJson = (& gh api "repos/$slug/commits/main" 2>$null | Out-String)
          if ($LASTEXITCODE -eq 0 -and $apiJson) {
            $apiObj = $apiJson | ConvertFrom-Json
            if ($apiObj.sha -match '^[0-9a-f]{40}$') { $remoteMain = $apiObj.sha }
          }
        } catch { }
      }
      if ($remoteMain -and $remoteMain -ne $dbLocalCommit) {
        Write-Host "dsh-bots: git fetch blocked; downloading $remoteMain ($slug) from GitHub API"
        $dbTmp = Join-Path ([System.IO.Path]::GetTempPath()) ('dsh-bots-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $dbTmp -Force | Out-Null
        $zip = Join-Path $dbTmp 'src.zip'
        $errFile = Join-Path $dbTmp 'gh-error.txt'
        $gp = Start-Process -FilePath 'gh' -ArgumentList @('api', "repos/$slug/zipball/$remoteMain") -RedirectStandardOutput $zip -RedirectStandardError $errFile -Wait -PassThru -NoNewWindow
        if ($gp.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $zip) -or (Get-Item -LiteralPath $zip).Length -lt 1000) {
          $msg = ''
          if (Test-Path -LiteralPath $errFile) { $msg = (Get-Content -LiteralPath $errFile -Raw) }
          throw "dsh-bots: GitHub API download of $remoteMain failed (exit $($gp.ExitCode)): $msg"
        }
        $xdir = Join-Path $dbTmp 'x'
        Expand-Archive -LiteralPath $zip -DestinationPath $xdir -Force
        $top = Get-ChildItem -LiteralPath $xdir -Directory | Select-Object -First 1
        if (-not $top) { throw 'dsh-bots: GitHub zipball had no top-level folder' }
        $dbSrc = $top.FullName
        $dbCommit = $remoteMain
        $dbFetched = $true
        $dbSource = 'github-api'
      } else {
        if ($remoteMain -and $remoteMain -eq $dbLocalCommit) {
          $dbSource = 'github-api-verified (local origin/main archive)'
        } else {
          Write-Host 'warning: git fetch origin main failed and GitHub API check unavailable; using the existing origin/main ref'
          $dbSource = 'local-origin/main'
        }
        $dbCommit = $dbLocalCommit
        if (-not $dbCommit -or $dbCommit -notmatch '^[0-9a-f]{40}$') { throw "cannot resolve $dbRef in $DshBotsSourceDir (got '$dbCommit')" }
        $dbTmp = Join-Path ([System.IO.Path]::GetTempPath()) ('dsh-bots-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $dbTmp -Force | Out-Null
        $zip = Join-Path $dbTmp 'src.zip'
        & git -C $DshBotsSourceDir archive --format=zip "--output=$zip" $dbCommit
        if ($LASTEXITCODE -ne 0) { throw "git archive $dbCommit failed: $LASTEXITCODE" }
        Expand-Archive -LiteralPath $zip -DestinationPath $dbTmp -Force
        Remove-Item -LiteralPath $zip -Force
        $dbSrc = $dbTmp
      }
    }
  }
  $db = Start-Process -FilePath 'robocopy' -ArgumentList @("`"$dbSrc`"", "`"$dbDst`"", '/E', '/NFL', '/NDL', '/NJH', '/NJS', '/NP', '/R:1', '/W:1', '/XD', '.git', 'test', 'tmp', 'acl-recovery-out', 'node_modules', '.worktrees', '.github', 'docs', 'mobile', 'relay', 'scripts', '/XF', '*.log', '*.7z', '*.7z.001', '*.7z.002', 'API.md', '.gitignore') -Wait -PassThru -NoNewWindow
  if ($db.ExitCode -ge 8) { throw "robocopy failed ($($db.ExitCode)): dsh-bots" }
  if ($dbTmp) { Remove-Item -LiteralPath $dbTmp -Recurse -Force -ErrorAction SilentlyContinue }
  # Local expert templates (untracked in the dsh-bots repo): always overlay from the working tree.
  $tplSrc = Join-Path $DshBotsSourceDir 'lib\templates.mjs'
  if (Test-Path -LiteralPath $tplSrc) {
    Copy-Item -LiteralPath $tplSrc -Destination (Join-Path $dbDst 'lib\templates.mjs') -Force
  }
  if (-not (Test-Path -LiteralPath (Join-Path $dbDst 'lib\templates.mjs'))) { throw 'dsh-bots: missing local expert templates lib\templates.mjs' }
  $tplSha = (Get-FileHash -LiteralPath (Join-Path $dbDst 'lib\templates.mjs') -Algorithm SHA256).Hash.ToLowerInvariant()
  $pkg = Get-Content -LiteralPath (Join-Path $dbDst 'package.json') -Raw | ConvertFrom-Json
  $bInfo = [ordered]@{
    repo = $dbRepoUrl
    ref = $dbRef
    commit = $(if ($dbCommit) { $dbCommit } else { 'unknown' })
    fetched = $dbFetched
    source = $dbSource
    version = $pkg.version
    localTemplates = 'lib/templates.mjs'
    localTemplatesSha256 = $tplSha
    chromium109Patch = 'scripts/patch-dsh-bots-client.mjs'
    packagedAt = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
  }
  $bInfo | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $dbDst 'dsh-bots-build.json') -Encoding UTF8
  Write-Host "dsh-bots: $dbRef $dbCommit (version $($pkg.version), fetched=$dbFetched, source=$dbSource, templates sha256 $($tplSha.Substring(0,12))...)"
}
# dsh-bots 0.27.3 colours its UI with CSS color-mix() (Chromium 111+); WebView2 Fixed 109 drops
# those declarations (transparent avatars, missing tints), so patch the bundled client bundle.
$dshBotsDir = Join-Path $OutDir 'factory\plugins\@kadaliao\dsh-bots'
$stageNode = Join-Path $OutDir 'runtime\primary-runtime\dependencies\node\bin\node.exe'
if ((Test-Path -LiteralPath $dshBotsDir) -and (Test-Path -LiteralPath $stageNode)) {
  & $stageNode (Join-Path $root 'scripts\patch-dsh-bots-client.mjs') $dshBotsDir
  if ($LASTEXITCODE -ne 0) { throw "patch-dsh-bots-client failed: $LASTEXITCODE" }
}
# No debug symbols in the shipped tree.
Get-ChildItem $OutDir -Recurse -File -Filter *.pdb -ErrorAction SilentlyContinue | Remove-Item -Force

# Factory package for the installer: app\factory plugins/skills + profile template in one 7z
# (archive root = data\), its SHA-256 manifest + seed script under app\install\.
if (-not $SevenZip) {
  $SevenZip = @('D:\LinkBots\app\resources\tools\7za.exe', (Join-Path $root 'tools\7za.exe'), 'C:\Program Files\7-Zip\7z.exe') | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
  if (-not $SevenZip) { $cmd = Get-Command 7za.exe -ErrorAction SilentlyContinue; if ($cmd) { $SevenZip = $cmd.Source } }
}
if (-not $SevenZip -or -not (Test-Path -LiteralPath $SevenZip)) { throw '7za.exe not found for the factory package (pass -SevenZip).' }
$factoryPkg = Join-Path (Split-Path -Parent $OutDir) 'factory.7z'
$stageNodeForFactory = Join-Path $OutDir 'runtime\primary-runtime\dependencies\node\bin\node.exe'
& $stageNodeForFactory (Join-Path $root 'scripts\build-factory-package.mjs') $OutDir $factoryPkg $SevenZip
if ($LASTEXITCODE -ne 0) { throw "build-factory-package failed: $LASTEXITCODE" }

Write-Host "staged -> $OutDir"
& (Join-Path $PSScriptRoot 'verify-runtime.ps1') -AppDir $OutDir -DshWin7AppDir $DshWin7AppDir -DshWin7Out $DshWin7Out
if ($LASTEXITCODE -ne 0) { throw "runtime verification failed: $LASTEXITCODE" }
