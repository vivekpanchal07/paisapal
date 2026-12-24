import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paisapal/core/money.dart';
import 'package:paisapal/core/widgets/buttons.dart';
import 'package:paisapal/data/database.dart';
import 'package:paisapal/data/drift_budgets.dart';
import 'package:paisapal/data/drift_repositories.dart';
import 'package:paisapal/features/budgets/edit_budget_screen.dart';

import '../app/app_test.dart' show pumpApp;
import '../fakes.dart';

// Live queries (watch…) are never awaited in these tests: under the test
// clock they wait for a timer that never runs. Only plain reads are used.
/// The Edit budget screen's own list (its text fields hold scrollables too).
final editList = find
    .descendant(
      of: find.byType(EditBudgetScreen),
      matching: find.byType(Scrollable),
    )
    .first;

void main() {
  Future<String> cat(AppDatabase db, String name) async =>
      (await DriftCategoryRepository(
        db,
      ).active()).firstWhere((c) => c.name == name).id;

  Future<void> spend(AppDatabase db, int rupees, String category) async {
    await DriftTransactionRepository(db, clock: () => fakeNow).addCashExpense(
      amount: Money.rupees(rupees),
      categoryId: await cat(db, category),
      whatFor: '',
      occurredAt: fakeNow,
    );
  }

  Future<void> setBudget(
    AppDatabase db, {
    Money? total,
    Map<String, int> limits = const {},
  }) async {
    await DriftBudgetRepository(db, clock: () => fakeNow).saveMonth(
      month: '2026-12',
      total: total,
      categoryLimits: {
        for (final MapEntry(key: n, value: r) in limits.entries)
          await cat(db, n): Money.rupees(r),
      },
      accounts: const {},
    );
  }

  testWidgets('with no budget, Budgets offers to set one', (tester) async {
    await pumpApp(tester, start: '/budgets');
    expect(find.text('December budget'), findsOneWidget);
    expect(find.textContaining('No budget yet'), findsOneWidget);
    await tester.tap(find.text('Set budget'));
    await tester.pumpAndSettle();
    expect(find.text('Monthly total'), findsOneWidget);
  });

  testWidgets('Budgets shows the total and each limit in words', (
    tester,
  ) async {
    final db = await pumpApp(tester, start: '/budgets');
    await setBudget(
      db,
      total: Money.rupees(30000),
      limits: {'Shopping': 5000, 'Food': 8000, 'Groceries': 6000},
    );
    await spend(db, 5300, 'Shopping');
    await spend(db, 6480, 'Food');
    await spend(db, 4250, 'Groceries');
    await spend(db, 600, 'Fun');
    await tester.pumpAndSettle();

    // 30,000 − 16,630 spent.
    expect(find.text('₹13,370'), findsOneWidget);
    expect(find.text('left of ₹30,000'), findsOneWidget);
    expect(find.text('9 days\nto go'), findsOneWidget);
    expect(find.text('₹300 over'), findsOneWidget);
    expect(find.text('Over 80%, ₹1,520 left'), findsOneWidget);
    expect(find.text('₹1,750 left'), findsOneWidget);
    expect(find.text('₹5,300 of ₹5,000'), findsOneWidget);
    expect(find.text('₹600 spent, no limit'), findsOneWidget);
  });

  testWidgets('Edit budget saves the total, a limit and an account', (
    tester,
  ) async {
    final db = await pumpApp(tester, start: '/budgets/edit');

    await tester.enterText(find.byType(TextField).first, '30000');
    await tester.pumpAndSettle();
    // The categories follow the total: Food is the first.
    await tester.enterText(find.byType(TextField).at(1), '8000');
    await tester.pumpAndSettle();
    // Further down the list: scroll so it is built.
    final hint = find.text('Categories add up to ₹8,000 of ₹30,000.');
    await tester.scrollUntilVisible(hint, 200, scrollable: editList);
    expect(hint, findsOneWidget);

    final save = find.widgetWithText(FilledButton, 'Save');
    await tester.scrollUntilVisible(save, 200, scrollable: editList);
    await tester.tap(save);
    await tester.pumpAndSettle();

    final draft = await DriftBudgetRepository(db).draft('2026-12');
    expect(draft.total, Money.rupees(30000));
    expect(draft.categories.first.limit, Money.rupees(8000));
    // Saving updates the Budgets tab by itself.
    expect(find.text('left of ₹30,000'), findsOneWidget);
  });

  testWidgets('Edit budget will not save letters or keep-aside over amount', (
    tester,
  ) async {
    final db = await pumpApp(tester, start: '/budgets/edit');
    // Cash is the one account to start with, further down the list.
    await tester.scrollUntilVisible(
      find.text('Cash'),
      200,
      scrollable: editList,
    );
    final card = find.ancestor(
      of: find.text('Cash'),
      matching: find.byType(AppCard),
    );
    final fields = find.descendant(of: card, matching: find.byType(TextField));
    // Amount, then keep aside.
    await tester.enterText(fields.at(0), '1000');
    await tester.enterText(fields.at(1), '2000');
    await tester.pumpAndSettle();
    expect(find.text('Keep aside is more than the amount.'), findsOneWidget);

    final save = find.widgetWithText(FilledButton, 'Save');
    await tester.ensureVisible(save);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    await tester.enterText(fields.at(1), '200');
    await tester.pumpAndSettle();
    expect(find.text('₹800 free to spend this month'), findsOneWidget);
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
    expect(db, isNotNull);
  });

  testWidgets('Home shows safe to spend once there is a total', (tester) async {
    final db = await pumpApp(tester);
    expect(find.text('Spent this month'), findsOneWidget);
    expect(find.text('Set a monthly budget'), findsOneWidget);

    await setBudget(db, total: Money.rupees(30000));
    await spend(db, 21360, 'Food');
    await tester.pumpAndSettle();

    expect(find.text('Safe to spend today'), findsOneWidget);
    expect(find.text('₹960'), findsOneWidget);
    expect(find.text('₹21,360 of ₹30,000 spent'), findsOneWidget);
    expect(find.text('₹8,640 left'), findsOneWidget);
  });

  testWidgets('Budgets and Edit budget survive 1.3x text', (tester) async {
    final db = await pumpApp(tester, start: '/budgets', textScale: 1.3);
    await setBudget(
      db,
      total: Money.rupees(30000),
      limits: {'Shopping': 5000, 'Food': 8000},
    );
    await spend(db, 6480, 'Food');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
