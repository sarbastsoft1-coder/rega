/* Drop the old Flutter cache (it still served Carto tiles) and load the network copy. */
self.addEventListener('install', function (event) {
  self.skipWaiting();
});

self.addEventListener('activate', function (event) {
  event.waitUntil((async function () {
    var keys = await caches.keys();
    await Promise.all(keys.map(function (key) { return caches.delete(key); }));
    var windows = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
    await Promise.all(windows.map(function (client) {
      try {
        var url = new URL(client.url);
        if (url.searchParams.get('mapfix') === '1') return Promise.resolve();
        url.searchParams.set('mapfix', '1');
        return client.navigate(url.href);
      } catch (e) {
        return Promise.resolve();
      }
    }));
    await self.registration.unregister();
  })());
});

self.addEventListener('fetch', function (event) {
  event.respondWith(fetch(event.request));
});
