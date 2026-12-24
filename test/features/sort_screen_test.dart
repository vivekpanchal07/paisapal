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

  testWidgets('"Read it" shows what the parser found', (tester) async {
    await pumpApp(tester, start: '/sort');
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

  testWidgets('lists received messages as they arrive', (tester) async {
    final db = await pumpApp(tester, start: '/sort');
    expect(find.textContaining('Nothing yet'), findsOneWidget);

    await saveSms(
      tester,
      db,
      'Rs 2,400.00 debited from A/c XX4821 to SPICE COURT via UPI on '
      '22-12-26. Ref 634512345678.',
    );
    await saveSms(tester, db, '123456 is your OTP. Do not share it.');

    expect(find.text('₹2,400 at Spice Court'), findsOneWidget);
    expect(find.text('Waiting'), findsOneWidget);
    expect(find.text('Ignored: not a payment'), findsOneWidget);
  });
}
