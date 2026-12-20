(() => {
  if (location.hostname === 'linkbotwin7.boot') return; // the boot page has BootChromeScript
  const HEIGHT = 40;
  const mark = () => {
    const root = document.documentElement;
    if (!root) return false;
    root.setAttribute('data-windows-titlebar', '');
    root.style.setProperty('--dsh-windows-titlebar-height', HEIGHT + 'px');
    return true;
  };
  if (!mark()) {
    const observer = new MutationObserver(() => { if (mark()) observer.disconnect(); });
    observer.observe(document, { childList: true });
  }
  const post = (act) => { try { window.chrome.webview.postMessage(JSON.stringify({ source: 'linkbot-cs-caption', act })); } catch {} };
  const isControl = (el) => !!(el && el.closest && el.closest('button, a, input, select, textarea, [role="button"], [contenteditable]'));
  const add = () => {
    if (!document.body || document.getElementById('linkbot-cs-caption')) return;
    const style = document.createElement('style');
    style.setAttribute('data-linkbot-cs-caption', '');
    style.textContent = '#linkbot-cs-caption{position:fixed;top:0;right:0;height:40px;display:flex;z-index:2147483647;}'
      + '#linkbot-cs-caption button{width:46px;height:40px;border:0;margin:0;padding:0;background:transparent;'
      + 'color:var(--dsw-alias-label-primary,#5a5a5a);font:16px/1 "Segoe UI",sans-serif;cursor:default;}'
      + '#linkbot-cs-caption button:hover{background:rgba(128,128,128,.18);}'
      + '#linkbot-cs-caption button[data-act="close"]:hover{background:#e81123;color:#fff;}';
    (document.head || document.documentElement).appendChild(style);
    const box = document.createElement('div');
    box.id = 'linkbot-cs-caption';
    box.innerHTML = '<button data-act="min" title="最小化">&#x2212;</button>'
      + '<button data-act="max" title="最大化">&#x25A1;</button>'
      + '<button data-act="close" title="关闭">&#x2715;</button>';
    box.addEventListener('click', (e) => {
      const b = e.target.closest && e.target.closest('button[data-act]');
      if (b) post(b.getAttribute('data-act'));
    });
    document.body.appendChild(box);
  };
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', add, { once: true });
  add();
  document.addEventListener('mousedown', (e) => {
    if (e.button !== 0 || e.clientY > HEIGHT) return;
    if (isControl(e.target)) return;
    post('drag');
  });
  document.addEventListener('dblclick', (e) => {
    if (e.clientY > HEIGHT || isControl(e.target)) return;
    post('max');
  });
})();
