class WebPushBridge {
  static bool get isSupported => false;

  static String get permission => 'unsupported';

  static Future<Map<String, dynamic>?> getExistingSubscription() async => null;

  static Future<({bool ok, Map<String, dynamic>? subscription, String? reason})>
      subscribe(String vapidPublicKey, {bool promptUser = true}) async {
    return (ok: false, subscription: null, reason: 'unsupported');
  }

  static Future<String?> unsubscribe() async => null;

  static void setMessageListener(void Function(Map<String, dynamic> msg)? cb) {}
}
