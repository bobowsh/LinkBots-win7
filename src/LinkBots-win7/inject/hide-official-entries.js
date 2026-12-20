(() => {
  // The boot page's CSP (style-src 'self') blocks an injected <style>; it has no menus anyway.
  if (location.hostname === 'linkbotwin7.boot') return;
  const css = '[role="menu"] button[role="menuitem"]:has(svg[data-icon="dsw-icon-user-outline-medium"]),'
    + '[role="menu"] button[role="menuitem"]:has(svg[data-icon="dsw-icon-paper-plane-outline-medium"])'
    + '{display:none !important}';
  const add = () => {
    try {
      const root = document.head || document.documentElement;
      if (!root) return false;
      if (document.querySelector('style[data-linkbot-hide-official]')) return true;
      const style = document.createElement('style');
      style.setAttribute('data-linkbot-hide-official', '');
      style.textContent = css;
      root.appendChild(style);
      return true;
    } catch { return false; }
  };
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', add, { once: true });
  add();
})();
