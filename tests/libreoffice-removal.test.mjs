// Regression guard for DW-6 / issue #4: the LibreOffice engine must be absent from the shipped
// tree, while dsh-office-kit stays mounted so Office tools fail with a clear "unavailable" message.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const build = readFileSync(path.join(root, 'scripts', 'build-runtime.ps1'), 'utf8');
const verify = readFileSync(path.join(root, 'scripts', 'verify-runtime.ps1'), 'utf8');
const readme = readFileSync(path.join(root, 'README.md'), 'utf8');
const nsi = readFileSync(path.join(root, 'installer', 'LinkBots-win7.nsi'), 'utf8');
const buildInstaller = readFileSync(path.join(root, 'scripts', 'build-installer.ps1'), 'utf8');

let passed = 0;
const failures = [];
function check(condition, name) {
  if (condition) passed++;
  else { failures.push(name); console.log('FAIL: ' + name); }
}

// The three engine packages are the whole removal scope; WASM must not be kept as a fallback.
const packages = [
  'libreoffice-kit-win32-x64',
  'libreoffice-kit-wasm',
  'libreoffice-kit',
];
for (const pkg of packages) {
  check(build.includes(pkg), `build-runtime.ps1 removes ${pkg}`);
  check(verify.includes(pkg), `verify-runtime.ps1 asserts ${pkg} absent`);
}
check(verify.includes("if ($rel -like '*libreoffice-kit*') { continue }") ||
      verify.includes("if ($rel -like '*libreoffice-kit*') { continue }  # DW-6: intentionally removed"),
  'verify-runtime.ps1 skips LibreOffice overlay entries');
check(verify.includes('dsh-office-kit') && verify.includes('unavailable'),
  'verify-runtime.ps1 keeps the dsh-office-kit provider for a clean unavailable result');
check(readme.includes('DW-6') && readme.includes('unavailable'),
  'README documents the LibreOffice removal and its limitation');
check(!build.includes('fallback to WASM') || build.includes('no WASM engine is left'),
  'build script makes the WASM non-fallback explicit');

// The installer rename to the versioned name (DW-6 ships together with it).
const setupName = 'LinkBots-0.3.0-rc.3-Setup.exe';
check(nsi.includes(setupName), `NSI outputs ${setupName}`);
check(buildInstaller.includes(setupName), `build-installer.ps1 outputs ${setupName}`);
check(readme.includes(setupName), `README uses ${setupName}`);

// DW-6: officecli (tool + skill) is removed too.
const mainForm = readFileSync(path.join(root, 'src', 'LinkBots-win7', 'MainForm.cs'), 'utf8');
const dshHost = readFileSync(path.join(root, 'src', 'LinkBots-win7', 'DshHost.cs'), 'utf8');
check(!mainForm.includes('officecli'), 'MainForm.cs no longer points at officecli');
check(!dshHost.includes('OfficeCli'), 'DshHost.cs no longer carries the officecli options');
check(!dshHost.includes('OFFICECLI_BIN'), 'DshHost.cs no longer sets OFFICECLI_BIN');
check(!build.includes("Copy-Tree (Join-Path $FactorySourceDir 'officecli')"), 'build-runtime.ps1 no longer copies officecli');
check(build.includes('officecli'), 'build-runtime.ps1 removes officecli explicitly');
check(verify.includes('DW-6: officecli tool removed'), 'verify-runtime.ps1 asserts officecli tool absent');
check(verify.includes('DW-6: officecli skill removed'), 'verify-runtime.ps1 asserts officecli skill absent');
check(verify.includes('officecli') && readme.includes('不再随包分发 officecli'), 'README documents the officecli removal');

// Review finding on PR #6: with the bundled Fixed runtime skipped there is nothing to fall back
// to, so the shell must name the fix instead of leaving a dead window.
check(mainForm.includes('WebView2-Fixed-'), 'MainForm names the Fixed installer in the Evergreen-failure message');
check(mainForm.includes('已跳过随包安装'), 'MainForm explains why no Fixed runtime is available');
check(!readme.includes('Evergreen 初始化失败会自动回退 Fixed 109'), 'README no longer over-claims the fallback');

// NSIS reads the script as UTF-8 only when it starts with a BOM; an editor that drops the BOM
// makes makensis fail with "Bad text encoding" (happened twice during this work).
const nsiBytes = readFileSync(path.join(root, 'installer', 'LinkBots-win7.nsi'));
check(nsiBytes.length > 3 && nsiBytes[0] === 0xef && nsiBytes[1] === 0xbb && nsiBytes[2] === 0xbf,
  'installer NSI keeps its UTF-8 BOM (makensis needs it)');

console.log(passed + ' passed, ' + failures.length + ' failed');
process.exit(failures.length === 0 ? 0 : 1);
