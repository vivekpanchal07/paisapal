import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paisapal/app/app.dart';
import 'package:paisapal/app/providers.dart';
import 'package:paisapal/platform/platform_bridge.dart';

import '../fakes.dart';

class _Bridge extends PlatformBridge {
  bool started = false;
  bool allowed = false;
  List<SeenNotification> seen = [];

  @override
  Future<PhoneInfo> info() async => const PhoneInfo(
    sdkInt: 35,
    manufacturer: 'google',
    hasAutoStartScreen: false,
    debuggable: false,
  );
  @override
  Future<void> startNotificationTest() async => started = true;
  @override
  Future<bool> notificationAccess() async => allowed;
  @override
  Future<List<SeenNotification>> testNotifications() async => seen;
  @override
  Future<void> clearTestNotifications() async => seen = [];
}

void main() {
  late _Bridge bridge;
  setUp(() => bridge = _Bridge());

  Future<void> open(WidgetTester tester, {required bool on}) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = memoryDatabase();
    addTearDown(db.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...testOverrides(db: db, start: '/sort/test'),
          platformBridgeProvider.overrideWithValue(bridge),
          notificationTestProvider.overrideWithValue(on),
        ],
        child: const PaisaPalApp(),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() => tester.pumpWidget(const SizedBox()));
  }

  testWidgets('a normal build has no notification test', (tester) async {
    await open(tester, on: false);
    expect(find.text('Test a message'), findsOneWidget);
    expect(find.text('Notification test'), findsNothing);
    expect(bridge.started, isFalse);
  });

  testWidgets('asks for access, then shows what was read', (tester) async {
    await open(tester, on: true);
    await tester.tap(find.text('Notification test'));
    await tester.pumpAndSettle();
    expect(bridge.started, isTrue);
    expect(find.text('Open Notification access'), findsOneWidget);

    bridge
      ..allowed = true
      ..seen = [
        SeenNotification(
          appName: 'My Bank',
          appId: 'com.example.bank',
          title: 'Payment done',
          text: 'Rs 450.00 debited from A/c XX4821 to SWIGGY via UPI.',
          at: fakeNow,
        ),
      ];
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pumpAndSettle();
    expect(find.text('Open Notification access'), findsNothing);
    expect(find.textContaining('My Bank, today'), findsOneWidget);
    expect(find.textContaining('paid ₹450, Swiggy'), findsOneWidget);

    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Listening.'), findsOneWidget);
  });
}
