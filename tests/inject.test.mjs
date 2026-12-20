// Node checks for the scripts the shell injects into WebView2 (src\LinkBots-win7\inject\*.js).
// The polyfill is executed in a fresh VM realm with the Chromium-109 gaps forced back in, so the
// test proves the same script that runs in WebView2 109 repairs the DSH 0.3.0 frontend APIs.
import { readFileSync, readdirSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { dirname, join } from 'node:path'
import vm from 'node:vm'
import assert from 'node:assert/strict'

const here = dirname(fileURLToPath(import.meta.url))
const injectDir = join(here, '..', 'src', 'LinkBots-win7', 'inject')
let passed = 0
const check = (cond, name) => { assert.ok(cond, name); passed++ }

// Every script must parse as JavaScript.
for (const file of readdirSync(injectDir).filter(f => f.endsWith('.js'))) {
  const source = readFileSync(join(injectDir, file), 'utf8')
  check(source.length > 0, `${file} is not empty`)
  new Function(source) // throws SyntaxError on bad JS
  passed++
}

const polyfill = readFileSync(join(injectDir, 'polyfill.js'), 'utf8')
const context = vm.createContext({ console, setTimeout, clearTimeout, DOMException, AbortController, AbortSignal, URL })
// Remove the post-109 APIs in this realm, exactly what Chromium 109 lacks.
vm.runInContext(`
  delete Promise.withResolvers;
  delete Promise.try;
  delete AbortSignal.any;
  delete AbortSignal.timeout;
  delete Array.prototype.toReversed;
  delete Array.prototype.toSorted;
  delete Array.prototype.toSpliced;
  delete Array.prototype.with;
  delete Object.groupBy;
  delete Map.groupBy;
  delete Array.fromAsync;
  delete URL.canParse;
  delete String.prototype.isWellFormed;
  delete String.prototype.toWellFormed;
  delete ArrayBuffer.prototype.transfer;
  delete ArrayBuffer.prototype.transferToFixedLength;
`, context)
vm.runInContext(polyfill, context)

const result = await vm.runInContext(`(async () => {
  const out = {};
  out.withResolvers = await new Promise((resolve) => {
    const { promise, resolve: res } = Promise.withResolvers();
    res('ok');
    promise.then(resolve);
  });
  out.promiseTry = await Promise.try(() => 7);
  // AbortSignal.any: already-aborted signal wins, later abort propagates with its reason.
  const a = new AbortController();
  const b = new AbortController();
  const any = AbortSignal.any([a.signal, b.signal]);
  out.anyInitiallyAborted = any.aborted;
  const reason = new Error('stop');
  a.abort(reason);
  out.anyAborted = any.aborted;
  out.anyReason = any.reason === reason;
  const c = new AbortController(); c.abort('early');
  out.anyAlready = AbortSignal.any([c.signal]).aborted;
  const timeoutSignal = AbortSignal.timeout(20);
  out.timeoutAborted = await new Promise((resolve) => timeoutSignal.addEventListener('abort', () => resolve(timeoutSignal.aborted), { once: true }));
  out.toSorted = [3, 1, 2].toSorted().join(',');
  out.toReversed = [1, 2, 3].toReversed().join(',');
  out.toSpliced = [1, 2, 3].toSpliced(1, 1, 9).join(',');
  out.with = [1, 2, 3].with(-1, 9).join(',');
  out.objectGroupBy = Object.keys(Object.groupBy([1, 2, 3, 4], n => n % 2 === 0 ? 'even' : 'odd')).sort().join(',');
  out.mapGroupBy = Map.groupBy([1, 2, 3], n => n % 2).get(1).join(',');
  out.fromAsync = (await Array.fromAsync([1, 2, 3])).join(',');
  out.canParse = URL.canParse('http://127.0.0.1:3600/') && !URL.canParse('not a url');
  out.wellFormed = 'ok'.isWellFormed() && 'ok'.toWellFormed() === 'ok';
  out.loneSurrogate = !'\\uD800'.isWellFormed() && '\\uD800'.toWellFormed() === '\\uFFFD';
  out.pairWellFormed = '\\uD83D\\uDE00'.isWellFormed() && '\\uD83D\\uDE00'.toWellFormed() === '\\uD83D\\uDE00';
  const buf = new ArrayBuffer(4);
  out.transfer = buf.transfer().byteLength === 4 && buf.transferToFixedLength().byteLength === 4;
  return JSON.stringify(out);
})()`, context)
const o = JSON.parse(result)
check(o.withResolvers === 'ok', 'Promise.withResolvers resolves')
check(o.promiseTry === 7, 'Promise.try resolves')
check(o.anyInitiallyAborted === false && o.anyAborted === true && o.anyReason === true, 'AbortSignal.any follows the sources')
check(o.anyAlready === true, 'AbortSignal.any of an aborted signal is aborted')
check(o.timeoutAborted === true, 'AbortSignal.timeout aborts')
check(o.toSorted === '1,2,3' && o.toReversed === '3,2,1' && o.toSpliced === '1,9,3' && o.with === '1,2,9', 'array change-by-copy helpers')
check(o.objectGroupBy === 'even,odd' && o.mapGroupBy === '1,3', 'groupBy helpers')
check(o.fromAsync === '1,2,3', 'Array.fromAsync')
check(o.canParse === true, 'URL.canParse')
check(o.wellFormed === true && o.loneSurrogate === true && o.pairWellFormed === true, 'string well-formed helpers')
check(o.transfer === true, 'ArrayBuffer transfer helpers')

// The desktop marker adds the empty dshDesktop object only when absent.
const marker = readFileSync(join(injectDir, 'desktop-marker.js'), 'utf8')
const win = {}
vm.runInNewContext(marker, { window: win })
check(win.dshDesktop && typeof win.dshDesktop === 'object', 'desktop-marker sets window.dshDesktop')
const win2 = { dshDesktop: { protocolVersion: 1 } }
vm.runInNewContext(marker, { window: win2 })
check(win2.dshDesktop.protocolVersion === 1, 'desktop-marker leaves an existing dshDesktop alone')

console.log(`${passed} passed, 0 failed`)
