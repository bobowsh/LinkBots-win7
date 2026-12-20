// Inventory of Chromium-109-incompatible CSS/JS features in the shipped client bundles.
//
// WebView2 Fixed Version 109 is Chromium 109 (DSH 0.3.0-rc.3 targets newer browsers). This script is
// the "盘代码" pass that runs during verify-runtime: it scans the browser-side bundles of the DSH
// runtime and the factory plugins, classifies every post-109 feature and checks the shell's two
// remedies are in place:
//   1. inject/polyfill.js covers the post-109 JS APIs the client bundles use (withResolvers, any, ...);
//   2. inject/css-fallback.js rewrites CSS color-mix()/light-dark() at runtime, and dsh-bots 0.27.3
//      has its own patch (scripts/patch-dsh-bots-client.mjs) for the inline avatar/tint colours.
//
// Usage: node check-chromium109.mjs <appDir>        (appDir = installed app\ or dist\stage\app)
// Exit code 0 when everything that can break rendering/behaviour is covered, 1 otherwise.
import { readdirSync, readFileSync, statSync, existsSync } from 'node:fs'
import { join } from 'node:path'

const appDir = process.argv[2]
if (!appDir) { console.error('usage: check-chromium109.mjs <appDir>'); process.exit(2) }
const root = join(appDir, 'runtime', 'dsh-runtime', 'node_modules', '@deepseek-ai')
const factory = join(appDir, 'factory', 'plugins')

const files = []
function walk(dir, filter) {
  if (!existsSync(dir)) return
  for (const name of readdirSync(dir)) {
    const p = join(dir, name)
    let st
    try { st = statSync(p) } catch { continue }
    if (st.isDirectory()) walk(p, filter)
    else if (filter(p, name, st)) files.push(p)
  }
}
// Browser-side bundles only: DSH client packages' lib/client*.js and factory plugin client bundles.
// Shiki syntax grammars (client.graphql.js / client.javascript.js / client.less.js / client.css.js /
// client.latex.js ...) are data, not page CSS, so only lib/client.js is scanned there.
const isDshClient = (p, name) => /[\\/]dsh-(client-|experimental-client-)[^\\/]+[\\/]lib[\\/]client\.js$/.test(p)
    && !/typert\./.test(name)
walk(root, isDshClient)
walk(factory, (p, name) => /[\\/](client|dist|lib)[\\/].*\.js$/.test(p) && !/node_modules/.test(p) && /(client\.js|client\/client\.js|dist\/client\.js|lib\/client\.js|lib\/index\.js)$/.test(p.replace(/\\/g, '/')))

// token -> classification: 'css-runtime' (fixed by inject/css-fallback.js), 'js-polyfill' (fixed by
// inject/polyfill.js or guarded), 'patched' (fixed in dsh-bots), 'safe' (no effect / cosmetic / fallback).
const TOKENS = {
  'color-mix(': 'css-runtime',
  'light-dark(': 'css-runtime',
  'scrollbar-width': 'safe',
  'scrollbar-color': 'safe',
  'subgrid': 'safe',
  '@starting-style': 'safe',
  'animation-timeline': 'safe',
  'anchor-name': 'safe',
  'position-anchor': 'safe',
  'popover': 'safe',
  '@container': 'safe',
  ':has(': 'safe',
  'Promise.withResolvers': 'js-polyfill',
  'AbortSignal.any': 'js-polyfill',
  'AbortSignal.timeout': 'js-polyfill',
  '.toSorted(': 'js-polyfill',
  '.toReversed(': 'js-polyfill',
  '.toSpliced(': 'js-polyfill',
  'Object.groupBy': 'js-polyfill',
  'Map.groupBy': 'js-polyfill',
  'Array.fromAsync': 'js-polyfill',
  'URL.canParse': 'js-polyfill',
  '.isWellFormed(': 'js-polyfill',
  '.toWellFormed(': 'js-polyfill',
  'ArrayBuffer.prototype.transfer': 'js-polyfill',
}
// Substring the polyfill source must contain for each JS API (the script defines them via def(...)).
const POLYFILL_CHECK = {
  'Promise.withResolvers': 'withResolvers',
  'AbortSignal.any': "'any'",
  'AbortSignal.timeout': "'timeout'",
  '.toSorted(': 'toSorted',
  '.toReversed(': 'toReversed',
  '.toSpliced(': 'toSpliced',
  'Object.groupBy': 'groupBy',
  'Map.groupBy': 'groupBy',
  'Array.fromAsync': 'fromAsync',
  'URL.canParse': 'canParse',
  '.isWellFormed(': 'isWellFormed',
  '.toWellFormed(': 'toWellFormed',
  'ArrayBuffer.prototype.transfer': 'transfer',
}

