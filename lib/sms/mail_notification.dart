/// Reads a bank's email from the Gmail app's notification: the sender's name,
/// the subject and the start of the email. Pure Dart: no Flutter imports here.
library;

import 'bank_email.dart';
import 'sms_parser.dart';

/// A notification shows a name, not a checked address, so a payment read here
/// always waits in Sort for the user.
final _bankNames = RegExp(
  r'^(axis bank\b.*|hdfc bank\b.*|'
  r'(team )?slice( (small finance )?bank)?( alerts?)?)$',
  caseSensitive: false,
);

bool _isBank(String sender) =>
    _bankNames.hasMatch(sender) ||
    bankSenders.any((s) => s.address == emailAddress(sender));

/// The part of the notification about the payment, for the SMS parser. Null
/// when it is not from a known bank or not a payment; nothing is kept then.
/// [text] is the subject on the first line, then the start of the email.
String? readMailNotification({required String sender, required String text}) {
  if (!_isBank(sender.trim())) return null;
  final lines = text.trim().split('\n');
  final subject = lines.first.trim();
  final start = lines.skip(1).join(' ').trim();

  // A subject about an OTP, an offer or a declined payment settles it.
  final reason = parseSms(subject).ignoreReason;
  if (reason != null && reason != IgnoreReason.notTransaction) return null;

  // The whole layout has the shop's name too, when the preview is long enough.
  for (final bank in bankSenders) {
    final whole = readBankEmail(
      from: bank.address,
      subject: subject,
      body: start,
    );
    if (whole != null) return whole.line;
  }
  // An offer can also say "Rs 500" and "purchase". A payment names the card,
  // the account or a reference number.
  for (final part in [subject, start]) {
    final p = parseSms(part);
    if (p.isTransaction && (p.lastDigits != null || p.referenceNo != null)) {
      return part;
    }
  }
  return null;
}
