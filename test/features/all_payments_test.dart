import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paisapal/app/app.dart';
import 'package:paisapal/core/money.dart';
import 'package:paisapal/data/database.dart';
import 'package:paisapal/data/drift_repositories.dart';
import 'package:paisapal/domain/models.dart';

import '../cash.dart';
import '../fakes.dart';

/// Designs 44 and 45.
void main() {
  late AppDatabase db;
  late String bank;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  Future<String> category(String name) async => (await DriftCategoryRepository(
    db,
  ).active()).firstWhere((c) => c.name == name).id;

  Future<void> add(
    int rupees,
    String what,
    String categoryName,
    DateTime at,
  ) async => addCashExpense(
    db,
    amount: Money.rupees(rupees),
    categoryId: await category(categoryName),
    whatFor: what,
    occurredAt: at,
  );

  Future<void> seed() async {
    bank = (await DriftAccountRepository(
      db,
    ).add(name: 'HDFC salary', type: AccountType.bank)).saved!.id;
    await add(200, 'Metro card', 'Travel', fakeNow);
    await add(640, 'Fresh Basket', 'Groceries', DateTime(2026, 12, 22, 18));
    await add(90, 'Old chai', 'Food', DateTime(2026, 11, 10, 9));
    await DriftTransactionRepository(db, clock: () => fakeNow).addPayment(
      type: TransactionType.transfer,
      amount: Money.rupees(2000),
      accountId: bank,
      toAccountId: await accountId(db),
      occurredAt: DateTime(2026, 12, 19, 12),
    );
  }

  Future<void> open(
    WidgetTester tester,
    String route, {
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: testOverrides(db: db, start: route),
        child: const PaisaPalApp(),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() => tester.pumpWidget(const SizedBox()));
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  Finder rich(String text) => find.text(text, findRichText: true);

  testWidgets('Home shows five and opens all of them, by day', (tester) async {
    await seed();
    await add(10, 'Pen', 'Shopping', DateTime(2026, 12, 21, 9));
    await add(20, 'Paper', 'Shopping', DateTime(2026, 12, 20, 9));
    await open(tester, '/home');
    expect(find.text('Metro card'), findsOneWidget);
    expect(find.text('Old chai'), findsNothing);
    await tap(tester, 'See all payments');

    expect(find.text('6 payments'), findsOneWidget);
    // 200 + 640 + 10 + 20 + 90; the transfer is not spending.
    expect(rich('Your spending ₹960'), findsOneWidget);
    expect(find.text('Today, 23 December'), findsOneWidget);
    expect(find.text('Yesterday'), findsOneWidget);
    expect(find.text('10 November'), findsOneWidget);
    expect(find.text('Travel · Cash'), findsOneWidget);
    expect(find.text('Transfer to Cash'), findsOneWidget);
    expect(find.text('Not spending · HDFC salary'), findsOneWidget);
  });

  testWidgets('search and filters narrow the list and its total', (
    tester,
  ) async {
    await seed();
    await open(tester, '/payments');
    await tester.enterText(find.byType(TextField), 'basket');
    await tester.pumpAndSettle();
    expect(find.text('1 payment'), findsOneWidget);
    expect(rich('Your spending ₹640'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('4 payments'), findsOneWidget);

    await tap(tester, 'Any date');
    await tap(tester, 'Last month');
    expect(find.text('November'), findsOneWidget);
    expect(find.text('Old chai'), findsOneWidget);
    expect(find.text('Metro card'), findsNothing);

    await tap(tester, 'Any category');
    await tap(tester, 'Travel');
    expect(find.text('No payments match.'), findsOneWidget);
    await tap(tester, 'Show all payments');
    expect(find.text('4 payments'), findsOneWidget);
    expect(find.text('Any date'), findsOneWidget);

    await tap(tester, 'Any account');
    await tap(tester, 'HDFC salary');
    expect(find.text('1 payment'), findsOneWidget);
    expect(find.text('Transfer to Cash'), findsOneWidget);
    expect(rich('Your spending ₹0'), findsOneWidget);
  });

  testWidgets('a payment changed from the list is right on return', (
    tester,
  ) async {
    await seed();
    await open(tester, '/payments');
    await tester.enterText(find.byType(TextField), 'metro');
    await tester.pumpAndSettle();
    await tap(tester, 'Metro card');
    expect(find.text('Edit payment'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '250');
    await tester.pumpAndSettle();
    await tap(tester, 'Save changes');
    // Back on the search I made.
    expect(find.text('All payments'), findsOneWidget);
    expect(find.text('1 payment'), findsOneWidget);
    expect(rich('Your spending ₹250'), findsOneWidget);
  });

  testWidgets('empty, and at 1.3x text', (tester) async {
    await open(tester, '/payments', textScale: 1.3);
    expect(find.textContaining('Nothing yet.'), findsOneWidget);
    expect(find.text('Show all payments'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
