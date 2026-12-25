import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paisapal/app/app.dart';
import 'package:paisapal/core/widgets/app_tab_bar.dart';
import 'package:paisapal/data/database.dart';

import '../fakes.dart';

Future<AppDatabase> pumpApp(
  WidgetTester tester, {
  double textScale = 1.0,
  String start = '/home',
}) async {
  // The phone size the designs use: 390 x 844 dp.
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  final db = memoryDatabase();
  await tester.pumpWidget(
    ProviderScope(
      overrides: testOverrides(db: db, start: start),
      child: const PaisaPalApp(),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    await db.close();
  });
  return db;
}

Finder tab(String label) =>
    find.descendant(of: find.byType(AppTabBar), matching: find.text(label));

void main() {
  testWidgets('starts on Home', (tester) async {
    await pumpApp(tester);
    expect(find.text('Spent this month'), findsOneWidget);
  });

  testWidgets('shows four tabs and each opens its screen', (tester) async {
    await pumpApp(tester);

    for (final label in ['Home', 'Sort', 'Budgets', 'Split']) {
      expect(tab(label), findsOneWidget);
    }

    const screens = {
      'Sort': 'Test a message',
      'Budgets': 'Set budget',
      // Signed out, the Split tab is the sign-in screen.
      'Split': 'Split bills with friends',
      'Home': 'Spent this month',
    };
    for (final MapEntry(key: label, value: body) in screens.entries) {
      await tester.tap(tab(label));
      await tester.pumpAndSettle();
      expect(find.text(body), findsOneWidget, reason: '$label tab');
    }
  });

  testWidgets('back on another tab goes to Home', (tester) async {
    await pumpApp(tester);
    await tester.tap(tab('Budgets'));
    await tester.pumpAndSettle();
    expect(find.text('Set budget'), findsOneWidget);

    // The Android back button.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Spent this month'), findsOneWidget);
  });

  testWidgets('Settings shows About with the version', (tester) async {
    await pumpApp(tester, start: '/settings');
    await tester.scrollUntilVisible(
      find.text('Version 1.0.0 (build 1)'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('About'), findsOneWidget);
    expect(find.text('PaisaPal'), findsOneWidget);
  });

  testWidgets('tabs survive 1.3x text without overflow', (tester) async {
    await pumpApp(tester, textScale: 1.3);
    for (final label in ['Home', 'Sort', 'Budgets', 'Split']) {
      await tester.tap(tab(label));
      await tester.pumpAndSettle();
    }
    // A RenderFlex overflow is reported as an exception.
    expect(tester.takeException(), isNull);
  });

  testWidgets('tab buttons are at least 48 dp tall', (tester) async {
    await pumpApp(tester);
    final bar = tester.getSize(find.byType(AppTabBar));
    // 8 top + 16 bottom padding around a 48 dp button.
    expect(bar.height, greaterThanOrEqualTo(48 + 8 + 16));
  });
}
