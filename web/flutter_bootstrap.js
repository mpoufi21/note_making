{{flutter_js}}
{{flutter_build_config}}

_flutter.loader.load();

// Push notifications (web/sw.js). Takes over from Flutter's older offline-cache
// service worker, which is why Flutter's own one is not registered above.
if ('serviceWorker' in navigator) {
  navigator.serviceWorker.register('sw.js');
}
