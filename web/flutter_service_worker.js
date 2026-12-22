// Self-destructing kill-switch service worker.
// Replaces any previously registered Flutter service worker in existing user
// browsers: immediately skips waiting, deletes all stale caches, unregisters
// itself, and reloads open tabs onto the fresh network bundle.
self.addEventListener('install', function () {
  self.skipWaiting();
});

self.addEventListener('activate', function (event) {
  event.waitUntil(
    caches
      .keys()
      .then(function (keys) {
        return Promise.all(
          keys.map(function (key) {
            return caches.delete(key);
          }),
        );
      })
      .then(function () {
        return self.registration.unregister();
      })
      .then(function () {
        return self.clients.matchAll({ type: 'window', includeUncontrolled: true });
      })
      .then(function (clients) {
        clients.forEach(function (client) {
          client.navigate(client.url);
        });
      }),
  );
});
