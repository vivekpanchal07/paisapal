import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paisapal/app/app.dart';
import 'package:paisapal/core/money.dart';
import 'package:paisapal/data/database.dart';
import 'package:paisapal/data/drift_repositories.dart';
import 'package:paisapal/domain/models.dart';
import 'package:paisapal/domain/repositories.dart';

import '../cash.dart';
import '../fakes.dart';

/// Designs 42 and 43 on screen. Live queries are never awaited here (they
/// hang under the test clock).
void main() {
  late AppDatabase db;
  late DriftAccountRepository accounts;

  setUp(() {
    db = memoryDatabase();
    accounts = DriftAccountRepository(db);
  });
  tearDown(() => db.close());

  Future<void> open(
    WidgetTester tester,
    String route, {
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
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
    if (find.text(label).evaluate().isEmpty) {
      await tester.dragUntilVisible(
        find.text(label),
        find.byType(ListView).last,
        const Offset(0, -200),
      );
    }
    await tester.ensureVisible(find.text(label).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  Future<List<TransactionRow>> saved() => db.select(db.transactions).get();

  testWidgets('add, clash, rename, archive and bring back an account', (
    tester,
  ) async {
    await open(tester, '/accounts');
    await tap(tester, '+ Add account');
    await tester.enterText(find.byType(TextField).first, 'HDFC salary');
    await tester.enterText(find.byType(TextField).last, '4821');
    await tester.pumpAndSettle();
    await tap(tester, 'Add account');
    expect(find.text('HDFC salary'), findsOneWidget);
    expect(find.text('Bank ••4821'), findsOneWidget);

    await tap(tester, '+ Add account');
    await tap(tester, 'Wallet');
    // Only banks and cards have digits.
    expect(find.text('Last digits (optional)'), findsNothing);
    await tester.enterText(find.byType(TextField), 'hdfc salary');
    await tester.pumpAndSettle();
    await tap(tester, 'Add account');
    expect(
      find.textContaining('There is already an account called HDFC salary.'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField), 'Paytm wallet');
    await tester.pumpAndSettle();
    await tap(tester, 'Add account');
    expect(find.text('Paytm wallet'), findsOneWidget);

    // Cash is first by name.
    await tester.tap(find.text('Edit').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Purse');
    await tester.pumpAndSettle();
    await tap(tester, 'Save');
    expect(find.text('Purse'), findsOneWidget);

    await tester.tap(find.text('Edit').last);
    await tester.pumpAndSettle();
    await tap(tester, 'Archive this account');
    expect(find.text('Archived'), findsOneWidget);
    await tap(tester, 'Bring back');
    expect(find.text('Archived'), findsNothing);
  });

  testWidgets('the last account cannot be archived', (tester) async {
    await open(tester, '/accounts');
    await tap(tester, 'Edit');
    expect(find.text('Edit Cash'), findsOneWidget);
    expect(find.text('Archive this account'), findsNothing);
  });

  testWidgets('money in goes into the bank and is not spending', (
    tester,
  ) async {
    await accounts.add(name: 'HDFC salary', type: AccountType.bank);
    await open(tester, '/add-payment');
    await tap(tester, 'Money in');
    expect(find.text('Into'), findsOneWidget);
    expect(find.text('HDFC salary'), findsOneWidget);
    expect(find.text('Category'), findsNothing);
    await tester.enterText(find.byType(TextField).first, '5000');
    await tester.enterText(find.byType(TextField).last, 'Freelance work');
    await tester.pumpAndSettle();
    await tap(tester, 'Save');

    final row = (await saved()).single;
    expect(row.type, TransactionType.income);
    expect(row.amountPaise, 500000);
    expect(row.mySharePaise, 0);
    expect(row.merchant, 'Freelance work');
    expect(find.text('Money in, today'), findsOneWidget);
    expect(find.text('₹0'), findsOneWidget);
  });

  testWidgets('a transfer needs another account, which can be added here', (
    tester,
  ) async {
    await open(tester, '/add-payment');
    await tap(tester, 'Transfer');
    await tester.enterText(find.byType(TextField).first, '2000');
    await tester.pumpAndSettle();
    final save = find.widgetWithText(FilledButton, 'Save');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    await tap(tester, 'Choose');
    await tap(tester, '+ Add account');
    await tap(tester, 'Wallet');
    await tester.enterText(find.byType(TextField).last, 'Paytm wallet');
    await tester.pumpAndSettle();
    await tap(tester, 'Add account');
    expect(find.text('Paytm wallet'), findsOneWidget);
    await tap(tester, 'Save');

    final row = (await saved()).single;
    expect(row.type, TransactionType.transfer);
    expect(row.mySharePaise, 0);
    expect(row.toAccountId, isNot(row.accountId));
    expect(find.text('Not spending, today'), findsOneWidget);
  });

  testWidgets('an expense from another account, then changed', (tester) async {
    await accounts.add(name: 'HDFC salary', type: AccountType.bank);
    await open(tester, '/add-payment');
    await tester.enterText(find.byType(TextField).first, '120');
    await tester.pumpAndSettle();
    await tap(tester, 'Cash');
    await tap(tester, 'HDFC salary');
    await tap(tester, 'Travel');
    await tap(tester, 'Save');
    final row = (await saved()).single;
    expect(row.accountId, await accountId(db, AccountType.bank));

    await tap(tester, 'Travel');
    expect(find.text('Edit payment'), findsOneWidget);
    // The type of payment stays.
    expect(find.text('Transfer'), findsNothing);
    await tester.enterText(find.byType(TextField).first, '150');
    await tester.pumpAndSettle();
    await tap(tester, 'Save changes');
    final changed = (await saved()).single;
    expect(changed.amountPaise, 15000);
    expect(changed.mySharePaise, 15000);
    expect(changed.occurredAt, row.occurredAt);
    expect(changed.accountId, row.accountId);
  });

  testWidgets('Sort asks "Same payment" about one I typed in', (tester) async {
    final food = (await DriftCategoryRepository(db).active()).first;
    final mine = await addCashExpense(
      db,
      amount: Money(45000),
      categoryId: food.id,
      whatFor: 'Dinner',
      occurredAt: fakeNow,
    );
    final txs = DriftTransactionRepository(db, clock: () => fakeNow);
    final result = await txs.saveSms(
      sender: 'BK',
      body: 'Rs 450.00 debited from A/c XX4821 to SWIGGY via UPI.',
      sentAt: fakeNow,
      receivedAt: fakeNow,
    ) as SmsPending;
    await open(tester, '/sort/${result.transaction.id}');
    expect(
      find.text(
        'Same payment as the ₹450 you added for Dinner, today? '
        'Then it counts once.',
      ),
      findsOneWidget,
    );
    await tap(tester, 'Same payment');
    expect(
      (await txs.byId(result.transaction.id))!.status,
      TransactionStatus.ignored,
    );
    expect((await txs.byId(mine.id))!.categoryName, 'Food');
  });

  for (final (button, rows) in [
    ('Same payment', 1),
    ('Different, add it', 2),
  ]) {
    testWidgets('typing in one my bank already sent: $button', (tester) async {
      final food = (await DriftCategoryRepository(db).active()).first;
      final txs = DriftTransactionRepository(db, clock: () => fakeNow);
      final result = await txs.saveSms(
        sender: 'BK',
        body: 'Rs 450.00 debited from A/c XX4821 to SWIGGY via UPI.',
        sentAt: fakeNow,
        receivedAt: fakeNow,
      ) as SmsPending;
      await txs.sortInto(result.transaction.id, food.id);
      await open(tester, '/add-payment', textScale: 1.3);
      await tester.enterText(find.byType(TextField).first, '450');
      await tester.pumpAndSettle();
      await tap(tester, 'Food');
      await tap(tester, 'Save');
      expect(find.text('Same payment?'), findsOneWidget);
      expect(
        find.textContaining('₹450 at Swiggy, today, is already here'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tap(tester, button);
      expect(await saved(), hasLength(rows));
      expect(find.text('Spent this month'), findsOneWidget);
    });
  }

  for (final (button, rows) in [
    ('Same payment', 1),
    ('Different, save it', 2),
  ]) {
    testWidgets('changing one to match my bank: $button', (tester) async {
      final food = (await DriftCategoryRepository(db).active()).first;
      final txs = DriftTransactionRepository(db, clock: () => fakeNow);
      final bank = await txs.saveSms(
        sender: 'BK',
        body: 'Rs 450.00 debited from A/c XX4821 to SWIGGY via UPI.',
        sentAt: fakeNow,
        receivedAt: fakeNow,
      ) as SmsPending;
      await txs.sortInto(bank.transaction.id, food.id);
      final mine = await addCashExpense(
        db,
        amount: Money(45),
        categoryId: food.id,
        whatFor: 'Dinner',
        occurredAt: fakeNow,
      );
      await open(tester, '/payment/${mine.id}');
      await tester.enterText(find.byType(TextField).first, '450');
      await tester.pumpAndSettle();
      await tap(tester, 'Save changes');
      expect(
        find.textContaining('the one you typed in is removed'),
        findsOneWidget,
      );
      await tap(tester, button);
      final left = await saved();
      expect(left, hasLength(rows));
      expect(left.map((t) => t.amountPaise), everyElement(45000));
      expect(left.map((t) => t.id), contains(bank.transaction.id));
    });
  }

  testWidgets('a new name for one kept as different asks nothing', (
    tester,
  ) async {
    final food = (await DriftCategoryRepository(db).active()).first;
    final txs = DriftTransactionRepository(db, clock: () => fakeNow);
    final bank = await txs.saveSms(
      sender: 'BK',
      body: 'Rs 450.00 debited from A/c XX4821 to SWIGGY via UPI.',
      sentAt: fakeNow,
      receivedAt: fakeNow,
    ) as SmsPending;
    await txs.sortInto(bank.transaction.id, food.id);
    final mine = await addCashExpense(
      db,
      amount: Money(45000),
      categoryId: food.id,
      whatFor: 'Dinner',
      occurredAt: fakeNow,
    );
    await open(tester, '/payment/${mine.id}');
    await tester.enterText(find.byType(TextField).at(1), 'Lunch');
    await tester.pumpAndSettle();
    await tap(tester, 'Save changes');
    expect(find.text('Same payment?'), findsNothing);
    expect((await txs.byId(mine.id))!.merchant, 'Lunch');
    expect(await saved(), hasLength(2));
  });

  testWidgets('Accounts and Add payment survive 1.3x text', (tester) async {
    await accounts.add(
      name: 'A very long name for a salary account',
      type: AccountType.bank,
    );
    await open(tester, '/add-payment', textScale: 1.3);
    await tap(tester, 'Transfer');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await open(tester, '/accounts', textScale: 1.3);
    await tap(tester, '+ Add account');
    expect(tester.takeException(), isNull);
  });
}
