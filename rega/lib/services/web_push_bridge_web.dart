import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

@JS('regaWebPush')
external JSObject? get _regaWebPush;

@JS('onRegaPushMessage')
external set _onRegaPushMessage(JSFunction? fn);

class WebPushBridge {
  static bool get isSupported {
    try {
      final api = _regaWebPush;
      if (api == null) return false;
      final res = api.callMethod<JSBoolean>('isSupported'.toJS);
      return res.toDart;
    } catch (_) {
      return false;
    }
  }

  static String get permission {
    try {
      final api = _regaWebPush;
      if (api == null) return 'unsupported';
      final res = api.callMethod<JSString>('permission'.toJS);
      return res.toDart;
    } catch (_) {
      return 'unsupported';
    }
  }

  static Future<Map<String, dynamic>?> getExistingSubscription() async {
    try {
      final api = _regaWebPush;
      if (api == null) return null;
      final promise = api.callMethod<JSPromise<JSString>>('getExistingJson'.toJS);
      final raw = (await promise.toDart).toDart;
      if (raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }

  static Future<({bool ok, Map<String, dynamic>? subscription, String? reason})>
      subscribe(String vapidPublicKey, {bool promptUser = true}) async {
    try {
      final api = _regaWebPush;
      if (api == null) {
        return (ok: false, subscription: null, reason: 'unsupported');
      }
      final promise = api.callMethod<JSPromise<JSString>>(
        'subscribeJson'.toJS,
        vapidPublicKey.toJS,
        promptUser.toJS,
      );
      final raw = (await promise.toDart).toDart;
      if (raw.isEmpty) {
        return (ok: false, subscription: null, reason: 'empty');
      }
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final ok = map['ok'] == true;
      final sub = map['subscription'] is Map
          ? Map<String, dynamic>.from(map['subscription'] as Map)
          : null;
      return (
        ok: ok && sub != null,
        subscription: sub,
        reason: map['reason']?.toString(),
      );
    } catch (e) {
      return (ok: false, subscription: null, reason: e.toString());
    }
  }

  static Future<String?> unsubscribe() async {
    try {
      final api = _regaWebPush;
      if (api == null) return null;
      final promise = api.callMethod<JSPromise<JSString>>('unsubscribeJson'.toJS);
      final endpoint = (await promise.toDart).toDart;
      return endpoint.isEmpty ? null : endpoint;
    } catch (_) {
      return null;
    }
  }

  static void setMessageListener(void Function(Map<String, dynamic> msg)? cb) {
    try {
      if (cb == null) {
        _onRegaPushMessage = null;
        return;
      }
      _onRegaPushMessage = ((JSString jsonStr) {
        try {
          final raw = jsonStr.toDart;
          if (raw.isEmpty) return;
          final map = jsonDecode(raw);
          if (map is Map) {
            cb(Map<String, dynamic>.from(map));
          }
        } catch (_) {}
      }).toJS;
    } catch (_) {}
  }
}
