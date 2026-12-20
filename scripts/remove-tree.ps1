# Delete the LinkBots-win7 install tree and the per-user state.
#
# NSIS's own `RMDir /r` fails on this payload (it reports an error and leaves ~30k files behind:
# the tree is very deep and very large), so the uninstaller runs this script instead. PowerShell's
# Remove-Item -Recurse -Force handles the deep paths; the bundled pwsh 7 (.NET 6+) is used when it
# is available, Windows PowerShell 5.1 on Win7 otherwise.
#
# The paths come from the environment (LINKBOTS_UNINST_DIR / LINKBOTS_UNINST_APPDATA), never
# interpolated into the script, so quotes or spaces in them are safe.
$ErrorActionPreference = 'SilentlyContinue'

$dir = $env:LINKBOTS_UNINST_DIR
$appData = $env:LINKBOTS_UNINST_APPDATA

# Stop any process still using the install tree, so its files can be deleted. This was done as an
# inline `nsExec::ExecToLog` command in the NSIS script before, but the quoting there was fragile:
# on a real uninstall the shell/node/dsh-cua children stayed alive and held ~90 MB of files back.
# Doing it here (a real .ps1 file) avoids the escaping entirely. The uninstaller runs from its
# own temp copy, so none of these processes can be the uninstaller itself.
function Stop-InstallProcesses {
    if (-not $dir) { return }
    $all = if (Get-Command Get-CimInstance -ErrorAction SilentlyContinue) {
        Get-CimInstance Win32_Process
    } else {
        Get-WmiObject Win32_Process  # Windows PowerShell 2.0 on Win7 SP1
    }
    $names = @('LinkBots.exe', 'node.exe', 'msedgewebview2.exe', 'dsh-cua-windows.exe', 'dsoffice.exe', 'python.exe', 'pwsh.exe')
    # Match on the process's OWN executable path only. Matching the command line would also catch
    # unrelated processes that merely mention the path in an argument (e.g. the shell that ran
    # this uninstaller, or a test harness), and stopping those would kill the caller. The trailing
    # separator keeps C:\App\LinkBots-win7 from matching a sibling C:\App\LinkBots-win7-old.
    # Exclude this very process: it is normally started by the system PowerShell outside the tree,
    # but if it ever runs from the tree (or the list contains it for any reason) stopping it would
    # end the cleanup halfway.
    $prefix = $dir.TrimEnd('\') + '\'
    $victims = $all | Where-Object {
        if ($_.ProcessId -eq $PID) { return $false }
        if ($names -notcontains $_.Name) { return $false }
        $exe = $_.ExecutablePath
        $exe -and $exe.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)
    }
    foreach ($v in $victims) {
        Stop-Process -Id $v.ProcessId -Force -ErrorAction SilentlyContinue
    }
    if ($victims) { Start-Sleep -Milliseconds 800 }
}

function Remove-Tree([string]$path) {
    if (-not $path) { return $true }
    if (-not (Test-Path -LiteralPath $path)) { return $true }
    # The \\?\ prefix lets the long paths (>260 chars) go through; without it Remove-Item fails on
    # the deepest entries of the runtime tree.
    $long = if ($path.Length -gt 240) { '\\?\' + $path } else { $path }
    Remove-Item -LiteralPath $long -Recurse -Force -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $path) {
        # Second pass: processes may have closed a moment later, or files carry read-only/system
        # attributes; clear them and retry.
        Stop-InstallProcesses
        Get-ChildItem -LiteralPath $path -Recurse -Force -ErrorAction SilentlyContinue |
            ForEach-Object { $_.Attributes = 'Normal' }
        Remove-Item -LiteralPath $long -Recurse -Force -ErrorAction SilentlyContinue
    }
    if (Test-Path -LiteralPath $path) {
        Write-Output "LEFTOVER: $path"
        return $false
    }
    Write-Output "removed: $path"
    return $true
}

Stop-InstallProcesses
# Always attempt BOTH trees, even when the install tree cannot be fully removed: the per-user state
# (cookies, WebView2 cache, logs) must not be left behind just because one file in app\ was locked.
$ok = Remove-Tree $dir
$ok = (Remove-Tree (Join-Path $appData 'LinkBots-win7')) -and $ok
if (-not $ok) { exit 1 }
exit 0
