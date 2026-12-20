# Run the LinkBots-win7 test suites.
#   - tests\LinkBots-win7.Tests: C# 6 / net45 console test runner (offline, no test packages)
#   - tests\inject.test.mjs: Node checks for the injected WebView2 scripts (Chromium 109 polyfills)
#   - node --check on every inject\*.js
# Usage: powershell -ExecutionPolicy Bypass -File scripts\test.ps1
param(
  [string]$Dotnet = '',
  [string]$Node = ''
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

if (-not $Dotnet) {
  $Dotnet = @(
    (Get-Command dotnet -ErrorAction SilentlyContinue | ForEach-Object { $_.Source }),
    'E:\dsbot-work\dsh-win7-git\tools\dotnet10\dotnet.exe'
  ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
}
if (-not $Node) {
  $Node = @(
    (Get-Command node -ErrorAction SilentlyContinue | ForEach-Object { $_.Source })
  ) | Where-Object { $_ } | Select-Object -First 1
}
if (-not $Dotnet) { throw 'dotnet not found' }
if (-not $Node) { throw 'node not found' }

Write-Host '== C# tests (net45, C# 6) =='
& $Dotnet run --project (Join-Path $root 'tests\LinkBots-win7.Tests\LinkBots-win7.Tests.csproj') -c Release
if ($LASTEXITCODE -ne 0) { throw "C# tests failed: $LASTEXITCODE" }

Write-Host '== inject JS syntax =='
Get-ChildItem (Join-Path $root 'src\LinkBots-win7\inject') -Filter *.js | ForEach-Object {
  & $Node --check $_.FullName
  if ($LASTEXITCODE -ne 0) { throw "JS syntax failed: $($_.Name)" }
}
Write-Host 'OK'

Write-Host '== inject JS behaviour =='
& $Node (Join-Path $root 'tests\inject.test.mjs')
if ($LASTEXITCODE -ne 0) { throw "inject JS tests failed: $LASTEXITCODE" }

Write-Host '== factory seed (installer-time 7z seeding) =='
& $Node (Join-Path $root 'tests\factory-seed.test.mjs')
if ($LASTEXITCODE -ne 0) { throw "factory seed tests failed: $LASTEXITCODE" }

Write-Host '== WebView2 install decision (system pv vs bundled fallback) =='
& $Node (Join-Path $root 'tests\webview2-install.test.mjs')
if ($LASTEXITCODE -ne 0) { throw "WebView2 install decision tests failed: $LASTEXITCODE" }

Write-Host '== LibreOffice removal + installer rename (DW-6 / #4) =='
& $Node (Join-Path $root 'tests\libreoffice-removal.test.mjs')
if ($LASTEXITCODE -ne 0) { throw "LibreOffice removal tests failed: $LASTEXITCODE" }

Write-Host '== uninstall cleanup (install tree removal) =='
& $Node (Join-Path $root 'tests\uninstall-cleanup.test.mjs')
if ($LASTEXITCODE -ne 0) { throw "uninstall cleanup tests failed: $LASTEXITCODE" }

Write-Host '== installer extract retry =='
& $Node (Join-Path $root 'tests\installer-extract-retry.test.mjs')
if ($LASTEXITCODE -ne 0) { throw "installer extract retry tests failed: $LASTEXITCODE" }

Write-Host 'all tests passed'
