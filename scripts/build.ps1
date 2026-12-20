# Build the LinkBots-win7 shell: dotnet publish to dist\app.
# Usage: powershell -ExecutionPolicy Bypass -File scripts\build.ps1
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
dotnet publish (Join-Path $root 'src\LinkBots-win7\LinkBots-win7.csproj') -c Release -o (Join-Path $root 'dist\app')
if ($LASTEXITCODE -ne 0) { throw "dotnet publish failed: $LASTEXITCODE" }
Write-Host "app -> $(Join-Path $root 'dist\app')"
