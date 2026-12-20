// Restyle DSH's own "正在加载设置…" splash into the shell's boot page look.
//
// The shell shows its pretty boot page (LB mark, LinkBot, progress bar) while the DSH host starts;
// once the web UI loads, DSH draws its own full-window onboarding overlay with a single
// `[role=status]` line of text at the very top of a white screen. That is the "ugly" page. This
// script injects one stylesheet that:
//   * only applies while the overlay is the loading state (it contains just a [role=status] line,
//     matched with :has() so other onboarding screens are untouched),
//   * gives it the boot page's dark background and typography,
//   * centers the text horizontally and vertically (the status element is otherwise full height),
//   * adds the same LB mark and a thin indeterminate bar as the boot page.
(function () {
  if (window.__linkbotLoadingScreen) return;
  window.__linkbotLoadingScreen = true;

  var CSS = [
    // The loading overlay: same background and text colours as boot.css (:root tokens).
    '[class*="_onboardingOverlay"]:has(> [class*="_onboardingStage"] > [role="status"]) {',
    '  background: #0f1115 !important;',
    '}',
    // Center the single line both ways and stack the mark / text / bar like the boot page.
    '[class*="_onboardingOverlay"]:has(> [class*="_onboardingStage"] > [role="status"]) > [class*="_onboardingStage"] {',
    '  width: 100% !important;',
    '  height: 100% !important;',
    '  display: flex !important;',
    '  flex-direction: column !important;',
    '  align-items: center !important;',
    '  justify-content: center !important;',
    '  gap: 16px !important;',
    '  padding: 32px !important;',
    '  text-align: center !important;',
    '}',
    // The LB mark, drawn with a pseudo element so DSH's DOM stays untouched.
    '[class*="_onboardingOverlay"]:has(> [class*="_onboardingStage"] > [role="status"]) > [class*="_onboardingStage"]::before {',
    '  content: "LB";',
    '  display: grid;',
    '  place-items: center;',
    '  width: 56px;',
    '  height: 56px;',
    '  border-radius: 14px;',
    '  background: #4d6bfe;',
    '  color: #ffffff;',
    '  font: 600 22px/1 "Segoe UI", "PingFang SC", "Microsoft YaHei", system-ui, sans-serif;',
    '  letter-spacing: .02em;',
    '}',
    // The status line itself: centered, muted, boot-page typography.
    '[class*="_onboardingOverlay"]:has(> [class*="_onboardingStage"] > [role="status"]) > [class*="_onboardingStage"] > [role="status"] {',
    '  width: auto !important;',
    '  height: auto !important;',
    '  flex: 0 0 auto !important;',
    '  text-align: center !important;',
    '  color: #98a1b3 !important;',
    '  font: 14px/1.6 "Segoe UI", "PingFang SC", "Microsoft YaHei", system-ui, sans-serif !important;',
    '  letter-spacing: .02em;',
    '}',
    // The same thin indeterminate bar the boot page shows while the host starts.
    '[class*="_onboardingOverlay"]:has(> [class*="_onboardingStage"] > [role="status"]) > [class*="_onboardingStage"]::after {',
    '  content: "";',
    '  width: 180px;',
    '  height: 3px;',
    '  border-radius: 2px;',
    '  background: linear-gradient(90deg, #262b36 0%, #4d6bfe 50%, #262b36 100%);',
    '  background-size: 200% 100%;',
    '  animation: linkbot-loading-sweep 1.2s linear infinite;',
    '}',
    // The window's caption buttons would otherwise use their light-theme grey and disappear on the
    // dark overlay; keep them readable while the loading screen is up.
    'body:has([class*="_onboardingOverlay"] [role="status"]) #linkbot-cs-caption button {',
    '  color: #e8ebf2 !important;',
    '}',
    '@keyframes linkbot-loading-sweep {',
    '  from { background-position: 200% 0; }',
    '  to { background-position: -200% 0; }',
    '}',
  ].join('\n');

  function install() {
    if (!document.documentElement) { setTimeout(install, 10); return; }
    if (document.getElementById('__linkbot-loading-screen')) return;
    var style = document.createElement('style');
    style.id = '__linkbot-loading-screen';
    style.textContent = CSS;
    (document.head || document.documentElement).appendChild(style);
  }

  install();
})();
