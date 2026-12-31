'use strict';
// Match the saved Flutter SharedPreferences choice while the engine starts.
try {
  if (localStorage.getItem('flutter.pref_dark_mode') === 'true') {
    document.documentElement.dataset.theme = 'dark';
    document.querySelector('meta[name="theme-color"]').content = '#141217';
  }
} catch (_) {
  // Keep the standard branded startup when local storage is unavailable.
}

window.addEventListener('flutter-first-frame', function () {
  document.getElementById('startup')?.remove();
}, {once: true});
