# Build the LinkBots-win7 shell: dotnet publish to dist\app.
# Usage: powershell -ExecutionPolicy Bypass -File scripts\build.ps1
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$outDir = Join-Path $root 'dist\app'
# Publish into a clean directory so a renamed assembly never leaves the old exe/config behind.
if (Test-Path -LiteralPath $outDir) { Remove-Item -LiteralPath $outDir -Recurse -Force }
dotnet publish (Join-Path $root 'src\LinkBots-win7\LinkBots-win7.csproj') -c Release -o $outDir
if ($LASTEXITCODE -ne 0) { throw "dotnet publish failed: $LASTEXITCODE" }
Write-Host "app -> $outDir"
