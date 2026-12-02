import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../driver_api_service.dart';
import '../firebase_options.dart';
import 'web_push_bridge.dart';

/// Payload shown on the 3s in-app banner / system tray.
class PushBannerPayload {
  const PushBannerPayload({
    required this.title,
    required this.body,
    this.data = const {},
  });

  final String title;
  final String body;
  final Map<String, dynamic> data;
}

/// See customer `push_notifications.dart`: a placeholder app id must never
/// reach the iOS Firebase SDK, or the process is killed on launch.
bool regaFirebaseConfigIsReal() {
  final id = DefaultFirebaseOptions.currentPlatform.appId;
  return id.isNotEmpty && !id.contains('000000000000');
}

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (!regaFirebaseConfigIsReal()) return;
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (_) {}
}

/// Delivery (motorcycle) push: FCM lock-screen + 3s foreground overlay.
class PushNotifications {
  PushNotifications._();
  static final PushNotifications instance = PushNotifications._();

  static const _androidChannelId = 'rega_driver_push';
  static const _androidChannelName = 'REGA Delivery Notifications';

  final FlutterLocalNotificationsPlugin _local = FlutterLocalNotificationsPlugin();
  final ValueNotifier<PushBannerPayload?> banner = ValueNotifier<PushBannerPayload?>(null);

  bool _ready = false;
  bool get isReady => _ready;
  bool _webSubscribed = false;
  bool get isWebSubscribed => _webSubscribed;

  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onOpenedSub;
  StreamSubscription<String>? _tokenRefreshSub;
  Timer? _bannerTimer;
  void Function(PushBannerPayload payload)? onNotificationOpened;
  void Function(PushBannerPayload payload)? onForegroundMessage;

