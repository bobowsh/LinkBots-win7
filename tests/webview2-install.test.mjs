// Regression guard for the installer's WebView2 detection (DW-5 / issue #3).
// NSIS itself cannot be unit tested offline here: this file keeps a reference implementation of
// the decision next to static assertions on installer\LinkBots-win7.nsi, so a change to the NSIS
// logic that drops a guard fails the suite.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const nsi = readFileSync(path.join(root, 'installer', 'LinkBots-win7.nsi'), 'utf8');
const bundled = '109.0.1518.78';

let passed = 0;
const failures = [];
function check(condition, name) {
  if (condition) passed++;
  else { failures.push(name); console.log('FAIL: ' + name); }
}

// ---- the NSIS source must still carry every guard ----
check(nsi.includes('!include "WordFunc.nsh"'), 'NSIS includes WordFunc for ${VersionCompare}');
check(nsi.includes('SOFTWARE\\Microsoft\\EdgeUpdate\\Clients\\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}'),
  'NSIS reads the EdgeUpdate WebView2 client key');
check(nsi.includes('ReadRegStr $7 HKLM') && nsi.includes('ReadRegStr $7 HKCU'),
  'NSIS reads pv from HKLM and HKCU');
check(nsi.includes('SetRegView 32'), 'NSIS checks the 32-bit registry view as well');
check(nsi.includes('LINKBOTS_WIN7_INSTALL_FORCE_FIXED'),
  'NSIS keeps the force-fixed override for the Win7 fallback path');
check(nsi.includes('${VersionCompare} "$7" "${WEBVIEW2_VERSION}" $6'),
  'NSIS compares the system pv with the bundled version');
check(nsi.includes('${ElseIf} $6 == 1'), 'NSIS uses WordFunc convention (1 = first newer)');
check(nsi.includes('Call IsDottedVersion'), 'NSIS rejects a malformed pv instead of skipping the bundle');
check(nsi.includes('${WEBVIEW2_PACKAGE}'), 'the bundled installer is still shipped for fallback');

// ---- reference implementation of the NSIS decision ----
function isDottedVersion(value) {
  if (typeof value !== 'string' || value.length === 0) return false;
  let digits = 0;
  for (const ch of value) {
    if (ch >= '0' && ch <= '9') { digits++; continue; }
    if (ch === '.') continue;
    return false;
  }
  return digits > 0;
}

function compareVersions(left, right) {
  const a = left.split('.').map(Number);
  const b = right.split('.').map(Number);
  for (let i = 0; i < Math.max(a.length, b.length); i++) {
    const x = a[i] || 0;
    const y = b[i] || 0;
    if (x > y) return 1;
    if (x < y) return -1;
  }
  return 0;
}

function decide({ pv, forceFixed, sharedComplete }) {
  if (forceFixed === '1') pv = null; // NSIS does not read the registry in that case
  if (pv && isDottedVersion(pv) && compareVersions(pv, bundled) >= 0) return 'skip';
  if (sharedComplete) return 'skip';
  return 'install';
}

const cases = [
  [{ pv: null, forceFixed: null, sharedComplete: false }, 'install', 'Win7: no pv, no shared runtime -> install bundled Fixed 109'],
  [{ pv: null, forceFixed: null, sharedComplete: true }, 'skip', 'shared Fixed 109 from an earlier install -> skip'],
  [{ pv: '158.0.4370.61', forceFixed: null, sharedComplete: false }, 'skip', 'newer Evergreen 158 -> skip the 444 MB install'],
  [{ pv: '109.0.1518.78', forceFixed: null, sharedComplete: false }, 'skip', 'pv equal to the bundled version -> skip'],
  [{ pv: '109.0.1518.79', forceFixed: null, sharedComplete: false }, 'skip', 'higher patch of the bundled version -> skip'],
  [{ pv: '108.0.1000.0', forceFixed: null, sharedComplete: false }, 'install', 'older system version -> install bundled runtime'],
  [{ pv: 'junk', forceFixed: null, sharedComplete: false }, 'install', 'malformed pv -> never skip the fallback'],
  [{ pv: '158.0.4370.61', forceFixed: '1', sharedComplete: false }, 'install', 'force-fixed -> install bundled runtime even with newer pv'],
  [{ pv: '158.0.4370.61', forceFixed: '1', sharedComplete: true }, 'skip', 'force-fixed with shared runtime already there -> skip'],
];
for (const [input, expected, name] of cases) {
  check(decide(input) === expected, name);
}

console.log(passed + ' passed, ' + failures.length + ' failed');
process.exit(failures.length === 0 ? 0 : 1);
