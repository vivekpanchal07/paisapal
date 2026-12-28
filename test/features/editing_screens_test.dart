import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paisapal/app/app.dart';
import 'package:paisapal/core/money.dart';
import 'package:paisapal/data/database.dart';
import 'package:paisapal/data/drift_repositories.dart';
import 'package:paisapal/domain/models.dart';
import 'package:paisapal/domain/repositories.dart';

import '../fakes.dart';
import '../cash.dart';

// Live queries are never awaited here (they hang under the test clock).
void main() {
  late AppDatabase db;
  late DriftTransactionRepository transactions;

  setUp(() {
    db = memoryDatabase();
    transactions = DriftTransactionRepository(db, clock: () => fakeNow);
  });
  tearDown(() => db.close());

  Future<String> categoryId(String name) async =>
      (await DriftCategoryRepository(
        db,
      ).active()).firstWhere((c) => c.name == name).id;

  Future<void> open(WidgetTester tester, String route) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: testOverrides(db: db, start: route),
        child: const PaisaPalApp(),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() => tester.pumpWidget(const SizedBox()));
  }

  Future<void> tapButton(WidgetTester tester, String label) async {
    final f = find.text(label);
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<MoneyTransaction> cash(String what, String category) async =>
      addCashExpense(
        db,
        amount: Money(12000),
        categoryId: await categoryId(category),
        whatFor: what,
        occurredAt: fakeNow,
      );

  testWidgets('a cash expense opens from Recent and can be changed', (
    tester,
  ) async {
    final tx = await cash('Auto', 'Food');
    await open(tester, '/home');
    await tester.tap(find.text('Auto'));
    await tester.pumpAndSettle();

    expect(find.text('Edit payment'), findsOneWidget);
    expect(find.text('Save changes'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '150');
    await tapButton(tester, 'Travel');
    await tapButton(tester, 'Save changes');

    final saved = (await transactions.byId(tx.id))!;
    expect(saved.amount, Money(15000));
    expect(saved.categoryName, 'Travel');
    expect(find.text('Spent this month'), findsOneWidget);
  });

  testWidgets('a cash expense can be deleted, after asking', (tester) async {
    final tx = await cash('Auto', 'Food');
    await open(tester, '/payment/${tx.id}');
    await tapButton(tester, 'Delete this expense');
    expect(find.text('Delete ₹120 for Auto?'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(await transactions.byId(tx.id), isNull);
  });

  testWidgets('an SMS payment keeps its amount; its category can change', (
    tester,
  ) async {
    final result = await transactions.saveSms(
      sender: 'VM-BANK',
      body: 'Rs 2,400.00 debited from A/c XX4821 to SPICE COURT.',
      sentAt: fakeNow,
      receivedAt: fakeNow,
    ) as SmsPending;
    final id = result.transaction.id;
    await transactions.sortInto(id, await categoryId('Food'));
    await open(tester, '/payment/$id');

    expect(find.text('Payment'), findsOneWidget);
    expect(find.textContaining("so it can't be changed"), findsOneWidget);
    expect(find.text('Split it with friends'), findsOneWidget);
    await tapButton(tester, 'Fun');
    await tapButton(tester, 'Save');
    expect((await transactions.byId(id))!.categoryName, 'Fun');
  });

  testWidgets('renaming a category says how many payments it changes', (
    tester,
  ) async {
    await cash('Chai', 'Food');
    await cash('Samosa', 'Food');
    await open(tester, '/categories');

    await tester.tap(find.text('Edit').first);
    await tester.pumpAndSettle();
    expect(find.text('Rename Food'), findsOneWidget);
    expect(find.textContaining('Renaming changes 2 payments'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Eating out');
    await tester.tap(find.text('Save name'));
    await tester.pumpAndSettle();
    expect(find.text('Eating out'), findsOneWidget);
    expect(find.text('Food'), findsNothing);
  });

  testWidgets('a new category from the list, and archive and bring back', (
    tester,
  ) async {
    await open(tester, '/categories');
    await tapButton(tester, '+ New category');
    await tester.enterText(find.byType(TextField).last, 'Gifts');
    await tester.pump();
    await tester.tap(find.text('Add category'));
    await tester.pumpAndSettle();
    expect(find.text('Add category'), findsNothing);
    expect(find.text('Gifts'), findsOneWidget);

    // A name already used is refused.
    await tapButton(tester, '+ New category');
    await tester.enterText(find.byType(TextField).last, 'gifts');
    await tester.pump();
    await tester.tap(find.text('Add category'));
    await tester.pumpAndSettle();
    expect(
      find.text('There is already a category called gifts.'),
      findsOneWidget,
    );
    await tester.tapAt(const Offset(195, 40));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Edit').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive this category'));
    await tester.pumpAndSettle();
    expect(find.text('Bring back'), findsOneWidget);
    await tapButton(tester, 'Bring back');
    expect(find.text('Bring back'), findsNothing);
  });

  testWidgets('"+ New" while sorting adds and picks the category', (
    tester,
  ) async {
    final tx = await cash('Auto', 'Food');
    await open(tester, '/payment/${tx.id}');
    await tapButton(tester, '+ New');
    await tester.enterText(find.byType(TextField).last, 'Gifts');
    await tester.pump();
    await tester.tap(find.text('Add category'));
    await tester.pumpAndSettle();
    await tapButton(tester, 'Save changes');
    expect((await transactions.byId(tx.id))!.categoryName, 'Gifts');
  });
}
