(() => {
  const listeners = [];
  try {
    window.chrome.webview.addEventListener('message', (event) => {
      let payload = event.data;
      if (typeof payload === 'string') { try { payload = JSON.parse(payload); } catch { return; } }
      for (const listener of listeners.slice()) { try { listener(payload); } catch {} }
    });
  } catch {}
  const post = (message) => { try { window.chrome.webview.postMessage(JSON.stringify(message)); } catch {} };
  window.linkbot = {
    onStatus(listener) {
      listeners.push(listener);
      return () => { const i = listeners.indexOf(listener); if (i >= 0) listeners.splice(i, 1); };
    },
    retry() { post({ source: 'linkbot-cs-boot', cmd: 'retry' }); return Promise.resolve(); },
    openPath(what) { post({ source: 'linkbot-cs-boot', cmd: 'openPath', what }); return Promise.resolve(); },
  };
})();
