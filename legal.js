(() => {
  'use strict';

  try {
    const saved = JSON.parse(localStorage.getItem('speedshare_web_settings_v1') || '{}');
    const dark = typeof saved.darkMode === 'boolean'
      ? saved.darkMode
      : Boolean(window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)').matches);
    document.documentElement.setAttribute('data-theme', dark ? 'dark' : 'light');
  } catch (_) {}
})();
