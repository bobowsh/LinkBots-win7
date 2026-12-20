// Startup view for the shell: open the Bots view and fold Harness's left sidebar away.
//
// dsh-bots' own client enters the Bots view once when the layout comes up, and folds the left
// sidebar when the Bots panel is *entered* from another view (#104, its foldSidebar on the panel
// transition). On a fresh page the auto-entry can land before that transition watcher is listening,
// so the Bots panel is up while the sidebar stays expanded; and if the auto-entry runs before the
// Bots panel is registered the page can stay on the default home. This script mirrors the same
// user actions once at startup: if no panel is shown after a short grace period, click the sidebar
// "Bots" entry; then if the Bots view is showing and the sidebar is still expanded, click the
// sidebar collapse toggle. A person who already touched the page, a different panel, or a profile
// without Bots is left alone. Same idea as LinkBotsCs' BotsStartupScript.
(() => {
  if (location.hostname === 'linkbotwin7.boot') return;
  const GRACE_MS = 1500;
  const TIMEOUT_MS = 60000;
  const PLUGIN_FOLD_WAIT_MS = 600;
  const startedAt = Date.now();
  let seenAt = 0;
  let botsClickedAt = 0;
  let done = false;
  const cancel = () => { done = true; };
  document.addEventListener('pointerdown', cancel, { capture: true, once: true });
  document.addEventListener('keydown', cancel, { capture: true, once: true });

  const botsEntry = () => document.querySelector('button[aria-label="Bots"]');
  const sidebarCollapsed = () => document.querySelector('[data-sidebar-collapsed]') !== null;
  const botsShown = () => !!document.querySelector('[data-dsh-bots-panel], .dshb');
  const collapseToggle = () => {
    const buttons = document.querySelectorAll('button');
    for (let i = 0; i < buttons.length; i++) {
      const b = buttons[i];
      const label = (b.getAttribute('aria-label') || '') + ' ' + (b.getAttribute('title') || '');
      if (/收起.*侧边栏|收起左侧栏|Toggle left sidebar/i.test(label)) return b;
      if (typeof b.className === 'string' && /\bPLGHAG_toggle\b/.test(b.className)) return b;
    }
    return null;
  };

  const tick = () => {
    if (done) return;
    if (Date.now() - startedAt > TIMEOUT_MS) { done = true; return; }
    const panel = document.querySelector('[data-global-panel]');
    if (!panel) {
      if (!botsEntry()) { setTimeout(tick, 250); return; }
      if (seenAt === 0) { seenAt = Date.now(); setTimeout(tick, 250); return; }
      if (Date.now() - seenAt < GRACE_MS) { setTimeout(tick, 250); return; }
      if (botsClickedAt === 0 || Date.now() - botsClickedAt > 1500) {
        try { botsEntry().click(); } catch (e) { }
        botsClickedAt = Date.now();
      }
      setTimeout(tick, 250);
      return;
    }
    if (!botsShown()) { done = true; return; }
    if (sidebarCollapsed()) { done = true; return; }
    if (botsClickedAt !== 0 && Date.now() - botsClickedAt < PLUGIN_FOLD_WAIT_MS) { setTimeout(tick, 250); return; }
    const toggle = collapseToggle();
    if (toggle) { try { toggle.click(); } catch (e) { } }
    done = true;
  };
  setTimeout(tick, 0);
})();
