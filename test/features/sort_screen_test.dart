import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paisapal/data/database.dart';
import 'package:paisapal/data/drift_repositories.dart';

import '../app/app_test.dart' show pumpApp;
import '../fakes.dart';

void main() {
  Future<void> saveSms(WidgetTester tester, AppDatabase db, String body) async {
    await DriftTransactionRepository(db).saveSms(
      sender: 'VM-BANK',
      body: body,
      sentAt: fakeNow.add(Duration(seconds: body.length)),
      receivedAt: fakeNow,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('"Test a message" opens from the top right', (tester) async {
    await pumpApp(tester, start: '/sort');
    await tester.tap(find.text('Test a message'));
    await tester.pumpAndSettle();
    expect(find.text('Read it'), findsOneWidget);
    expect(find.text('Permissions and phone settings'), findsOneWidget);
  });

  testWidgets('"Read it" shows what the parser found', (tester) async {
    await pumpApp(tester, start: '/sort/test');
    await tester.enterText(
      find.byType(TextField),
      'Sent Rs.450.00 From HDFC Bank A/C x1234 To SWIGGY On 22/12/26 '
      'Ref 634512345678',
    );
    await tester.tap(find.text('Read it'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Paid ₹450'), findsOneWidget);
    expect(find.textContaining('Merchant: Swiggy'), findsOneWidget);
    expect(find.textContaining('Suggested: Food'), findsOneWidget);
  });

  testWidgets('lists waiting payments as they arrive', (tester) async {
    final db = await pumpApp(tester, start: '/sort');
    expect(find.text('All sorted'), findsOneWidget);

    await saveSms(
      tester,
      db,
      'Rs 2,400.00 debited from A/c XX4821 to SPICE COURT via UPI on '
      '22-12-26. Ref 634512345678.',
    );
    await saveSms(tester, db, '123456 is your OTP. Do not share it.');

    expect(find.text('Spice Court'), findsOneWidget);
    expect(find.text('₹2,400'), findsOneWidget);
    expect(find.text('1 waiting'), findsOneWidget);
    // Messages that are not payments stay off the list.
    expect(find.textContaining('OTP'), findsNothing);

    await tester.tap(find.text('Start sorting'));
    await tester.pumpAndSettle();
    expect(find.text('1 of 1 to sort'), findsOneWidget);
  });
}
