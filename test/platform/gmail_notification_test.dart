import 'package:flutter_test/flutter_test.dart';
import 'package:paisapal/data/database.dart';
import 'package:paisapal/data/drift_repositories.dart';
import 'package:paisapal/domain/models.dart';
import 'package:paisapal/domain/payment_apps.dart';
import 'package:paisapal/domain/repositories.dart';
import 'package:paisapal/platform/incoming_sms.dart';

import '../fakes.dart';

/// Made-up messages. The SMS comes first, so no notification is shown here.
void main() {
  late AppDatabase db;
  late DriftTransactionRepository txs;

  setUp(() {
    db = memoryDatabase();
    txs = DriftTransactionRepository(db, clock: () => fakeNow);
  });
  tearDown(() => db.close());

  Future<SmsSaveResult> gmail(String sender, String text) => handleIncomingSms(
    transactions: txs,
    sender: gmailApp,
    title: sender,
    body: text,
    sentAt: fakeNow,
    receivedAt: fakeNow,
    app: gmailApp,
  );

  test('an SMS and the Gmail alert about it count once', () async {
    final before = fakeNow.subtract(const Duration(minutes: 2));
    await txs.saveSms(
      sender: 'VM-BANK',
      body: 'INR 690 spent on Card XX9876 at SPICE COURT',
      sentAt: before,
      receivedAt: before,
    );
    const alert =
        'INR 690 spent on credit card no. XX9876\nDear Asha, do not share '
        'your OTP.';
    expect(await gmail('Axis Bank Alerts', alert), isA<SmsDuplicate>());
    // Gmail shows it again.
    expect(await gmail('Axis Bank Alerts', alert), isA<SmsDuplicate>());

    final tx = (await txs.watchPending().first).single;
    final messages = (await txs.sortDetails(tx.id))!.messages;
    expect(messages, hasLength(2));
    final mail = messages.singleWhere((m) => m.app == gmailApp);
    expect(mail.source, MessageSource.notification);
    // Only the line about the payment is kept.
    expect(mail.body, 'INR 690 spent on credit card no. XX9876');
  });

  test('nothing of any other email is kept', () async {
    expect(
      await gmail('Asha Rao', 'INR 690 spent on credit card no. XX9876'),
      isA<SmsNotTransaction>(),
    );
    expect(await db.select(db.smsMessages).get(), isEmpty);
  });
}
