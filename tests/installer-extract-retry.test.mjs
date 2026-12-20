// The installer must retry the payload extraction: on a few runs 7za exited 2 and extracted only
// part of the tree (transient lock / antivirus scan), even though the embedded archive was intact
// (verified byte-identical). A single-shot extraction then failed the whole install.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const nsi = readFileSync(path.join(root, 'installer', 'LinkBots-win7.nsi'), 'utf8');

let passed = 0;
const failures = [];
function check(condition, name) {
  if (condition) passed++;
  else { failures.push(name); console.log('FAIL: ' + name); }
}

check(nsi.includes('payload_retry:'), 'payload extraction has a retry label');
check(nsi.includes('Goto payload_retry'), 'payload extraction loops back on failure');
check(nsi.includes('factory_fresh_retry:') && nsi.includes('Goto factory_fresh_retry'),
  'factory fresh extraction retries');
check(nsi.includes('factory_merge_retry:') && nsi.includes('Goto factory_merge_retry'),
  'factory merge extraction retries');
check(nsi.includes('$R1 < 3') && nsi.includes('$R2 < 3'), 'retries are bounded (3 attempts)');
check(nsi.includes('Sleep 1500'), 'retries wait before trying again');
check(nsi.includes('SetErrorLevel 1') && nsi.includes('SetErrorLevel 5'), 'failure exit codes survive the retry logic');

console.log(passed + ' passed, ' + failures.length + ' failed');
process.exit(failures.length === 0 ? 0 : 1);
