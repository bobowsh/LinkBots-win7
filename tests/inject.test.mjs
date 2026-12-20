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
  const special = Object.groupBy([1, 2], n => n === 1 ? '__proto__' : 'toString');
  out.groupBySpecial = Object.getPrototypeOf(special) === null && Object.prototype.hasOwnProperty.call(special, '__proto__')
    && Array.isArray(special['__proto__']) && special['__proto__'][0] === 1 && special.toString[0] === 2;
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
check(o.groupBySpecial === true, 'Object.groupBy keeps "__proto__" and "toString" as own keys')
check(o.fromAsync === '1,2,3', 'Array.fromAsync')
check(o.canParse === true, 'URL.canParse')
check(o.wellFormed === true && o.loneSurrogate === true && o.pairWellFormed === true, 'string well-formed helpers')
check(o.transfer === true, 'ArrayBuffer transfer helpers')

// ---- Chromium 109 CSS fallback (color-mix() / light-dark()) -----------------------------------
// Run the script in a VM with a tiny fake DOM: the probe element parses only the colours Chromium
// 109 knows (hex/rgb()/transparent), and the body carries DSH-style color-mix custom properties.
const cssFallback = readFileSync(join(injectDir, 'css-fallback.js'), 'utf8')
const cssVars = {
  '--sel': 'color-mix(in srgb, #3b82f6 40%, transparent)',
  '--tint': 'color-mix(in srgb, #00ff00 50%, transparent)',
  '--base': '#00ff00',
}
function parse109(value) {
  const v = String(value).trim()
  if (v === 'transparent') return 'rgba(0, 0, 0, 0)'
  let m = /^#([0-9a-f]{6})$/i.exec(v)
  if (m) return `rgb(${parseInt(m[1].slice(0, 2), 16)}, ${parseInt(m[1].slice(2, 4), 16)}, ${parseInt(m[1].slice(4, 6), 16)})`
  m = /^#([0-9a-f]{3})$/i.exec(v)
  if (m) return `rgb(${parseInt(m[1][0] + m[1][0], 16)}, ${parseInt(m[1][1] + m[1][1], 16)}, ${parseInt(m[1][2] + m[1][2], 16)})`
  m = /^rgba?\(\s*([0-9.]+)\s*,\s*([0-9.]+)\s*,\s*([0-9.]+)(?:\s*,\s*([0-9.]+))?\s*\)$/i.exec(v)
  if (m) return m[4] === undefined ? `rgb(${m[1]}, ${m[2]}, ${m[3]})` : `rgba(${m[1]}, ${m[2]}, ${m[3]}, ${m[4]})`
  return ''
}
function fakeStyle() {
  let color = ''
  const style = { cssText: '' }
  Object.defineProperty(style, 'color', {
    get() { return color },
    set(v) { color = parse109(v) },
  })
  return style
}
function fakeEl(tag) {
  return { tagName: tag, style: fakeStyle(), isConnected: true, setAttribute() {}, hasAttribute() { return false }, appendChild() {}, querySelectorAll() { return [] } }
}
const cssDoc = {
  body: fakeEl('BODY'),
  documentElement: fakeEl('HTML'),
  createElement: (tag) => fakeEl(tag.toUpperCase()),
  addEventListener() {},
  querySelectorAll() { return [] },
}
const cssWindow = {}
const cssContext = vm.createContext({
  window: cssWindow,
  location: { hostname: '127.0.0.1', href: 'http://127.0.0.1:61204/' },
  CSS: { supports: () => false },
  document: cssDoc,
  URL,
  Map, Set,
  MutationObserver: class { observe() {} disconnect() {} },
  getComputedStyle: (el) => ({
    color: (el && el.style && el.style.color) || 'rgb(0, 0, 0)',
    colorScheme: 'light',
    getPropertyValue: (name) => cssVars[name] || '',
  }),
  fetch: () => Promise.reject(new Error('no fetch in test')),
  setTimeout: () => 1,
  clearTimeout() {},
  setInterval: () => 1,
  clearInterval() {},
})
vm.runInContext(cssFallback, cssContext)
const transform = cssWindow.__linkbotCss109 && cssWindow.__linkbotCss109.transformCss
check(typeof transform === 'function', 'css-fallback exposes transformCss for Chromium 109')
const cssChecks = {
  halfWithTransparent: transform('background: color-mix(in srgb, #ff0000 50%, transparent);'),
  halfWithWhite: transform('background: color-mix(in srgb, var(--base) 50%, #fff);'),
  lightDark: transform('color: light-dark(#111111, #eeeeee);'),
  token: transform('.x { --c: color-mix(in srgb, #3b82f6 40%, transparent); background: var(--c); }'),
  nested: transform('border-color: color-mix(in srgb, color-mix(in srgb, #000000 50%, #ffffff) 50%, #000000);'),
  noPct: transform('outline-color: color-mix(in srgb, #000000, #ffffff);'),
  unknownTint: transform('box-shadow: 0 0 0 3px color-mix(in srgb, var(--nope) 10%, transparent);'),
  untouched: transform('body { color: var(--dsw-alias-label-primary); }'),
}
check(cssChecks.halfWithTransparent.includes('rgba(255, 0, 0, 0.5)'), 'css fallback: color-mix with transparent keeps hue and alpha')
check(cssChecks.halfWithWhite.includes('rgba(128, 255, 128, 1)'), 'css fallback: color-mix resolves var() and mixes sRGB')
check(cssChecks.lightDark.includes('rgba(17, 17, 17, 1)') && !cssChecks.lightDark.includes('light-dark'), 'css fallback: light-dark picks the light colour')
check(cssChecks.token.includes('--c: rgba(59, 130, 246, 0.4)') && cssChecks.token.includes('background: var(--c)'), 'css fallback: color-mix inside a custom property is baked')
check(cssChecks.nested.includes('rgba(64, 64, 64, 1)') && !cssChecks.nested.includes('color-mix'), 'css fallback: nested color-mix resolves')
check(cssChecks.noPct.includes('rgba(128, 128, 128, 1)'), 'css fallback: missing percentages default to 50/50')
check(cssChecks.unknownTint.includes('rgba(127, 127, 127, 0.1)'), 'css fallback: unknown var mixed with transparent gets a neutral tint')
check(cssChecks.untouched === 'body { color: var(--dsw-alias-label-primary); }', 'css fallback: leaves CSS without color functions untouched')

