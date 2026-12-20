// Native folder picker bridge for the DSH desktop shell.
//
// DSH 0.3.0-rc.3 and dsh-bots 0.27.3+ (LegacyImportModal #141, add-project, skill-from-folder) look
// for a desktop preload bridge at globalThis.__DSH_DIRECTORY_PICKER__: { pick() -> Promise<string|null> }.
// The Electron preload provides it from its main process; here the WinForms shell owns the native
// FolderBrowserDialog (MainForm.PickDirectory). Without this bridge the page falls back to the web
// picker, which fails in WebView2 and shows "这里打不开文件夹选择框，请直接输入或粘贴路径。".
(() => {
  if (location.hostname === 'linkbotwin7.boot') return;
  if (window.__DSH_DIRECTORY_PICKER__ && typeof window.__DSH_DIRECTORY_PICKER__.pick === 'function') return;
  let seq = 0;
  const pending = new Map();
  const resolveOne = (id, path, error) => {
    const entry = pending.get(id);
    if (!entry) return;
    pending.delete(id);
    if (error) entry.reject(new Error(String(error)));
    else entry.resolve(path === undefined ? null : path);
  };
  const bridge = {
    pick() {
      return new Promise((resolve, reject) => {
        const id = ++seq;
        pending.set(id, { resolve, reject });
        try {
          window.chrome.webview.postMessage(JSON.stringify({ source: 'linkbot-directory-picker', id }));
        } catch (e) {
          pending.delete(id);
          reject(new Error('directory picker bridge unavailable'));
        }
      });
    },
  };
  Object.defineProperty(window, '__DSH_DIRECTORY_PICKER__', { value: bridge, configurable: true, writable: true });
  try {
    window.chrome.webview.addEventListener('message', (event) => {
      let payload = event.data;
      if (typeof payload === 'string') { try { payload = JSON.parse(payload); } catch (e) { return; } }
      if (payload && payload.source === 'linkbot-directory-picker' && payload.id !== undefined)
        resolveOne(payload.id, payload.path, payload.error);
    });
  } catch (e) { }
})();
