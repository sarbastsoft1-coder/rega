/* REGA Browser Web Push Helper (works across Chrome, Safari iOS 16.4+ PWA, Edge, Firefox) */
(function () {
  function urlBase64ToUint8Array(base64String) {
    var padding = '='.repeat((4 - (base64String.length % 4)) % 4);
    var base64 = (base64String + padding).replace(/-/g, '+').replace(/_/g, '/');
    var rawData = window.atob(base64);
    var outputArray = new Uint8Array(rawData.length);
    for (var i = 0; i < rawData.length; ++i) {
      outputArray[i] = rawData.charCodeAt(i);
    }
    return outputArray;
  }

  async function ensureSw() {
    if (!('serviceWorker' in navigator)) return null;
    var reg = await navigator.serviceWorker.register('/rega_push_sw.js', { scope: '/' });
    await navigator.serviceWorker.ready;
    return reg;
  }

  window.regaWebPush = {
    isSupported: function () {
      return (
        typeof window !== 'undefined' &&
        'serviceWorker' in navigator &&
        'PushManager' in window &&
        'Notification' in window
      );
    },
    permission: function () {
      if (!('Notification' in window)) return 'unsupported';
      return Notification.permission || 'default';
    },
    getExistingJson: async function () {
      try {
        if (!this.isSupported()) return '';
        var reg = await ensureSw();
        if (!reg || !reg.pushManager) return '';
        var sub = await reg.pushManager.getSubscription();
        if (!sub) return '';
        return JSON.stringify(sub.toJSON());
      } catch (e) {
        return '';
      }
    },
    subscribeJson: async function (vapidPublicKey, promptUser) {
      try {
        if (!this.isSupported()) {
          return JSON.stringify({ ok: false, reason: 'unsupported' });
        }
        var perm = Notification.permission;
        if (perm === 'default' && promptUser) {
          perm = await Notification.requestPermission();
        }
        if (perm !== 'granted') {
          return JSON.stringify({ ok: false, reason: perm || 'denied' });
        }
        var reg = await ensureSw();
        if (!reg || !reg.pushManager) {
          return JSON.stringify({ ok: false, reason: 'sw_failed' });
        }
        var existing = await reg.pushManager.getSubscription();
        if (existing) {
          try {
            var existingJson = existing.toJSON();
            if (existingJson && existingJson.endpoint && existingJson.keys && existingJson.keys.p256dh) {
              return JSON.stringify({ ok: true, subscription: existingJson });
            }
          } catch (_) {}
        }
        var sub = await reg.pushManager.subscribe({
          userVisibleOnly: true,
          applicationServerKey: urlBase64ToUint8Array(vapidPublicKey),
        });
        return JSON.stringify({ ok: true, subscription: sub.toJSON() });
      } catch (e) {
        return JSON.stringify({ ok: false, reason: String(e && e.message ? e.message : e) });
      }
    },
    unsubscribeJson: async function () {
      try {
        if (!('serviceWorker' in navigator)) return '';
        var reg = await navigator.serviceWorker.getRegistration('/');
        if (!reg || !reg.pushManager) return '';
        var sub = await reg.pushManager.getSubscription();
        if (!sub) return '';
        var endpoint = sub.endpoint || '';
        await sub.unsubscribe();
        return endpoint;
      } catch (_) {
        return '';
      }
    },
  };

  if ('serviceWorker' in navigator) {
    navigator.serviceWorker.addEventListener('message', function (event) {
      var data = event && event.data;
      if (!data || !data.type) return;
      if (typeof window.onRegaPushMessage === 'function') {
        try {
          window.onRegaPushMessage(JSON.stringify(data));
        } catch (_) {}
      }
    });
    // Pre-register push service worker quietly on page load so it stays active when closed.
    window.addEventListener('load', function () {
      ensureSw().catch(function () {});
    });
  }
})();
