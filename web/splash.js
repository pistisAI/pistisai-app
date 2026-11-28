function removeSplashFromWeb() {
  document.getElementById('splash')?.remove();
  document.getElementById('splash-branding')?.remove();
  document.body.style.background = 'transparent';
}
window.addEventListener('flutter-first-frame', removeSplashFromWeb);
setTimeout(removeSplashFromWeb, 8000);
