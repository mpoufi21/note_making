// Service worker: shows push notifications (sent by the `push` Edge Function)
// and opens the right note when one is tapped. Registered by
// flutter_bootstrap.js; it replaces Flutter's old offline-cache worker.

self.addEventListener('install', () => self.skipWaiting());

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    // Left behind by Flutter's previous worker.
    for (const key of await caches.keys()) {
      if (key.startsWith('flutter')) await caches.delete(key);
    }
    await self.clients.claim();
  })());
});

self.addEventListener('push', (event) => {
  let data = {};
  try {
    data = event.data ? event.data.json() : {};
  } catch (_) {}
  event.waitUntil((async () => {
    if (self.navigator.setAppBadge && typeof data.badge === 'number') {
      try {
        await self.navigator.setAppBadge(data.badge);
      } catch (_) {}
    }
    await self.registration.showNotification(data.title || 'Class Notes', {
      body: data.body || '',
      icon: 'icons/Icon-192.png',
      badge: 'icons/badge-96.png',
      tag: data.id,
      data: { noteId: data.note_id },
    });
  })());
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const noteId = event.notification.data && event.notification.data.noteId;
  event.waitUntil((async () => {
    const windows = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
    const open = windows.find((w) => w.url.startsWith(self.registration.scope));
    if (open) {
      if (noteId) open.postMessage({ type: 'open-note', noteId });
      return open.focus();
    }
    const url = new URL(noteId ? '?note=' + encodeURIComponent(noteId) : './', self.registration.scope);
    return self.clients.openWindow(url.href);
  })());
});