// ---- Bots startup view: open Bots and fold the left sidebar (Chromium 109 / dsh-bots #104) ------
const botsStartup = readFileSync(join(injectDir, 'bots-startup.js'), 'utf8')
function runBotsStartup(scenario) {
  let now = 0
  const timers = []
  const clicks = { bots: 0, toggle: 0 }
  const listeners = {}
  const mk = (name, opts = {}) => ({
    attrs: opts.attrs || {}, clicked: 0, className: opts.className || '',
    getAttribute(n) { return this.attrs[n] === undefined ? null : this.attrs[n] },
    click() { this.clicked++; if (opts.onClick) opts.onClick() },
  })
  const state = { panel: scenario.panel, botsPanel: scenario.botsPanel, collapsed: scenario.collapsed }
  const botsBtn = mk('bots', { attrs: { 'aria-label': 'Bots' }, onClick: () => { clicks.bots++; if (scenario.onBotsClick) scenario.onBotsClick(state) } })
  const toggle = mk('toggle', { attrs: { 'aria-label': '收起侧边栏' }, onClick: () => { clicks.toggle++; state.collapsed = true } })
  const doc = {
    addEventListener(type, fn) { (listeners[type] = listeners[type] || []).push(fn) },
    querySelector(sel) {
      if (sel === 'button[aria-label="Bots"]') return botsBtn
      if (sel === '[data-global-panel]') return state.panel ? {} : null
      if (sel === '[data-sidebar-collapsed]') return state.collapsed ? {} : null
      if (sel === '[data-dsh-bots-panel], .dshb') return state.botsPanel ? {} : null
      return null
    },
    querySelectorAll(sel) { return sel === 'button' ? [toggle, botsBtn] : [] },
  }
  const ctx = {
    location: { hostname: '127.0.0.1' },
    document: doc,
    Date: { now: () => now },
    setTimeout(fn, ms) { timers.push({ at: now + (ms || 0), fn }) },
  }
  vm.runInNewContext(botsStartup, ctx)
  if (scenario.userTouches) for (const fn of (listeners.pointerdown || [])) fn()
  for (let guard = 0; guard < 200 && timers.length; guard++) {
    timers.sort((a, b) => a.at - b.at)
    const t = timers.shift()
    now = Math.max(now, t.at)
    t.fn()
  }
  return { state, clicks, toggleClicks: toggle.clicked, botsClicks: botsBtn.clicked }
}
// (a) Bots view already showing at startup, sidebar expanded -> click the collapse toggle once.
const a = runBotsStartup({ panel: true, botsPanel: true, collapsed: false })
check(a.toggleClicks === 1 && a.botsClicks === 0, 'bots-startup folds the sidebar when the Bots view is already showing')
// (b) default home at startup -> click the Bots entry; the plugin folds the sidebar on the transition.
const b = runBotsStartup({ panel: false, botsPanel: false, collapsed: false, onBotsClick: (s) => { s.panel = true; s.botsPanel = true; s.collapsed = true } })
check(b.botsClicks === 1 && b.toggleClicks === 0, 'bots-startup clicks the Bots entry when no panel is shown')
// (c) a person already using the page -> leave everything alone.
const c = runBotsStartup({ panel: true, botsPanel: true, collapsed: false, userTouches: true })
check(c.toggleClicks === 0 && c.botsClicks === 0, 'bots-startup stops when the person already touched the page')
// (d) another panel is showing -> leave the sidebar alone.
const d = runBotsStartup({ panel: true, botsPanel: false, collapsed: false })
check(d.toggleClicks === 0 && d.botsClicks === 0, 'bots-startup leaves a non-Bots panel and its sidebar alone')

