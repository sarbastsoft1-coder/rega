import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../firebase_options.dart';
import '../api/api_client.dart';
import 'web_push_bridge.dart';

class AdminPushBannerPayload {
  const AdminPushBannerPayload({
    required this.title,
    required this.body,
    this.data = const {},
  });

  final String title;
  final String body;
  final Map<String, dynamic> data;
}

@pragma('vm:entry-point')
Future<void> adminFirebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (_) {}
}

/// Admin ops push: FCM on mobile + web-push bridge on PWA.
class AdminPushNotifications {
  AdminPushNotifications._();
  static final AdminPushNotifications instance = AdminPushNotifications._();

  static const _androidChannelId = 'rega_admin_push';
  static const _androidChannelName = 'REGA Admin Notifications';

  final FlutterLocalNotificationsPlugin _local = FlutterLocalNotificationsPlugin();
  final ValueNotifier<AdminPushBannerPayload?> banner =
      ValueNotifier<AdminPushBannerPayload?>(null);

  ApiClient? _api;
  bool _ready = false;
  bool get isReady => _ready;

  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onOpenedSub;
  StreamSubscription<String>? _tokenRefreshSub;
  Timer? _bannerTimer;

  void Function(AdminPushBannerPayload payload)? onNotificationOpened;

  void bindApi(ApiClient api) => _api = api;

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
        final payload = AdminPushBannerPayload(
          title: (raw['title'] ?? data['title_ku'] ?? 'REGA Admin').toString(),
          body: (raw['body'] ?? data['body_ku'] ?? '').toString(),
          data: data,
        );
        if (type == 'REGA_PUSH_RECEIVED') {
          showInAppBanner(payload);
        } else if (type == 'REGA_PUSH_CLICKED') {
          onNotificationOpened?.call(payload);
        }
      });
      _ready = true;
      return;
    }

    try {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    } catch (e, st) {
      debugPrint('REGA admin push: Firebase init failed: $e\n$st');
      return;
    }

    FirebaseMessaging.onBackgroundMessage(adminFirebaseMessagingBackgroundHandler);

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
            AdminPushBannerPayload(
              title: map['title']?.toString() ?? '',
              body: map['body']?.toString() ?? '',
              data: Map<String, dynamic>.from(map['data'] as Map? ?? {}),
            ),
          );
        } catch (_) {}
      },
    );

    final androidPlugin =
        _local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        _androidChannelId,
        _androidChannelName,
        description: 'Ops alerts for REGA admin console',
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
      final api = _api;
      if (api != null) unawaited(api.updateFcmToken(token));
    });

    final initial = await messaging.getInitialMessage();
    if (initial != null) _onOpened(initial);

    _ready = true;
  }

  Future<bool> requestPermissionAndSync({bool promptUser = true}) async {
    if (!_ready) await init();
    if (!_ready) return false;

    if (kIsWeb) {
      final api = _api;
      if (api == null || !api.isAuthenticated) return false;
      try {
        final existing = await WebPushBridge.getExistingSubscription();
        if (existing != null) {
          await api.subscribeWebPush(existing, app: 'admin');
          return true;
        }
        if (!WebPushBridge.isSupported) return false;
        if (!promptUser && WebPushBridge.permission != 'granted') return false;
        final vapid = await api.getWebPushVapidKey();
        if (vapid == null || vapid.isEmpty) return false;
        final res = await WebPushBridge.subscribe(vapid, promptUser: promptUser);
        if (res.ok && res.subscription != null) {
          await api.subscribeWebPush(res.subscription!, app: 'admin');
          return true;
        }
        return false;
      } catch (e) {
        debugPrint('REGA admin web push failed: $e');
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
      if (granted) await syncTokenToBackend();
      return granted;
    } catch (e) {
      debugPrint('REGA admin push: permission failed: $e');
      return false;
    }
  }

  Future<void> syncTokenToBackend() async {
    if (!_ready || _api == null) return;
    if (kIsWeb) {
      await requestPermissionAndSync(promptUser: false);
      return;
    }
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        await _api!.updateFcmToken(token);
      }
    } catch (e) {
      debugPrint('REGA admin push: token sync failed: $e');
    }
  }

  void _onForegroundMessage(RemoteMessage message) {
    final payload = _payloadFrom(message);
    showInAppBanner(payload);
    unawaited(showSystemNotification(payload));
  }

  void _onOpened(RemoteMessage message) {
    onNotificationOpened?.call(_payloadFrom(message));
  }

  AdminPushBannerPayload _payloadFrom(RemoteMessage message) {
    final n = message.notification;
    final data = Map<String, dynamic>.from(message.data);
    return AdminPushBannerPayload(
      title: (n?.title ?? data['title'] ?? data['title_ku'] ?? 'REGA Admin').toString(),
      body: (n?.body ?? data['body'] ?? data['body_ku'] ?? '').toString(),
      data: data,
    );
  }

  void showInAppBanner(AdminPushBannerPayload payload) {
    _bannerTimer?.cancel();
    banner.value = payload;
    unawaited(HapticFeedback.mediumImpact());
    _bannerTimer = Timer(const Duration(seconds: 3), () {
      if (banner.value == payload) banner.value = null;
    });
  }

  void dismissBanner() {
    _bannerTimer?.cancel();
    banner.value = null;
  }

  Future<void> showSystemNotification(AdminPushBannerPayload payload) async {
    final id = DateTime.now().millisecondsSinceEpoch.remainder(100000);
    await _local.show(
      id,
      payload.title,
      payload.body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _androidChannelId,
          _androidChannelName,
          channelDescription: 'Ops alerts for REGA admin console',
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

class AdminPushBannerHost extends StatelessWidget {
  const AdminPushBannerHost({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        ValueListenableBuilder<AdminPushBannerPayload?>(
          valueListenable: AdminPushNotifications.instance.banner,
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
                    AdminPushNotifications.instance.dismissBanner();
                    AdminPushNotifications.instance.onNotificationOpened?.call(payload);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF113E2E).withValues(alpha: 0.96),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.22),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: const Color(0xFF34D399),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(Icons.admin_panel_settings_rounded,
                              color: Color(0xFF064E3B), size: 20),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                payload.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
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
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.9),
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
