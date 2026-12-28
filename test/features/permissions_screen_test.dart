import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paisapal/app/app.dart';
import 'package:paisapal/app/providers.dart';
import 'package:paisapal/platform/permissions.dart';
import 'package:paisapal/platform/platform_bridge.dart';
import 'package:permission_handler/permission_handler.dart';

import '../fakes.dart';

void main() {
  Future<void> pumpSetup(
    WidgetTester tester,
    PermissionState state, {
    PhoneInfo phone = fakePhone,
    double textScale = 1.0,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final db = memoryDatabase();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...testOverrides(
            db: db,
            start: '/setup',
            phone: phone,
            phoneAnswers: false,
          ),
          permissionStateProvider.overrideWith((ref) async => state),
        ],
        child: const PaisaPalApp(),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await db.close();
    });
  }

  const denied = PermissionState(
    sms: PermissionStatus.denied,
    notifications: PermissionStatus.denied,
  );

  Future<void> scrollTo(WidgetTester tester, Finder finder) =>
      tester.scrollUntilVisible(
        finder,
        200,
        scrollable: find.byType(Scrollable).first,
      );

  testWidgets('says what each permission is for, in words', (tester) async {
    await pumpSetup(tester, denied);
    expect(find.text('Read bank messages'), findsOneWidget);
    expect(find.textContaining('never uploaded'), findsOneWidget);
    expect(find.text('Not allowed'), findsNWidgets(2));
    await scrollTo(tester, find.text('Allow'));
    expect(find.text('Allow'), findsOneWidget);
  });

  testWidgets('shows restricted-settings help when SMS is blocked', (
    tester,
  ) async {
    await pumpSetup(
      tester,
      const PermissionState(
        sms: PermissionStatus.permanentlyDenied,
        notifications: PermissionStatus.granted,
      ),
    );
    expect(find.textContaining('Allow restricted settings'), findsOneWidget);
    expect(find.text('Open PaisaPal settings'), findsOneWidget);
  });

  testWidgets('auto-start card on Xiaomi and similar', (tester) async {
    await pumpSetup(tester, denied);
    await scrollTo(tester, find.text('Phone settings'));
    expect(find.text('Phone settings'), findsOneWidget);
  });

  testWidgets('no auto-start card on other phones', (tester) async {
    await pumpSetup(
      tester,
      denied,
      phone: const PhoneInfo(
        sdkInt: 35,
        manufacturer: 'google',
        hasAutoStartScreen: false,
        debuggable: false,
      ),
    );
    // Scroll to the bottom; the card would sit just above the Allow button.
    await scrollTo(tester, find.text('Allow'));
    expect(find.text('Phone settings'), findsNothing);
  });

  testWidgets('Continue when everything is allowed', (tester) async {
    await pumpSetup(
      tester,
      const PermissionState(
        sms: PermissionStatus.granted,
        notifications: PermissionStatus.granted,
      ),
    );
    expect(find.text('Allowed'), findsNWidgets(2));
    await scrollTo(tester, find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Spent this month'), findsOneWidget);
  });

  testWidgets('survives 1.3x text', (tester) async {
    await pumpSetup(
      tester,
      const PermissionState(
        sms: PermissionStatus.permanentlyDenied,
        notifications: PermissionStatus.denied,
      ),
      textScale: 1.3,
    );
    expect(tester.takeException(), isNull);
  });
}
