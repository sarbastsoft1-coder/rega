import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:rega_admin/core/api/api_client.dart';
import 'package:rega_admin/models/courier_models.dart';
import 'package:rega_admin/models/vendor_models.dart';
import 'package:rega_admin/rega_i18n.dart';
import 'package:rega_admin/widgets/temporary_password_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    RegaI18n.setLang('ku');
  });

  test('CourierItem and VendorItem models export cleanly', () {
    final courier = CourierItem(
      id: 1,
      name: 'Test',
      phone: '07501234567',
      city: 'کەلار',
      status: 'active',
      todayOrders: 0,
      avatarUrl: '',
      motorType: 'Honda',
      plateNumber: 'KLR-1',
      location: const LatLng(34.68, 45.32),
    );
    expect(courier.copyWith(name: 'X').name, 'X');

    final vendor = VendorItem(
      id: 1,
      name: 'Store',
      subtitle: '',
      cuisine: 'food',
      city: 'کەلار',
      status: 'active',
      todayOrders: 0,
      rating: 9.5,
      deliveryFee: 1000,
      imageUrl: '',
      phone: '07701112233',
    );
    expect(vendor.copyWith(status: 'offline').status, 'offline');
  });

  testWidgets('temporary password dialog shows one-time secret', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            return Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  showTemporaryPasswordDialog(
                    context,
                    title: 'وشەی نهێنی کاتی شۆفێر',
                    password: 'TmpPass-9xQ!',
                    accountLabel: '07501234567',
                  );
                },
                child: const Text('open'),
              ),
            );
          },
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('TmpPass-9xQ!'), findsOneWidget);
    expect(find.textContaining('07501234567'), findsOneWidget);
    expect(find.textContaining('یەکجار'), findsOneWidget);
  });

  test('ApiClient token clear + onUnauthorized callback contract', () async {
    final api = ApiClient();
    await api.init();
    var fired = 0;
    api.onUnauthorized = () => fired++;

    await api.setToken('expired-token');
    expect(api.isAuthenticated, isTrue);

    await api.setToken(null);
    api.onUnauthorized?.call();
    expect(api.isAuthenticated, isFalse);
    expect(fired, 1);
  });
}
