(() => {
  const def = (obj, name, value) => {
    if (obj == null || typeof obj[name] !== 'undefined') return;
    try { Object.defineProperty(obj, name, { value, writable: true, configurable: true }); } catch {}
  };
  // Promise.withResolvers (Chrome 119)
  def(Promise, 'withResolvers', function () {
    let resolve, reject;
    const promise = new Promise((res, rej) => { resolve = res; reject = rej; });
    return { promise, resolve, reject };
  });
  // Promise.try (Chrome 128)
  def(Promise, 'try', function (fn, ...args) {
    return new Promise((resolve) => resolve(fn(...args)));
  });
  // AbortSignal.any (Chrome 116), AbortSignal.timeout (Chrome 103)
  if (typeof AbortSignal !== 'undefined') {
    def(AbortSignal, 'any', function (signals) {
      const controller = new AbortController();
      const list = Array.from(signals);
      for (const s of list) {
        if (s.aborted) { controller.abort(s.reason); return controller.signal; }
      }
      for (const s of list) s.addEventListener('abort', () => controller.abort(s.reason), { once: true });
      return controller.signal;
    });
    def(AbortSignal, 'timeout', function (ms) {
      const controller = new AbortController();
      setTimeout(() => controller.abort(new DOMException('The signal timed out', 'TimeoutError')), ms);
      return controller.signal;
    });
  }
  // Change array by copy (Chrome 110)
  def(Array.prototype, 'toReversed', function () { return Array.from(this).reverse(); });
  def(Array.prototype, 'toSorted', function (compare) { return Array.from(this).sort(compare); });
  def(Array.prototype, 'toSpliced', function (start, deleteCount, ...items) {
    const a = Array.from(this); a.splice(start, deleteCount, ...items); return a;
  });
  def(Array.prototype, 'with', function (index, value) {
    const a = Array.from(this); const i = index < 0 ? a.length + index : index; a[i] = value; return a;
  });
  // Grouped collections (Chrome 117). The spec returns a null-prototype object, so keys such as
  // "__proto__" or "toString" become ordinary own properties (an object literal would break).
  def(Object, 'groupBy', function (items, callback) {
    const out = Object.create(null); let i = 0;
    for (const it of items) {
      const k = callback(it, i++);
      if (Object.prototype.hasOwnProperty.call(out, k)) out[k].push(it); else out[k] = [it];
    }
    return out;
  });
  def(Map, 'groupBy', function (items, callback) {
    const out = new Map(); let i = 0;
    for (const it of items) { const k = callback(it, i++); if (!out.has(k)) out.set(k, []); out.get(k).push(it); }
    return out;
  });
  // Array.fromAsync (Chrome 121)
  def(Array, 'fromAsync', async function (items) {
    const out = []; for await (const it of items) out.push(it); return out;
  });
  // URL.canParse (Chrome 120)
  if (typeof URL !== 'undefined') {
    def(URL, 'canParse', function (url, base) { try { new URL(url, base); return true; } catch { return false; } });
  }
  // String well-formed helpers (Chrome 111)
  def(String.prototype, 'toWellFormed', function () {
    const s = String(this);
    let out = '';
    for (let i = 0; i < s.length; i++) {
      const c = s.charCodeAt(i);
      if (c >= 0xD800 && c <= 0xDBFF) {
        const d = i + 1 < s.length ? s.charCodeAt(i + 1) : 0;
        if (d >= 0xDC00 && d <= 0xDFFF) { out += s.charAt(i) + s.charAt(i + 1); i++; }
        else out += '\uFFFD';
      } else if (c >= 0xDC00 && c <= 0xDFFF) out += '\uFFFD';
      else out += s.charAt(i);
    }
    return out;
  });
  def(String.prototype, 'isWellFormed', function () { return String(this).toWellFormed() === String(this); });
  // ArrayBuffer transfer (Chrome 114)
  if (typeof ArrayBuffer !== 'undefined') {
    def(ArrayBuffer.prototype, 'transfer', function () { return this.slice(0); });
    def(ArrayBuffer.prototype, 'transferToFixedLength', function () { return this.slice(0); });
  }
})();
