/* REGA Background Web Push Service Worker (Admin, Delivery, Vendor, Customer) */
self.addEventListener('install', function (event) {
  self.skipWaiting();
});

self.addEventListener('activate', function (event) {
  event.waitUntil(self.clients.claim());
});

self.addEventListener('push', function (event) {
  let payload = {
    title: 'REGA',
    body: 'ئاگادارکردنەوەی نوێ گەیشت',
    icon: '/icons/Icon-192.png',
    badge: '/icons/Icon-192.png',
    tag: 'rega-alert',
    url: '/',
    data: {},
  };

  if (event.data) {
    try {
      const parsed = event.data.json();
      payload = Object.assign({}, payload, parsed || {});
    } catch (_) {
      try {
        payload.body = event.data.text() || payload.body;
      } catch (__) {}
    }
  }

  const options = {
    body: payload.body || '',
    icon: payload.icon || '/icons/Icon-192.png',
    badge: payload.badge || '/icons/Icon-192.png',
    tag: payload.tag || ('rega-' + Date.now()),
    renotify: true,
    vibrate: [220, 100, 220, 100, 320],
    dir: 'rtl',
    lang: 'ku',
    data: {
      url: payload.url || (payload.data && payload.data.route) || '/',
      raw: payload,
    },
  };

  event.waitUntil(
    Promise.all([
      self.registration.showNotification(payload.title || 'REGA', options),
      self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then(function (clientList) {
        for (const client of clientList) {
          try {
            client.postMessage({ type: 'REGA_PUSH_RECEIVED', payload: payload });
          } catch (_) {}
        }
      }),
    ])
  );
});

self.addEventListener('notificationclick', function (event) {
  event.notification.close();
  const notifData = (event.notification && event.notification.data) || {};
  const targetPath = notifData.url || '/';
  const targetUrl = new URL(targetPath, self.location.origin).href;

  event.waitUntil(
    self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then(function (clientList) {
      for (const client of clientList) {
        if (client.url && client.url.indexOf(self.location.origin) === 0 && 'focus' in client) {
          try {
            client.postMessage({
              type: 'REGA_PUSH_CLICKED',
              url: targetPath,
              payload: notifData.raw || {},
            });
          } catch (_) {}
          return client.focus();
        }
      }
      if (self.clients.openWindow) {
        return self.clients.openWindow(targetUrl);
      }
    })
  );
});