// ---- Desktop folder-picker bridge (dsh-bots #141 / DSH native directory picker) -----------------
const directoryPicker = readFileSync(join(injectDir, 'directory-picker.js'), 'utf8')
const pickMsgs = []
const pickListeners = []
const pickWindow = {
  chrome: {
    webview: {
      postMessage(s) { pickMsgs.push(JSON.parse(s)) },
      addEventListener(type, fn) { if (type === 'message') pickListeners.push(fn) },
    },
  },
}
vm.runInNewContext(directoryPicker, { window: pickWindow, location: { hostname: '127.0.0.1' }, Map, Promise })
check(typeof (pickWindow.__DSH_DIRECTORY_PICKER__ && pickWindow.__DSH_DIRECTORY_PICKER__.pick) === 'function',
  'directory-picker installs window.__DSH_DIRECTORY_PICKER__.pick')
const pick1 = pickWindow.__DSH_DIRECTORY_PICKER__.pick()
check(pickMsgs.length === 1 && pickMsgs[0].source === 'linkbot-directory-picker' && typeof pickMsgs[0].id === 'number',
  'directory-picker posts a pick request to the shell')
for (const fn of pickListeners) fn({ data: { source: 'linkbot-directory-picker', id: pickMsgs[0].id, path: 'D:\\LinkBots\\data' } })
check((await pick1) === 'D:\\LinkBots\\data', 'directory-picker resolves the chosen folder')
const pick2 = pickWindow.__DSH_DIRECTORY_PICKER__.pick()
for (const fn of pickListeners) fn({ data: { source: 'linkbot-directory-picker', id: pickMsgs[1].id, path: null } })
check((await pick2) === null, 'directory-picker resolves null when the dialog is cancelled')
const pick3 = pickWindow.__DSH_DIRECTORY_PICKER__.pick()
for (const fn of pickListeners) fn({ data: { source: 'linkbot-directory-picker', id: pickMsgs[2].id, error: 'boom' } })
let pick3Error = ''
try { await pick3 } catch (e) { pick3Error = e.message }
check(pick3Error === 'boom', 'directory-picker rejects when the shell reports an error')
const preExisting = { pick() { return Promise.resolve('x') } }
const pickWindow2 = { __DSH_DIRECTORY_PICKER__: preExisting }
vm.runInNewContext(directoryPicker, { window: pickWindow2, location: { hostname: '127.0.0.1' }, Map, Promise })
check(pickWindow2.__DSH_DIRECTORY_PICKER__ === preExisting, 'directory-picker leaves an existing bridge alone')

// The desktop marker adds the empty dshDesktop object only when absent.
const marker = readFileSync(join(injectDir, 'desktop-marker.js'), 'utf8')
const win = {}
vm.runInNewContext(marker, { window: win })
check(win.dshDesktop && typeof win.dshDesktop === 'object', 'desktop-marker sets window.dshDesktop')
const win2 = { dshDesktop: { protocolVersion: 1 } }
vm.runInNewContext(marker, { window: win2 })
check(win2.dshDesktop.protocolVersion === 1, 'desktop-marker leaves an existing dshDesktop alone')

console.log(`${passed} passed, 0 failed`)
