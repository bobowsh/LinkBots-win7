// Regression guard for the uninstall cleanup (issue: uninstall left the install tree behind).
//
// Root cause: NSIS's own `RMDir /r` fails on this payload (very deep/large runtime tree): it
// reports an error and leaves ~30k files behind, while the uninstaller still exits 0 and deletes
// the registry keys - so the install directory survived. The tree is now deleted by a PowerShell
// helper (scripts\remove-tree.ps1) that ships in the payload as app\install\remove-tree.ps1.
//
// These checks are static (the NSIS script cannot be unit tested offline); the real behaviour is
// verified on the machine by the acceptance run (install -> /S uninstall -> no residue).
import { readFileSync, existsSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const nsi = readFileSync(path.join(root, 'installer', 'LinkBots-win7.nsi'), 'utf8');
const helper = readFileSync(path.join(root, 'scripts', 'remove-tree.ps1'), 'utf8');
const factory = readFileSync(path.join(root, 'scripts', 'build-factory-package.mjs'), 'utf8');

let passed = 0;
const failures = [];
function check(condition, name) {
  if (condition) passed++;
  else { failures.push(name); console.log('FAIL: ' + name); }
}

// The helper must ship in the payload, or the uninstaller cannot find it.
check(factory.includes('remove-tree.ps1'), 'build-factory-package.mjs ships remove-tree.ps1 into app\\install');
check(existsSync(path.join(root, 'scripts', 'remove-tree.ps1')), 'scripts\\remove-tree.ps1 exists');

// The uninstaller must run the helper before falling back to RMDir /r.
check(nsi.includes('remove-tree.ps1'), 'NSIS references the remove-tree helper');
check(nsi.includes('CopyFiles "$INSTDIR\\app\\install\\${REMOVE_TREE_NAME}"'), 'NSIS copies the helper out of the install tree');
check(nsi.includes('-File "$PLUGINSDIR\\${REMOVE_TREE_NAME}"'), 'NSIS runs the helper with PowerShell');
check(nsi.includes('RMDir /r "$INSTDIR"'), 'NSIS keeps RMDir /r as the fallback');

// The helper deletes both trees and reports leftovers instead of failing silently.
check(helper.includes('Remove-Item -LiteralPath $long -Recurse -Force'), 'helper removes the tree recursively');
check(helper.includes('\\\\?\\'), 'helper uses the long-path prefix for deep paths');
check(helper.includes("Remove-Tree $dir"), 'helper deletes the install tree');
check(helper.includes("Remove-Tree (Join-Path $appData 'LinkBots-win7')"), 'helper deletes the per-user state');
check(helper.includes('LEFTOVER:'), 'helper reports leftovers instead of exiting 0 silently');
check(helper.includes('exit 1'), 'helper exits non-zero when something is left behind');

// The install dir must be resolved safely: a candidate is only accepted when it really is our
// install (app\LinkBots.exe), otherwise the cleanup could target an unrelated folder.
check(nsi.includes('${IfNot} ${FileExists} "$INSTDIR\\app\\LinkBots.exe"'),
  'NSIS validates the install dir before deleting');
check(nsi.includes('未找到 LinkBots-win7 安装目录（跳过删除）'), 'NSIS skips the deletion when the dir is not ours');
check(nsi.includes('InstallLocation'), 'NSIS has a third fallback (the registry InstallLocation)');

// The paths must reach the script through the environment, never interpolated into it.
check(nsi.includes('LINKBOTS_UNINST_DIR'), 'NSIS passes the install dir through the environment');
check(nsi.includes('LINKBOTS_UNINST_APPDATA'), 'NSIS passes the appdata dir through the environment');
check(helper.includes('$env:LINKBOTS_UNINST_DIR'), 'helper reads the install dir from the environment');
check(helper.includes('$env:LINKBOTS_UNINST_APPDATA'), 'helper reads the appdata dir from the environment');
// Process killing must match the process's own executable path, never the command line (which
// would kill the uninstaller's caller when it mentions the install path in an argument).
check(helper.includes('Stop-InstallProcesses'), 'helper stops processes holding the install tree');
check(helper.includes("$prefix = $dir.TrimEnd('\\') + '\\'"), 'helper matches on a path prefix with a trailing separator');
check(helper.includes('$exe.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)'),
  'helper matches processes by executable path only');
check(!helper.includes('$_.CommandLine.IndexOf'), 'helper never matches processes by command line');
// The helper must not kill itself: it may run from the tree it deletes (review finding, blocking).
check(helper.includes('if ($_.ProcessId -eq $PID) { return $false }'), 'helper excludes its own process from the kill list');
// ...and it must not be launched from the bundled pwsh inside the tree (its DLLs would stay locked).
check(nsi.includes('StrCpy $8 "$SYSDIR\\WindowsPowerShell\\v1.0\\powershell.exe"'),
  'NSIS runs the helper on the system PowerShell');
check(!nsi.includes('StrCpy $8 "$INSTDIR\\app\\runtime\\pwsh\\pwsh.exe"'),
  'NSIS no longer runs the helper from the bundled pwsh');
// The old inline NSIS kill (which matched by command line) must be gone: it ran before the helper
// and could stop unrelated processes (review finding on PR #5).
check(!nsi.includes('CommandLine.IndexOf'), 'NSIS no longer carries the command-line process kill');
check(nsi.includes('$R0'), 'NSIS resolves the install dir from the uninstaller folder, not $EXEDIR');
check(!nsi.includes('StrCpy $INSTDIR "$EXEDIR\\.."'), 'NSIS never falls back to the temp $EXEDIR folder');
// Both trees are attempted even when one of them cannot be fully removed.
check(helper.includes("$ok = Remove-Tree $dir"), 'helper always attempts the install tree');
check(helper.includes("$ok = (Remove-Tree (Join-Path $appData 'LinkBots-win7')) -and $ok"),
  'helper always attempts the per-user state even after a failed tree');

console.log(passed + ' passed, ' + failures.length + ' failed');
process.exit(failures.length === 0 ? 0 : 1);
