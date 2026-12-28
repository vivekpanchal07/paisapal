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

const _cosmos =
    'Your A/c X1234 is debited by INR. 80.00 on 23/12/26 for '
    'UPI/635700000001/dhruv. A/c bal is INR. 1000.00 Cr. -Cosmos Bank';
const _swiggy =
    'Sent Rs.450.00 From HDFC Bank A/C x1234 To SWIGGY On 22/12/26 '
    'Ref 634512345679';
const _credit =
    'Received Rs.600.00 in your Kotak Bank AC X4821 from aarav@okaxis on '
    '22-12-26.UPI Ref:634511112222.';

void main() {
  late AppDatabase db;
  late List<String> cancelled;

  Future<MoneyTransaction> save(String body, {int minute = 0}) async {
    final at = fakeNow.add(Duration(minutes: minute));
    final result = await DriftTransactionRepository(db)
        .saveSms(sender: 'VM-BANK', body: body, sentAt: at, receivedAt: at);
    return (result as SmsPending).transaction;
  }

  Future<void> open(WidgetTester tester, String route) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: testOverrides(
          db: db,
          start: route,
          onCancelNotification: (id) async => cancelled.add(id),
        ),
        child: const PaisaPalApp(),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() => tester.pumpWidget(const SizedBox()));
  }

  Future<void> tapSave(WidgetTester tester, String label) async {
    final button = find.widgetWithText(FilledButton, label);
    await tester.ensureVisible(button);
    // Scroll to the end, so the tab bar does not cover the button.
    await tester.drag(find.byType(ListView).last, const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  setUp(() {
    db = memoryDatabase();
    cancelled = [];
  });
  tearDown(() => db.close());

  testWidgets('a payment with no suggestion can still be sorted', (
    tester,
  ) async {
    final tx = await save(_cosmos);
    await open(tester, '/sort/${tx.id}');

    expect(find.text('1 of 1 to sort'), findsOneWidget);
    expect(find.textContaining('debited by INR. 80.00'), findsOneWidget);
    expect(find.text('₹80'), findsOneWidget);
    expect(find.text('dhruv, today, UPI'), findsOneWidget);
    expect(find.text('Which category?'), findsOneWidget);

    // Nothing is picked yet, so it cannot be saved.
    final saveButton = find.widgetWithText(FilledButton, 'Save as mine');
    await tester.ensureVisible(saveButton);
    expect(tester.widget<FilledButton>(saveButton).onPressed, isNull);

    await tester.tap(find.text('Food'));
    await tester.pumpAndSettle();
    await tapSave(tester, 'Save as mine');

    final saved = await DriftTransactionRepository(db).byId(tx.id);
    expect(saved!.status, TransactionStatus.sorted);
    expect(saved.categoryName, 'Food');
    expect(cancelled, [tx.id]);
    // Back on Home, and the payment now counts as spending.
    expect(find.text('Spent this month'), findsOneWidget);
    expect(find.text('₹80'), findsNWidgets(2));
  });

  testWidgets('the suggested category is picked already', (tester) async {
    final tx = await save(_swiggy);
    await open(tester, '/sort/${tx.id}');
    await tapSave(tester, 'Save as mine');

    final saved = await DriftTransactionRepository(db).byId(tx.id);
    expect(saved!.categoryName, 'Food');
  });

  testWidgets('after saving, the next waiting payment opens', (tester) async {
    final first = await save(_cosmos);
    await save(_swiggy, minute: 1);
    await open(tester, '/sort/${first.id}');
    expect(find.text('2 of 2 to sort'), findsOneWidget);

    await tester.tap(find.text('Travel'));
    await tester.pumpAndSettle();
    await tapSave(tester, 'Save as mine');

    expect(find.text('1 of 1 to sort'), findsOneWidget);
    expect(find.text('₹450'), findsOneWidget);
  });

  testWidgets('money in is saved without a category', (tester) async {
    final tx = await save(_credit);
    await open(tester, '/sort/${tx.id}');

    expect(find.text('+₹600'), findsOneWidget);
    expect(find.text('Which category?'), findsNothing);
    await tapSave(tester, 'Save as money in');

    final saved = await DriftTransactionRepository(db).byId(tx.id);
    expect(saved!.status, TransactionStatus.sorted);
    expect(saved.categoryId, isNull);
  });

  testWidgets('Home card and Sort list open the waiting payment', (
    tester,
  ) async {
    final tx = await save(_cosmos);
    await open(tester, '/home');
    await tester.tap(find.text('1 message to sort'));
    await tester.pumpAndSettle();
    expect(find.text('1 of 1 to sort'), findsOneWidget);

    await tester.tap(find.text('Sort').last);
    await tester.pumpAndSettle();
    // Tapping the current tab again returns to the test list.
    await tester.tap(find.text('Sort').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('dhruv'));
    await tester.pumpAndSettle();
    expect(find.text('1 of 1 to sort'), findsOneWidget);
    expect(tx.id, isNotEmpty);
  });

  testWidgets('arrows move between waiting payments without sorting', (
    tester,
  ) async {
    final first = await save(_cosmos);
    await save(_swiggy, minute: 1);
    // Newest first: Swiggy is 1 of 2.
    await open(tester, '/sort/${first.id}');
    expect(find.text('2 of 2 to sort'), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.chevron_right),
          )
          .onPressed,
      isNull,
    );

    await tester.tap(find.byTooltip('Previous message'));
    await tester.pumpAndSettle();
    expect(find.text('1 of 2 to sort'), findsOneWidget);
    expect(find.text('₹450'), findsOneWidget);

    await tester.tap(find.byTooltip('Next message'));
    await tester.pumpAndSettle();
    expect(find.text('2 of 2 to sort'), findsOneWidget);
    // Nothing was sorted on the way.
    final saved = await DriftTransactionRepository(db).byId(first.id);
    expect(saved!.status, TransactionStatus.pending);
  });

  testWidgets('"Ignore" sets a card bill aside as no spending', (tester) async {
    final tx = await save(_cosmos);
    await open(tester, '/sort/${tx.id}');

    await tapSave(tester, 'Ignore, not an expense');
    expect(find.text('What is this payment?'), findsOneWidget);
    await tester.tap(find.text('Credit card bill'));
    await tester.pumpAndSettle();

    final saved = await DriftTransactionRepository(db).byId(tx.id);
    expect(saved!.type, TransactionType.transfer);
    expect(saved.myShare.isZero, isTrue);
    expect(cancelled, [tx.id]);
    expect(find.text('Spent this month'), findsOneWidget);
    expect(find.text('Not spending, today'), findsOneWidget);
  });

  testWidgets('asks "Same payment?" and sets the second one aside', (
    tester,
  ) async {
    final first = await save(_swiggy);
    final second = await save(
      'Rs 450.00 debited from A/c XX1234 to SWIGGY via UPI on 22-12-26.',
      minute: 2,
    );
    await open(tester, '/sort/${second.id}');

    expect(find.textContaining('Same payment as ₹450'), findsOneWidget);
    await tester.tap(find.text('Same payment'));
    await tester.pumpAndSettle();

    expect(
      (await DriftTransactionRepository(db).byId(second.id))!.status,
      TransactionStatus.ignored,
    );
    // The first one is still waiting, and opens next.
    expect(find.text('1 of 1 to sort'), findsOneWidget);
    expect(first.id, isNotEmpty);
  });

  testWidgets('a refund linked on the screen lowers the month total', (
    tester,
  ) async {
    final repo = DriftTransactionRepository(db, clock: () => fakeNow);
    final shopping = (await DriftCategoryRepository(
      db,
    ).active()).firstWhere((c) => c.name == 'Shopping');
    await addCashExpense(
      db,
      amount: const Money(49900),
      categoryId: shopping.id,
      whatFor: 'Flipkart',
      occurredAt: fakeNow.subtract(const Duration(minutes: 30)),
    );
    final refund = await save(
      'Refund of Rs 499.00 from FLIPKART has been credited to your HDFC Bank '
      'Credit Card x9876 on 23-12-26.',
    );

    // Live queries (watch…) are not read here: under the test clock they
    // wait for a timer that never runs. The saved row and the screen are
    // checked instead.
    await open(tester, '/sort/${refund.id}');
    expect(find.text('Refund of which payment?'), findsOneWidget);
    expect(find.text('₹499 Flipkart'), findsOneWidget);
    await tapSave(tester, 'Save refund');

    final linked = (await repo.byId(refund.id))!;
    expect(linked.isRefund, isTrue);
    expect(linked.myShare, const Money(-49900));
    // Home: ₹499 spent, ₹499 back.
    expect(find.text('Spent this month'), findsOneWidget);
    expect(find.text('₹0'), findsOneWidget);
    expect(find.text('Shopping, refund, today'), findsOneWidget);
  });

  testWidgets('"Always use" saves a rule for next time', (tester) async {
    final tx = await save(_cosmos);
    await open(tester, '/sort/${tx.id}');
    await tester.tap(find.text('Fun'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Always use Fun for dhruv'));
    await tester.pumpAndSettle();
    await tapSave(tester, 'Save as mine');

    final next = await save(
      'Your A/c X1234 is debited by INR. 120.00 on 23/12/26 for '
      'UPI/635700000002/dhruv. -Cosmos Bank',
      minute: 30,
    );
    final details = await DriftTransactionRepository(db).sortDetails(next.id);
    expect(details!.suggested?.name, 'Fun');
  });
}