  Future<void> init() async {
    if (_ready) return;
    if (kIsWeb) {
      WebPushBridge.setMessageListener((msg) {
        final type = msg['type']?.toString();
        final raw = msg['payload'] is Map
            ? Map<String, dynamic>.from(msg['payload'] as Map)
            : const <String, dynamic>{};
        final data = raw['data'] is Map
            ? Map<String, dynamic>.from(raw['data'] as Map)
            : const <String, dynamic>{};
        final payload = PushBannerPayload(
          title: (raw['title'] ?? data['title_ku'] ?? 'REGA Delivery').toString(),
          body: (raw['body'] ?? data['body_ku'] ?? '').toString(),
          data: data,
        );
        if (type == 'REGA_PUSH_RECEIVED') {
          showInAppBanner(payload);
          onForegroundMessage?.call(payload);
        } else if (type == 'REGA_PUSH_CLICKED') {
          onNotificationOpened?.call(payload);
        }
      });
      final existing = await WebPushBridge.getExistingSubscription();
      _webSubscribed = existing != null;
      _ready = true;
      return;
    }

    if (!regaFirebaseConfigIsReal()) {
      debugPrint('REGA driver push: Firebase disabled (placeholder config)');
      return;
    }

    try {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    } catch (e, st) {
      debugPrint('REGA driver push: Firebase init failed: $e\n$st');
      return;
    }

    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    await _local.initialize(
      const InitializationSettings(android: androidInit, iOS: iosInit),
      onDidReceiveNotificationResponse: (resp) {
        final payload = resp.payload;
        if (payload == null || payload.isEmpty) return;
        try {
          final map = jsonDecode(payload) as Map<String, dynamic>;
          onNotificationOpened?.call(
            PushBannerPayload(
              title: map['title']?.toString() ?? '',
              body: map['body']?.toString() ?? '',
              data: Map<String, dynamic>.from(map['data'] as Map? ?? {}),
            ),
          );
        } catch (_) {}
      },
    );

    final androidPlugin = _local.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        _androidChannelId,
        _androidChannelName,
        description: 'New assigned orders for REGA delivery drivers',
        importance: Importance.high,
      ),
    );

    final messaging = FirebaseMessaging.instance;
    await messaging.setForegroundNotificationPresentationOptions(
      alert: false,
      badge: true,
      sound: true,
    );

    _onMessageSub = FirebaseMessaging.onMessage.listen(_onForegroundMessage);
    _onOpenedSub = FirebaseMessaging.onMessageOpenedApp.listen(_onOpened);
    _tokenRefreshSub = messaging.onTokenRefresh.listen((token) {
      unawaited(DriverApiService.instance.updateFcmToken(token));
    });

    final initial = await messaging.getInitialMessage();
    if (initial != null) {
      _onOpened(initial);
    }

    _ready = true;
  }

  Future<bool> requestPermissionAndSync({bool promptUser = true}) async {
    if (!_ready) await init();
    if (!_ready) return false;
    if (kIsWeb) {
      try {
        final existing = await WebPushBridge.getExistingSubscription();
        if (existing != null) {
          final ok = await DriverApiService.instance.subscribeWebPush(existing);
          _webSubscribed = ok;
          return ok;
        }
        if (!WebPushBridge.isSupported) return false;
        if (!promptUser && WebPushBridge.permission != 'granted') return false;
        final vapid = await DriverApiService.instance.getWebPushVapidKey();
        if (vapid == null || vapid.isEmpty) return false;
        final res = await WebPushBridge.subscribe(vapid, promptUser: promptUser);
        if (res.ok && res.subscription != null) {
          final ok = await DriverApiService.instance.subscribeWebPush(res.subscription!);
          _webSubscribed = ok;
          return ok;
        }
        return false;
      } catch (e) {
        debugPrint('REGA driver web push failed: $e');
        return false;
      }
    }

    try {
      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      final granted = settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
      if (granted) {
        await syncTokenToBackend();
      }
      return granted;
    } catch (e) {
      debugPrint('REGA driver push: permission request failed: $e');
      return false;
    }
  }

  Future<void> syncTokenToBackend() async {
    if (!_ready) return;
    if (kIsWeb) {
      await requestPermissionAndSync(promptUser: false);
      return;
    }
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        await DriverApiService.instance.updateFcmToken(token);
      }
    } catch (e) {
      debugPrint('REGA driver push: token sync failed: $e');
    }
  }

  void _onForegroundMessage(RemoteMessage message) {
    final payload = _payloadFrom(message);
    showInAppBanner(payload);
    unawaited(showSystemNotification(payload));
    onForegroundMessage?.call(payload);
  }

  void _onOpened(RemoteMessage message) {
    onNotificationOpened?.call(_payloadFrom(message));
  }

  PushBannerPayload _payloadFrom(RemoteMessage message) {
    final n = message.notification;
    final data = Map<String, dynamic>.from(message.data);
    final title = (n?.title ?? data['title'] ?? data['title_ku'] ?? 'REGA Delivery').toString();
    final body = (n?.body ?? data['body'] ?? data['body_ku'] ?? '').toString();
    return PushBannerPayload(title: title, body: body, data: data);
  }

  void showInAppBanner(PushBannerPayload payload) {
    _bannerTimer?.cancel();
    banner.value = payload;
    unawaited(HapticFeedback.heavyImpact());
    _bannerTimer = Timer(const Duration(seconds: 3), () {
      if (banner.value == payload) {
        banner.value = null;
      }
    });
  }

  void dismissBanner() {
    _bannerTimer?.cancel();
    banner.value = null;
  }

  Future<void> showSystemNotification(PushBannerPayload payload) async {
    final id = DateTime.now().millisecondsSinceEpoch.remainder(100000);
    await _local.show(
      id,
      payload.title,
      payload.body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _androidChannelId,
          _androidChannelName,
          channelDescription: 'New assigned orders for REGA delivery drivers',
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
          playSound: true,
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
      payload: jsonEncode({
        'title': payload.title,
        'body': payload.body,
        'data': payload.data,
      }),
    );
  }

  void dispose() {
    _bannerTimer?.cancel();
    _onMessageSub?.cancel();
    _onOpenedSub?.cancel();
    _tokenRefreshSub?.cancel();
  }
}

/// Top-of-screen 3s banner host. Place inside [MaterialApp.builder].
class PushBannerHost extends StatelessWidget {
  const PushBannerHost({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        ValueListenableBuilder<PushBannerPayload?>(
          valueListenable: PushNotifications.instance.banner,
          builder: (context, payload, _) {
            if (payload == null) return const SizedBox.shrink();
            final top = MediaQuery.paddingOf(context).top;
            return Positioned(
              top: top + 8,
              left: 12,
              right: 12,
              child: Material(
                color: Colors.transparent,
                child: GestureDetector(
                  onTap: () {
                    PushNotifications.instance.dismissBanner();
                    PushNotifications.instance.onNotificationOpened?.call(payload);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F172A).withOpacity(0.94),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.25),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      textDirection: TextDirection.rtl,
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: const Color(0xFF00E676),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(Icons.two_wheeler_rounded,
                              color: Colors.black, size: 20),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            textDirection: TextDirection.rtl,
                            children: [
                              Text(
                                payload.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textDirection: TextDirection.rtl,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                  fontFamily: 'NotoKufiArabic',
                                ),
                              ),
                              if (payload.body.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  payload.body,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  textDirection: TextDirection.rtl,
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.88),
                                    fontSize: 12.5,
                                    fontFamily: 'NotoKufiArabic',
                                    height: 1.25,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
