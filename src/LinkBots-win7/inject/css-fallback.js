// Chromium 109 CSS fallback for the DSH 0.3.0-rc.3 Web UI and its plugins.
//
// WebView2 Fixed Version 109 is Chromium 109: it understands neither color-mix() (Chrome 111) nor
// light-dark() (Chrome 123). Every CSS declaration using them is dropped whole, so tinted chips and
// tags, card fills, document-selection colours, hover washes and the bot avatars lost their colours.
// DSH defines many colour tokens as color-mix(...) custom properties on <body>; this script rewrites
// the page's own <style> blocks and same-origin stylesheets at runtime, resolving var() chains and
// pre-mixing the colours to plain rgb()/rgba() values 109 accepts. It is a no-op in a newer engine.
(function () {
  'use strict';
  var host = location && location.hostname;
  if (host === 'linkbotwin7.boot') return;
  if (typeof CSS !== 'undefined' && CSS.supports && CSS.supports('color', 'color-mix(in srgb, red 50%, blue)')) return;
  if (window.__linkbotCss109) return;

  var MARK = 'data-linkbot-css109';
  var probe = null;
  var varCache = null;

  function body() { return document.body || document.documentElement; }
  function ensureProbe() {
    if (probe && probe.isConnected) return probe;
    probe = document.createElement('div');
    probe.setAttribute(MARK, 'probe');
    probe.style.cssText = 'position:fixed;left:-9999px;top:-9999px;width:0;height:0;overflow:hidden;visibility:hidden;pointer-events:none';
    body().appendChild(probe);
    return probe;
  }

  function lookupVar(name) {
    if (varCache && varCache.has(name)) return varCache.get(name);
    var value = '';
    var p = ensureProbe();
    var cs = getComputedStyle(p);
    if (cs && cs.getPropertyValue) value = (cs.getPropertyValue(name) || '').trim();
    if (!value && document.documentElement) {
      value = (getComputedStyle(document.documentElement).getPropertyValue(name) || '').trim();
    }
    if (varCache) varCache.set(name, value);
    return value;
  }

  // --- small CSS text scanner (balanced parentheses, top-level commas) ---------------------------

  function findClose(text, openAt) {
    var depth = 0;
    for (var i = openAt; i < text.length; i++) {
      var ch = text.charAt(i);
      if (ch === '"' || ch === "'") {
        var quote = ch;
        for (i++; i < text.length; i++) {
          if (text.charAt(i) === '\\') { i++; continue; }
          if (text.charAt(i) === quote) break;
        }
        continue;
      }
      if (ch === '/' && text.charAt(i + 1) === '*') {
        var end = text.indexOf('*/', i + 2);
        if (end < 0) return -1;
        i = end + 1;
        continue;
      }
      if (ch === '(') depth++;
      else if (ch === ')') { depth--; if (depth === 0) return i; }
    }
    return -1;
  }

  function splitTopLevel(text, sep) {
    var parts = [];
    var depth = 0, start = 0;
    for (var i = 0; i < text.length; i++) {
      var ch = text.charAt(i);
      if (ch === '"' || ch === "'") {
        var quote = ch;
        for (i++; i < text.length; i++) {
          if (text.charAt(i) === '\\') { i++; continue; }
          if (text.charAt(i) === quote) break;
        }
        continue;
      }
      if (ch === '(') depth++;
      else if (ch === ')') depth--;
      else if (ch === sep && depth === 0) { parts.push(text.slice(start, i)); start = i + 1; }
    }
    parts.push(text.slice(start));
    return parts;
  }

  // --- var() expansion --------------------------------------------------------------------------

  function expandVars(text, depth) {
    if (depth > 16 || text.indexOf('var(') < 0) return text;
    var out = '', i = 0;
    while (i < text.length) {
      var at = text.indexOf('var(', i);
      if (at < 0) { out += text.slice(i); break; }
      out += text.slice(i, at);
      var close = findClose(text, at + 3);
      if (close < 0) { out += text.slice(at); break; }
      var inner = text.slice(at + 4, close);
      var comma = splitTopLevel(inner, ',');
      var name = comma[0].trim();
      var fallback = comma.length > 1 ? comma.slice(1).join(',').trim() : '';
      var value = name.charAt(0) === '-' ? lookupVar(name) : '';
      if (!value) value = fallback;
      out += expandVars(value, depth + 1);
      i = close + 1;
    }
    return out;
  }

  // --- colours ----------------------------------------------------------------------------------

  function parseComputed(color) {
    var m = /^rgba?\(\s*([0-9.]+)[,\s]+([0-9.]+)[,\s]+([0-9.]+)(?:[,\s/]+([0-9.]+))?\s*\)$/.exec(color);
    if (!m) return null;
    return [Number(m[1]), Number(m[2]), Number(m[3]), m[4] === undefined ? 1 : Number(m[4])];
  }

  // Resolve any colour expression 109 understands (hex, rgb(), hsl(), named, var-expanded) to [r,g,b,a].
  function parseColor(expr, depth) {
    if (depth > 12) return null;
    var text = expandVars(String(expr == null ? '' : expr).trim(), 0);
    if (!text) return null;
    if (text.indexOf('color-mix(') >= 0 || text.indexOf('light-dark(') >= 0) {
      var mixed = replaceFuncs(text, depth + 1);
      if (mixed === text && (mixed.indexOf('color-mix(') >= 0 || mixed.indexOf('light-dark(') >= 0)) return null;
      text = mixed;
      if (text.indexOf('color-mix(') >= 0 || text.indexOf('light-dark(') >= 0) return null;
    }
    if (text === 'transparent') return [0, 0, 0, 0];
    var p = ensureProbe();
    p.style.color = '';
    p.style.color = text;
    if (!p.style.color) return null;
    var computed = getComputedStyle(p).color;
    return parseComputed(computed);
  }

  function rgba(c) {
    if (!c) return null;
    var a = c[3] >= 1 ? 1 : Math.max(0, c[3]);
    return 'rgba(' + Math.round(c[0]) + ', ' + Math.round(c[1]) + ', ' + Math.round(c[2]) + ', ' + (Math.round(a * 1000) / 1000) + ')';
  }

  function colorPart(part, depth) {
    var text = part.trim();
    var pct = null;
    var m = /^(.*\S)\s+([0-9.]+)%$/.exec(text);
    if (m) { text = m[1].trim(); pct = Number(m[2]); }
    // Color functions can carry a percentage inside their parentheses; the regex above only strips a
    // trailing one, which is the color-mix weight syntax (e.g. "var(--x) 10%").
    return { color: parseColor(text, depth + 1), pct: pct };
  }

  function evalColorMix(inner, depth) {
    var parts = splitTopLevel(inner, ',');
    if (parts.length < 3) return null;
    var mode = parts[0].trim();
    if (!/^in\s+/i.test(mode)) return null;
    var a = colorPart(parts[1], depth + 1);
    var b = colorPart(parts[2], depth + 1);
    var pctA = a.pct, pctB = b.pct;
    if (pctA === null && pctB === null) { pctA = 50; pctB = 50; }
    else if (pctA === null) pctA = 100 - pctB;
    else if (pctB === null) pctB = 100 - pctA;
    var sum = pctA + pctB;
    if (!(sum > 0)) return null;
    var wa = pctA / sum, wb = pctB / sum;
    if (!a.color || !b.color) {
      // Unknown side: when it is mixed with transparent, keep a neutral tint of the same strength;
      // when the other side is known, the known colour is the closest 109 can get.
      var unknownIsA = !a.color;
      var unknownPct = unknownIsA ? wa : wb;
      var known = unknownIsA ? b.color : a.color;
      if (known && known[3] === 0) return rgba([127, 127, 127, unknownPct]);
      if (known) return rgba(known);
      return null;
    }
    var aA = a.color[3] * wa, aB = b.color[3] * wb;
    var alpha = aA + aB;
    if (alpha <= 0) return 'rgba(0, 0, 0, 0)';
    var r = (a.color[0] * aA + b.color[0] * aB) / alpha;
    var g = (a.color[1] * aA + b.color[1] * aB) / alpha;
    var bl = (a.color[2] * aA + b.color[2] * aB) / alpha;
    return rgba([r, g, bl, alpha]);
  }

  function evalLightDark(inner, depth) {
    var parts = splitTopLevel(inner, ',');
    if (parts.length < 2) return null;
    var scheme = '';
    try {
      var root = getComputedStyle(document.documentElement);
      var b = document.body ? getComputedStyle(document.body) : root;
      scheme = (b.colorScheme || root.colorScheme || '') + ' ' + (root.getPropertyValue('color-scheme') || '');
      if (!scheme.trim()) scheme = (document.documentElement.getAttribute('style') || '') + ' ' + (document.body && document.body.getAttribute('style') || '');
    } catch (e) { scheme = ''; }
    var dark = /\bdark\b/.test(scheme) && !/^\s*light\b/.test(scheme);
    var c = parseColor(dark ? parts[1] : parts[0], depth + 1);
    return rgba(c);
  }

  // Replace every (possibly nested) color-mix()/light-dark() call in a CSS text with an rgba() value.
  function replaceFuncs(text, depth) {
    if (depth > 12) return text;
    var out = '', i = 0;
    while (i < text.length) {
      var lower = text.toLowerCase();
      var atMix = lower.indexOf('color-mix(', i);
      var atLD = lower.indexOf('light-dark(', i);
      var at = -1, kind = '';
      if (atMix >= 0 && (atLD < 0 || atMix < atLD)) { at = atMix; kind = 'color-mix'; }
      else if (atLD >= 0) { at = atLD; kind = 'light-dark'; }
      if (at < 0) { out += text.slice(i); break; }
      out += text.slice(i, at);
      var open = at + kind.length;
      var close = findClose(text, open);
      if (close < 0) { out += text.slice(at); break; }
      var inner = text.slice(open + 1, close);
      var value = kind === 'color-mix' ? evalColorMix(inner, depth + 1) : evalLightDark(inner, depth + 1);
      if (value === null) {
        // Could not resolve yet: keep the function (with any nested calls resolved) so nothing is lost.
        out += kind + '(' + replaceFuncs(inner, depth + 1) + ')';
      } else {
        out += value;
      }
      i = close + 1;
    }
    return out;
  }

  function transformCss(text) {
    if (!text || (text.indexOf('color-mix(') < 0 && text.indexOf('light-dark(') < 0)) return text;
    varCache = new Map();
    try {
      return replaceFuncs(text, 0);
    } catch (e) {
      return text;
    } finally {
      varCache = null;
    }
  }

  // --- DOM wiring -------------------------------------------------------------------------------

  var styles = new Map();   // <style> element -> { raw, applied }
  var links = new Map();    // <link> element -> { styleEl, raw, applied }
  var pending = [];         // styles seen before <body> exists (theme tokens live on body)
  var rethemeTimer = 0;

  function needsWork(text) { return !!text && (text.indexOf('color-mix(') >= 0 || text.indexOf('light-dark(') >= 0); }

  function applyStyle(el) {
    if (!el || !el.isConnected || el.hasAttribute(MARK)) return;
    var text = el.textContent || '';
    var entry = styles.get(el);
    var raw;
    if (!entry || text !== entry.applied) raw = text;
    else raw = entry.raw;
    if (!needsWork(raw)) { if (entry) styles.delete(el); return; }
    var out = transformCss(raw);
    if (out !== text) el.textContent = out;
    styles.set(el, { raw: raw, applied: out });
  }

  function applyLink(link) {
    if (!link || links.has(link) || !link.href || link.hasAttribute(MARK)) return;
    var href;
    try { href = new URL(link.getAttribute('href'), location.href); } catch (e) { return; }
    if (href.origin !== location.origin) return;
    links.set(link, null); // reserve
    fetch(href.href, { credentials: 'same-origin' }).then(function (r) {
      if (!r.ok) throw new Error('HTTP ' + r.status);
      return r.text();
    }).then(function (raw) {
      if (!needsWork(raw)) { links.delete(link); return; }
      var out = transformCss(raw);
      var styleEl = document.createElement('style');
      styleEl.setAttribute(MARK, 'link');
      styleEl.setAttribute('data-href', href.pathname);
      styleEl.textContent = out;
      if (link.parentNode) link.parentNode.insertBefore(styleEl, link.nextSibling);
      links.set(link, { styleEl: styleEl, raw: raw, applied: out });
    }).catch(function () { links.delete(link); });
  }

  function scanNode(node) {
    if (!node || node.nodeType !== 1) return;
    if (!document.body) { if (node.tagName === 'STYLE') pending.push(node); return; }
    if (node.tagName === 'STYLE') applyStyle(node);
    else if (node.tagName === 'LINK' && /(^|\s)stylesheet(\s|$)/i.test(node.rel || '')) applyLink(node);
    var list = node.querySelectorAll ? node.querySelectorAll('style,link[rel~="stylesheet"]') : [];
    for (var i = 0; i < list.length; i++) {
      var el = list[i];
      if (el.tagName === 'STYLE') applyStyle(el);
      else applyLink(el);
    }
  }

  function scanAll() {
    if (!document.body) return;
    var stylesNow = document.querySelectorAll('style');
    for (var i = 0; i < stylesNow.length; i++) applyStyle(stylesNow[i]);
    var linkNow = document.querySelectorAll('link[rel~="stylesheet"]');
    for (var j = 0; j < linkNow.length; j++) applyLink(linkNow[j]);
    var queued = pending.splice(0);
    for (var k = 0; k < queued.length; k++) applyStyle(queued[k]);
  }

  function reTheme() {
    varCache = null;
    styles.forEach(function (entry, el) {
      if (!el.isConnected || el.hasAttribute(MARK)) { styles.delete(el); return; }
      var out = transformCss(entry.raw);
      if (el.textContent !== out) el.textContent = out;
      entry.applied = out;
    });
    links.forEach(function (entry, link) {
      if (!entry || !entry.styleEl || !entry.styleEl.isConnected) return;
      var out = transformCss(entry.raw);
      if (entry.styleEl.textContent !== out) entry.styleEl.textContent = out;
      entry.applied = out;
    });
  }

  function scheduleRetheme() {
    if (rethemeTimer) return;
    rethemeTimer = setTimeout(function () { rethemeTimer = 0; reTheme(); }, 30);
  }

  function start() {
    var ready = !!document.body;
    var mo = new MutationObserver(function (mutations) {
      if (!ready && document.body) { ready = true; scanAll(); scheduleRetheme(); }
      for (var i = 0; i < mutations.length; i++) {
        var m = mutations[i];
        if (m.type === 'childList') {
          for (var j = 0; j < m.addedNodes.length; j++) scanNode(m.addedNodes[j]);
        } else if (m.type === 'characterData') {
          var parent = m.target && m.target.parentElement;
          if (parent && parent.tagName === 'STYLE') applyStyle(parent);
        }
      }
    });
    mo.observe(document.documentElement || document, { childList: true, subtree: true, characterData: true });

    var attrObs = new MutationObserver(function () { if (document.body) scheduleRetheme(); });
    attrObs.observe(document.documentElement, { attributes: true, attributeFilter: ['style', 'class', 'data-ds-theme-source', 'data-theme'] });
    if (document.body) attrObs.observe(document.body, { attributes: true, attributeFilter: ['style', 'class', 'data-theme'] });

    if (document.body) scanAll();
    else {
      document.addEventListener('DOMContentLoaded', function () { scanAll(); scheduleRetheme(); });
    }
    // body appears later (SPA): flush the queued styles then
    var bodyPoll = setInterval(function () {
      if (document.body) {
        clearInterval(bodyPoll);
        try { attrObs.observe(document.body, { attributes: true, attributeFilter: ['style', 'class', 'data-theme'] }); } catch (e) { }
        scanAll();
      }
    }, 20);
    setTimeout(function () { clearInterval(bodyPoll); }, 15000);
    scheduleRetheme();
  }

  window.__linkbotCss109 = { transformCss: transformCss, parseColor: parseColor };
  if (document.documentElement) start();
  else document.addEventListener('DOMContentLoaded', start);
})();
