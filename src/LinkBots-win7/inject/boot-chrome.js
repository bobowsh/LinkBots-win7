(() => {
  if (location.hostname !== 'linkbotwin7.boot') return;
  const post = (act) => { try { window.chrome.webview.postMessage(JSON.stringify({ source: 'linkbot-cs-caption', act })); } catch {} };
  const isControl = (el) => !!(el && el.closest && el.closest('button, a, input, select, textarea, [role="button"], [contenteditable]'));
  const add = () => {
    if (!document.body || document.getElementById('linkbot-cs-caption')) return;
    const link = document.createElement('link');
    link.rel = 'stylesheet';
    link.href = '/boot-chrome.css';
    document.head.appendChild(link);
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
    if (e.button !== 0 || e.clientY > 40) return;
    if (isControl(e.target)) return;
    post('drag');
  });
  document.addEventListener('dblclick', (e) => {
    if (e.clientY > 40 || isControl(e.target)) return;
    post('max');
  });
})();
