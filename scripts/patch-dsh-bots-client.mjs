// Make the dsh-bots 0.27.3 client bundle work on WebView2 Fixed 109 (Chromium 109).
//
// The plugin builds colours with CSS color-mix() (Chromium 111+). Chromium 109 drops every
// declaration that uses it, so bot avatars lose their background (transparent circle with white
// initials), status dots lose their border and all tint() backgrounds disappear. Replace those
// expressions with the same colours computed in JS (rgb/rgba), which 109 understands.
//
// Usage: node patch-dsh-bots-client.mjs <dsh-bots package dir | client.js>
import { readFileSync, writeFileSync, statSync } from 'node:fs'
import { join } from 'node:path'

const target = process.argv[2]
if (!target) { console.error('usage: patch-dsh-bots-client.mjs <dsh-bots package dir | client.js>'); process.exit(2) }
let file = target
try { if (statSync(target).isDirectory()) file = join(target, 'client.js') } catch { /* missing */ }
let text = readFileSync(file, 'utf8')
if (text.includes('const mixColor =')) {
  console.log('already patched:', file)
  process.exit(0)
}

function replaceOnce(from, to, label) {
  const at = text.indexOf(from)
  if (at < 0) throw new Error('pattern not found (' + label + '): ' + from.slice(0, 80))
  text = text.slice(0, at) + to + text.slice(at + from.length)
}

replaceOnce(
  "    const tint = (color, pct) => `color-mix(in srgb, ${color} ${pct}%, transparent)`;",
  `    // Chromium 109 (WebView2 Fixed 109) has no color-mix(): a declaration using it is dropped
    // whole, which made bot avatars transparent and tints invisible. Mix the colours in JS instead.
    const parseColor = (value) => {
      const s = String(value == null ? '' : value).trim();
      let m = /^#([0-9a-f]{3})$/i.exec(s);
      if (m) return [parseInt(m[1][0] + m[1][0], 16), parseInt(m[1][1] + m[1][1], 16), parseInt(m[1][2] + m[1][2], 16), 1];
      m = /^#([0-9a-f]{6})$/i.exec(s);
      if (m) return [parseInt(m[1].slice(0, 2), 16), parseInt(m[1].slice(2, 4), 16), parseInt(m[1].slice(4, 6), 16), 1];
      m = /^rgba?\\(\\s*([\\d.]+)\\s*,\\s*([\\d.]+)\\s*,\\s*([\\d.]+)(?:\\s*,\\s*([\\d.]+))?\\s*\\)$/i.exec(s);
      if (m) return [Number(m[1]), Number(m[2]), Number(m[3]), m[4] === undefined ? 1 : Number(m[4])];
      return null;
    };
    // color-mix(in srgb, color pct%, other): color keeps pct, other fills the rest.
    const mixColor = (color, pct, other) => {
      const a = parseColor(color);
      const b = parseColor(other);
      if (!a || !b) return color;
      const t = Math.max(0, Math.min(100, Number(pct))) / 100;
      const ch = (i) => Math.round(a[i] * t + b[i] * (1 - t));
      return 'rgb(' + ch(0) + ', ' + ch(1) + ', ' + ch(2) + ')';
    };
    // color-mix(in srgb, color pct%, transparent); CSS variables cannot be parsed here, so they
    // fall back to a neutral grey tint of the same alpha.
    const tint = (color, pct) => {
      const t = Math.max(0, Math.min(100, Number(pct))) / 100;
      const c = parseColor(color);
      if (!c) return 'rgba(127, 127, 127, ' + (Math.round(t * 1000) / 1000) + ')';
      return 'rgba(' + Math.round(c[0]) + ', ' + Math.round(c[1]) + ', ' + Math.round(c[2]) + ', ' + (Math.round(t * c[3] * 1000) / 1000) + ')';
    };`,
  'tint helper'
)

replaceOnce(
  "faint: 'color-mix(in srgb, var(--dsw-alias-label-primary-dimmed, var(--dsw-alias-label-primary)) 82%, transparent)',",
  "faint: 'var(--dsw-alias-label-primary-dimmed, var(--dsw-alias-label-primary))',",
  'faint text'
)

replaceOnce(
  'background: `linear-gradient(150deg, color-mix(in srgb, ${color} 82%, #fff) 0%, ${color} 48%, color-mix(in srgb, ${color} 80%, #000) 100%)`,',
  'background: `linear-gradient(150deg, ${mixColor(color, 82, \'#fff\')} 0%, ${color} 48%, ${mixColor(color, 80, \'#000\')} 100%)`,',
  'bot avatar gradient'
)

replaceOnce(
  'background: `radial-gradient(circle, color-mix(in srgb, ${color} 75%, #000), color-mix(in srgb, ${color} 55%, #000))`',
  'background: `radial-gradient(circle, ${mixColor(color, 75, \'#000\')}, ${mixColor(color, 55, \'#000\')})`',
  'pending avatar gradient'
)

replaceOnce(
  'background: `linear-gradient(150deg, color-mix(in srgb, ${color} 80%, #fff) 0%, ${color} 50%, color-mix(in srgb, ${color} 82%, #000) 100%)`,',
  'background: `linear-gradient(150deg, ${mixColor(color, 80, \'#fff\')} 0%, ${color} 50%, ${mixColor(color, 82, \'#000\')} 100%)`,',
  'small avatar gradient'
)

replaceOnce(
  "tint: 'color-mix(in srgb, var(--dsw-alias-brand-primary, #4d6bfe) 8%, var(--dsw-alias-bg-layer-1, #fff))',",
  "tint: 'var(--dsw-alias-interactive-bg-hover, rgba(127, 127, 127, 0.08))',",
  'upgrade-note tint'
)

replaceOnce(
  'background: `color-mix(in srgb, ${ink} 12%, transparent)`,',
  'background: tint(ink, 12),',
  'ink badge background'
)

if (text.includes('color-mix(in srgb, ${') || text.includes('color-mix(in srgb, var('))
  throw new Error('a color-mix() expression is still present after patching: ' + file)
writeFileSync(file, text, 'utf8')
console.log('patched:', file)