const polyfillSource = existsSync(join(appDir, '..', '..', 'src', 'LinkBots-win7', 'inject', 'polyfill.js'))
  ? readFileSync(join(appDir, '..', '..', 'src', 'LinkBots-win7', 'inject', 'polyfill.js'), 'utf8')
  : readFileSync(new URL('../src/LinkBots-win7/inject/polyfill.js', import.meta.url), 'utf8')
const cssFallbackSource = readFileSync(new URL('../src/LinkBots-win7/inject/css-fallback.js', import.meta.url), 'utf8')
const exePath = join(appDir, 'LinkBots-win7.exe')
const exeHasCssFallback = existsSync(exePath) && readFileSync(exePath).includes(Buffer.from('__linkbotCss109', 'ascii'))
const exeHasPolyfill = existsSync(exePath) && readFileSync(exePath).includes(Buffer.from('withResolvers', 'ascii'))

const problems = []
if (!exeHasCssFallback) problems.push('LinkBots-win7.exe does not embed inject/css-fallback.js (__linkbotCss109 missing)')
if (!exeHasPolyfill) problems.push('LinkBots-win7.exe does not embed inject/polyfill.js')
if (!cssFallbackSource.includes('function evalColorMix')) problems.push('inject/css-fallback.js has no color-mix implementation')

// JS APIs the polyfill promises to repair: every 'js-polyfill' token found in the bundles must appear
// in polyfill.js (or be guarded in the bundle itself, e.g. URL.canParse typeof checks — reported too).
const perToken = new Map()
const perFile = new Map()
for (const f of files) {
  let text
  try { text = readFileSync(f, 'utf8') } catch { continue }
  for (const [tok, kind] of Object.entries(TOKENS)) {
    const count = text.split(tok).length - 1
    if (!count) continue
    perToken.set(tok, (perToken.get(tok) || 0) + count)
    if (!perFile.has(f)) perFile.set(f, [])
    perFile.get(f).push(tok + ' x' + count)
    if (kind === 'js-polyfill') {
      const probe = POLYFILL_CHECK[tok] || tok.replace(/[.()]/g, '')
      if (!polyfillSource.includes(probe)) problems.push(`${f}: uses ${tok} but polyfill.js does not mention ${probe}`)
    }
  }
}
// dsh-bots 0.27.3 must carry the Chromium 109 patch: no color-mix() expressions in its client bundle.
const botsClient = join(factory, '@kadaliao', 'dsh-bots', 'client.js')
if (existsSync(botsClient)) {
  const t = readFileSync(botsClient, 'utf8')
  if (!t.includes('const mixColor =')) problems.push('dsh-bots client.js is missing the Chromium 109 colour patch')
  if (t.includes('color-mix(in srgb, ${') || t.includes('color-mix(in srgb, var('))
    problems.push('dsh-bots client.js still has CSS color-mix() expressions')
} else {
  problems.push('dsh-bots client.js not found in factory payload')
}

console.log(`chromium109: scanned ${files.length} browser bundles`)
for (const [tok, count] of [...perToken.entries()].sort((a, b) => b[1] - a[1])) {
  console.log(`  ${String(count).padStart(4)}  ${tok}  [${TOKENS[tok]}]`)
}
const cssFiles = [...perFile.entries()].filter(([, toks]) => toks.some(t => t.startsWith('color-mix') || t.startsWith('light-dark')))
if (cssFiles.length) {
  console.log(`  color-mix()/light-dark() CSS is rewritten at runtime by inject/css-fallback.js (${cssFiles.length} bundles, exe embeds it: ${exeHasCssFallback})`)
}
const safeHits = [...perToken.entries()].filter(([t]) => TOKENS[t] === 'safe')
if (safeHits.length) {
  console.log('  fallback-safe on Chromium 109 (ignored declarations or guarded): ' + safeHits.map(([t]) => t).join(', '))
}
if (problems.length) {
  console.error('chromium109: FAIL')
  for (const p of problems) console.error('  - ' + p)
  process.exit(1)
}
console.log('chromium109: OK (color-mix/light-dark covered by css-fallback.js; JS APIs covered by polyfill.js; dsh-bots patched)')
