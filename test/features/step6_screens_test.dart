import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paisapal/app/app.dart';
import 'package:paisapal/core/money.dart';
import 'package:paisapal/data/database.dart';
import 'package:paisapal/data/drift_repositories.dart';

import '../fakes.dart';

// Live queries are never awaited here (they hang under the test clock).
void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  Future<void> open(
    WidgetTester tester,
    String route, {
    FakeLockBridge? bridge,
    FakeLockStore? store,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: testOverrides(
          db: db,
          start: route,
          lockBridge: bridge,
          lockStore: store,
        ),
        child: const PaisaPalApp(),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() => tester.pumpWidget(const SizedBox()));
  }

  Future<void> spend(String what, String category, int paise) async {
    final id = (await DriftCategoryRepository(
      db,
    ).active()).firstWhere((c) => c.name == category).id;
    await DriftTransactionRepository(db).addCashExpense(
      amount: Money(paise),
      categoryId: id,
      whatFor: what,
      occurredAt: fakeNow,
    );
  }

  testWidgets('Reports opens from Budgets and shows the month by category', (
    tester,
  ) async {
    await spend('Chai', 'Food', 30000);
    await spend('Auto', 'Travel', 10000);
    await open(tester, '/budgets');
    await tester.tap(find.text('Reports'));
    await tester.pumpAndSettle();

    expect(find.text('December 2026'), findsOneWidget);
    // The total, and the December bar.
    expect(find.text('₹400'), findsNWidgets(2));
    expect(find.text('Food'), findsOneWidget);
    expect(find.text('75%'), findsOneWidget);
    expect(find.text('Last 6 months'), findsOneWidget);

    await tester.tap(find.text('Food'));
    await tester.pumpAndSettle();
    expect(find.text('Food · December 2026'), findsOneWidget);
    expect(find.text('Chai'), findsOneWidget);
    expect(find.text('1 payment · 75% of the month'), findsOneWidget);
  });

  testWidgets('Reports goes back a month, and not past this one', (
    tester,
  ) async {
    await open(tester, '/budgets/reports');
    final next = find.byTooltip('Next month');
    expect(
      tester
          .widget<IconButton>(
            find.ancestor(of: next, matching: find.byType(IconButton)).first,
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(find.text('November 2026'), findsOneWidget);
    expect(find.text('Nothing spent this month.'), findsOneWidget);
  });

  testWidgets('with the lock on, nothing shows until the phone says yes', (
    tester,
  ) async {
    final bridge = FakeLockBridge()..answer = false;
    await open(tester, '/home', bridge: bridge, store: FakeLockStore(true));
    expect(find.text('PaisaPal is locked'), findsOneWidget);
    expect(bridge.asked, 1);

    bridge.answer = true;
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(find.text('PaisaPal is locked'), findsNothing);
    expect(find.text('Spent this month'), findsOneWidget);
  });

  testWidgets('with the lock off, the app opens straight away', (tester) async {
    final bridge = FakeLockBridge();
    await open(tester, '/home', bridge: bridge);
    expect(find.text('PaisaPal is locked'), findsNothing);
    expect(bridge.asked, 0);
  });

  testWidgets('turning the lock on asks the phone first', (tester) async {
    final bridge = FakeLockBridge()..hasScreenLock = false;
    final store = FakeLockStore();
    await open(tester, '/settings', bridge: bridge, store: store);
    await tester.scrollUntilVisible(
      find.text('App lock'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('App lock'));
    await tester.pumpAndSettle();
    // No screen lock on the phone: it stays off and says why.
    expect(store.on, isFalse);
    expect(find.textContaining('Set a screen lock'), findsOneWidget);

    bridge.hasScreenLock = true;
    await tester.tap(find.text('App lock'));
    await tester.pumpAndSettle();
    expect(store.on, isTrue);
    expect(bridge.asked, 1);
  });

  testWidgets('Export to Excel offers months and says what is in the file', (
    tester,
  ) async {
    await open(tester, '/settings');
    await tester.scrollUntilVisible(
      find.text('Export to Excel'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export to Excel'));
    await tester.pumpAndSettle();
    expect(find.text('Which payments?'), findsOneWidget);
    expect(find.text('This year'), findsOneWidget);
    expect(
      find.textContaining('Bank messages are never put in it.'),
      findsOneWidget,
    );
    expect(find.text('Make file and share'), findsOneWidget);
  });
}
