import 'package:flutter_test/flutter_test.dart';
import 'package:paisapal/sms/mail_notification.dart';
import 'package:paisapal/sms/sms_parser.dart';

/// Every name, number and amount is made up. The HDFC Bank and slice subjects
/// are guesses until a real notification has been seen.
void main() {
  ParsedSms? read(String sender, String text) {
    final line = readMailNotification(sender: sender, text: text);
    return line == null ? null : parseSms(line);
  }

  const axis = 'INR 690 spent on credit card no. XX9876';

  test('Axis card: the subject is enough', () {
    for (final sender in ['Axis Bank Alerts', 'alerts@axis.bank.in']) {
      final p = read(sender, axis)!;
      expect(p.kind, SmsKind.debit);
      expect(p.amountPaise, 69000);
      expect(p.lastDigits, '9876');
    }
  });

  test('a footer about OTPs and offers does not hide the payment', () {
    final p = read(
      'Axis Bank Alerts',
      "$axis\nDear Customer, Here's the summary of your transaction. Do not "
          'share your OTP. See offers.',
    );
    expect(p!.amountPaise, 69000);
  });

  test('a long preview gives the shop too', () {
    final p = read(
      'Axis Bank Alerts',
      '$axis\nTransaction amount (INR): INR 690 Merchant name: SPICE COURT '
          'Axis Bank Credit Card No.: XX9876 Date and time: 22-12-2026 '
          '21:40:12 IST',
    );
    expect(p!.merchant, 'Spice Court');
  });

  test('a subject without the amount: the start of the email is read', () {
    final hdfc = read(
      'HDFC Bank InstaAlerts',
      'You have done a UPI txn. Check details!\nDear Customer, Rs.150.00 has '
          'been debited from account 4821 to VPA basket@okbank on 22-12-26.',
    )!;
    expect(hdfc.amountPaise, 15000);
    expect(hdfc.lastDigits, '4821');
    final slice = read(
      'slice',
      'Payment successful\nHi ASHA, ₹25 debited from your slice account '
          'xx1234 via UPI.',
    )!;
    expect(slice.amountPaise, 2500);
  });

  test('money received', () {
    final p = read(
      'HDFC Bank',
      'Account update\nRs.500.00 is credited to your account 4821 by VPA '
          'asha@okbank.',
    )!;
    expect(p.kind, SmsKind.credit);
  });

  test('other senders are skipped, whatever they write', () {
    for (final sender in [
      'Asha Rao',
      'My Axis Bank',
      'Slice of Life',
      'Axis Bankers Club',
      'someone@example.com',
      '',
    ]) {
      expect(read(sender, axis), isNull, reason: sender);
    }
  });

  test('offers, OTPs, bills and declined payments are skipped', () {
    for (final text in [
      'Flat Rs 500 off on your next purchase',
      '482913 is the OTP for INR 690 on card no. XX9876',
      'Transaction declined\nINR 690 spent on credit card no. XX9876',
      'Your statement is here\nTotal amount due Rs 4000 on card XX9876',
      '',
    ]) {
      expect(read('Axis Bank Alerts', text), isNull, reason: text);
    }
  });
}
