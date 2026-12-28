import 'package:flutter_test/flutter_test.dart';
import 'package:paisapal/sms/bank_email.dart';
import 'package:paisapal/sms/sms_parser.dart';

/// The layouts are the banks' own. Every name, number and amount is made up.
void main() {
  const footer =
      'Please do not share your CVV/OTP with anyone. '
      "Don't be victim to such offers.";

  const axisOneLine = '''
22-12-2026
Dear Customer,
Here's the summary of your Axis Bank Credit Card transaction:
Transaction amount (INR):  INR 2400.50
Merchant name: SPICE COURT
Axis Bank Credit Card No.: XX9876
Date and time: 22-12-2026 21:40:12 IST
Available limit (INR): 28000.00
Total credit limit (INR): 50000
To convert the Transaction into EMI, Click here.
$footer''';

  const axisHtml = '''
<html><head><style>.a{color:red}</style></head><body>
<p>Dear Asha Rao,</p><p>Here&#39;s the summary of your Axis Bank Credit Card Transaction:</p>
<table><tr><td>Transaction Amount:<br><b>INR&nbsp;20</b></td></tr>
<tr><td>Merchant Name:</td><td>TEA &amp; CO</td></tr>
<tr><td>Axis Bank Credit Card No.</td><td>XX9876</td></tr>
<tr><td>Date &amp; Time:</td><td>02-12-2026, 01:09:55 IST</td></tr>
<tr><td>Available Limit*:</td><td>INR 40000.21</td></tr></table>
<p>$footer</p></body></html>''';

  const slice = '''
Hi ASHA,
₹25 debited from your slice account xx1234 via
UPI.
Transaction date 25-Dec-26
To FRESH BASKET
RRN 030512345678
Best,
Team slice
Digital safety tips''';

  BankEmail? read(String from, String body, {String subject = ''}) =>
      readBankEmail(from: from, subject: subject, body: body);

  test('Axis card, everything on one line', () {
    final e = read('Axis Bank Alerts <alerts@axis.bank.in>', axisOneLine)!;
    // 21:40:12 in India.
    expect(e.at, DateTime.utc(2026, 12, 22, 16, 10, 12));
    expect(e.line, isNot(contains('OTP')));
    final p = parseSms(e.line);
    expect(p.kind, SmsKind.debit);
    expect(p.amountPaise, 240050);
    expect(p.merchant, 'Spice Court');
    expect(p.lastDigits, '9876');
    expect(p.channel, PayChannel.card);
    expect(p.date, DateTime(2026, 12, 22));
    expect(p.hint, SmsHint.none);
  });

  test('Axis card, HTML with the values under the labels', () {
    final e = read(
      'alerts@axis.bank.in',
      axisHtml,
      subject: 'INR 20 spent on credit card no. XX9876',
    )!;
    // Just after midnight in India is still the day before in UTC.
    expect(e.at, DateTime.utc(2026, 12, 1, 19, 39, 55));
    final p = parseSms(e.line);
    expect(p.amountPaise, 2000);
    expect(p.merchant, 'Tea & Co');
    expect(p.lastDigits, '9876');
  });

  test('slice UPI', () {
    final e = read('slice <noreply@slice.bank.in>', slice)!;
    expect(e.at, isNull);
    final p = parseSms(e.line);
    expect(p.kind, SmsKind.debit);
    expect(p.amountPaise, 2500);
    expect(p.merchant, 'Fresh Basket');
    expect(p.lastDigits, '1234');
    expect(p.referenceNo, '030512345678');
    expect(p.date, DateTime(2026, 12, 25));
    expect(p.channel, PayChannel.upi);
  });

  test('other mail from the bank is not a payment', () {
    const letter =
        'Thank you for opting EMI on Axis Bank Credit Cards. We would like to '
        'confirm that your EMI request has been approved.';
    expect(read('alerts@axis.bank.in', letter), isNull);
    expect(read('noreply@axis.bank.in', letter), isNull);
  });

  test('a declined payment is not a payment', () {
    expect(
      read(
        'alerts@axis.bank.in',
        axisOneLine,
        subject: 'Transaction declined on Axis Bank Credit Card',
      ),
      isNull,
    );
  });

  test('only the exact address counts', () {
    for (final from in [
      'Axis Bank Alerts <alerts@axis.bank.in.example.com>',
      'alerts@axis.bank.in <someone@example.com>',
      '"<alerts@axis.bank.in>" <someone@example.com>',
      'someone@example.com',
    ]) {
      expect(read(from, axisOneLine), isNull, reason: from);
    }
  });
}
