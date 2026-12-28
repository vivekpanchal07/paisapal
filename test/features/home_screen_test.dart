import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paisapal/core/money.dart';
import 'package:paisapal/data/database.dart';
import 'package:paisapal/data/drift_repositories.dart';

import '../app/app_test.dart' show pumpApp;
import '../fakes.dart';
import '../cash.dart';

void main() {
  // The in-memory database runs synchronously, so it is called directly here.
  // Wrapping it in tester.runAsync deadlocks.
  Future<String> categoryId(AppDatabase db, String name) async {
    final all = await DriftCategoryRepository(db).active();
    return all.firstWhere((c) => c.name == name).id;
  }

  Future<void> addCash(
    WidgetTester tester,
    AppDatabase db, {
    required Money amount,
    required String category,
    String whatFor = '',
    DateTime? at,
  }) async {
    final id = await categoryId(db, category);
    await addCashExpense(
      db,
      amount: amount,
      categoryId: id,
      whatFor: whatFor,
      occurredAt: at ?? fakeNow,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('header shows the date and nothing spent yet', (tester) async {
    await pumpApp(tester);
    expect(find.text('PaisaPal'), findsOneWidget);
    expect(find.text('Wed, 23 December'), findsOneWidget);
    expect(find.text('₹0'), findsOneWidget);
    expect(find.textContaining('Nothing yet'), findsOneWidget);
    expect(find.textContaining('messages to sort'), findsNothing);
  });

  testWidgets('recent rows and the month total', (tester) async {
    final db = await pumpApp(tester);
    await addCash(
      tester,
      db,
      amount: Money.rupees(200),
      category: 'Travel',
      whatFor: 'Metro card recharge',
    );
    await addCash(
      tester,
      db,
      amount: Money.rupees(640),
      category: 'Groceries',
      at: DateTime(2026, 12, 22, 18),
    );

    expect(find.text('₹840'), findsOneWidget);
    expect(find.text('Metro card recharge'), findsOneWidget);
    expect(find.text('Travel, today'), findsOneWidget);
    // No "what for": the category is the title.
    expect(find.text('Groceries'), findsOneWidget);
    expect(find.text('Groceries, yesterday'), findsOneWidget);
    expect(find.text('₹200'), findsOneWidget);
    expect(find.text('₹640'), findsOneWidget);
  });

  testWidgets('payments waiting to be sorted get the yellow card', (
    tester,
  ) async {
    final db = await pumpApp(tester);
    final messages = [
      'Sent Rs.450.00 From HDFC Bank A/C x1234 To SWIGGY On 22/12/26 '
          'Ref 634512345679',
      'Rs 2,400.00 debited from A/c XX4821 to SPICE COURT via UPI on '
          '22-12-26. Ref 634512345678.',
    ];
    for (final (i, body) in messages.indexed) {
      // The second one arrives a minute later, so it is the newest.
      final at = fakeNow.add(Duration(minutes: i));
      await DriftTransactionRepository(db)
          .saveSms(sender: 'VM-BANK', body: body, sentAt: at, receivedAt: at);
    }
    await tester.pumpAndSettle();

    expect(find.text('2 messages to sort'), findsOneWidget);
    expect(find.text('Newest: ₹2,400 at Spice Court'), findsOneWidget);
    // Pending payments are not counted as spending.
    expect(find.text('₹0'), findsOneWidget);
  });

  testWidgets('Add payment saves a cash expense and shows on Home', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text('Add payment'));
    await tester.pumpAndSettle();
    expect(find.text('Paid from'), findsOneWidget);
    expect(find.text('Cash'), findsOneWidget);
    expect(find.text('Today, 23 Dec'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '45.50');
    await tester.enterText(find.byType(TextField).at(1), 'Chai');
    // The list builds what is below only when it is scrolled to.
    final list = find.byType(Scrollable).first;
    final save = find.widgetWithText(FilledButton, 'Save');
    await tester.scrollUntilVisible(save, 200, scrollable: list);
    // No category yet.
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    await tester.scrollUntilVisible(find.text('Food'), -200, scrollable: list);
    await tester.ensureVisible(find.text('Food'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Food'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(save, 200, scrollable: list);
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(find.text('Spent this month'), findsOneWidget);
    expect(find.text('Chai'), findsOneWidget);
    expect(find.text('Food, today'), findsOneWidget);
    expect(find.text('₹45.50'), findsNWidgets(2));
  });

  testWidgets('the amount field refuses more than two decimal places', (
    tester,
  ) async {
    await pumpApp(tester, start: '/add-payment');
    await tester.enterText(find.byType(TextField).first, '10.5');
    await tester.enterText(find.byType(TextField).first, '10.555');
    final field = tester.widget<TextField>(find.byType(TextField).first);
    expect(field.controller!.text, '10.5');
  });

  testWidgets('Home and cash expense survive 1.3x text', (tester) async {
    final db = await pumpApp(tester, textScale: 1.3);
    await addCash(
      tester,
      db,
      amount: Money.rupees(1234567),
      category: 'Shopping',
      whatFor: 'A very long description of something bought today',
    );
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Add payment'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
