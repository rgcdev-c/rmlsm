// Push-only service worker. Nothing is cached on purpose: the app always needs
// the network, and caching the Flutter bundle would serve students a stale build.

// Chrome only offers to install a PWA whose worker handles `fetch`. This worker
// has nothing to cache, so every request goes to the network untouched.
self.addEventListener('fetch', () => {});

self.addEventListener('push', (event) => {
  let data = {};
  try {
    data = event.data ? event.data.json() : {};
  } catch (_) {
    data = {};
  }
  event.waitUntil(
    self.registration.showNotification(data.title || 'CCS LMS', {
      body: data.body || '',
      icon: 'icons/Icon-192.png',
      badge: 'icons/Icon-192.png',
      data: { url: data.url || './' },
    }),
  );
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  event.waitUntil(
    (async () => {
      const url = (event.notification.data && event.notification.data.url) || './';
      const windows = await clients.matchAll({ type: 'window', includeUncontrolled: true });
      for (const win of windows) {
        if ('focus' in win) {
          await win.focus();
          return;
        }
      }
      await clients.openWindow(url);
    })(),
  );
});
