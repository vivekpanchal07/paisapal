/// Reads payment emails from banks. Pure Dart: no Flutter imports here.
///
/// An email is long and its footer mentions OTPs and offers, so the SMS rules
/// would skip it. Each bank's layout is read here and turned into one short
/// line that the SMS parser understands. Only that line is kept; the rest of
/// the email is dropped.
library;

class BankEmail {
  const BankEmail({required this.line, this.at});

  /// "INR 450 spent on Axis Bank Credit Card XX4821 at SPICE COURT on
  /// 22-12-2026"
  final String line;

  /// When the payment was made (UTC), if the email gives the time. Otherwise
  /// the time the email arrived is used.
  final DateTime? at;
}

class BankSender {
  const BankSender(this.name, this.address, this._read);

  final String name;
  final String address;
  final BankEmail? Function(String subject, String text) _read;
}

/// The only senders read. The address must match exactly.
const bankSenders = [
  BankSender('Axis Bank', 'alerts@axis.bank.in', _axisCard),
  BankSender('slice', 'noreply@slice.bank.in', _slice),
];

/// The address in a From header: `Axis Bank Alerts <alerts@axis.bank.in>`.
String emailAddress(String from) =>
    (RegExp(r'<([^<>]+)>\s*$').firstMatch(from)?.group(1) ?? from)
        .trim()
        .toLowerCase();

/// Null when it is not a payment, or a layout not known yet. [from] is the
/// address alone or a whole From header. [body] may be HTML or plain text.
BankEmail? readBankEmail({
  required String from,
  required String subject,
  required String body,
}) {
  final address = emailAddress(from);
  return bankSenders
      .where((s) => s.address == address)
      .firstOrNull
      ?._read(subject, emailText(body));
}

/// The words of an HTML or plain text email, on one line.
String emailText(String body) => body
    .replaceAll(
      RegExp(
        r'<(style|script|head)\b[^>]*>.*?</\1\s*>|<!--.*?-->',
        caseSensitive: false,
        dotAll: true,
      ),
      ' ',
    )
    .replaceAll(RegExp(r'</?[a-z][^<>]*>', caseSensitive: false), ' ')
    .replaceAll(RegExp(r'&nbsp;|&#160;|&zwnj;', caseSensitive: false), ' ')
    .replaceAll(RegExp(r'&#8377;|&#x20b9;', caseSensitive: false), '₹')
    .replaceAll(RegExp(r'&#0?39;|&apos;|&rsquo;', caseSensitive: false), "'")
    .replaceAll(RegExp(r'&quot;', caseSensitive: false), '"')
    .replaceAll(RegExp(r'&amp;', caseSensitive: false), '&')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

RegExp _re(String pattern) => RegExp(pattern, caseSensitive: false);

const _amount = r'([\d,]+(?:\.\d{1,2})?)';

// ---- Axis Bank card --------------------------------------------------------

/// Both layouts seen in 2026: "Transaction amount (INR): INR 450.00" on one
/// line, and labels with the value under them.
final _axis = _re(
  r'transaction amount\s*(?:\(inr\))?\s*:\s*inr\s*'
  '$_amount'
  r'\s*merchant name\s*:\s*(.+?)\s*'
  r'axis bank (credit|debit) card no\.?\s*:?\s*[x*]*(\d{3,6})\s*'
  r'date (?:and|&) time\s*:\s*'
  r'(\d{2})-(\d{2})-(\d{4}),?\s+(\d{2}):(\d{2})(?::(\d{2}))?',
);

/// Money that did not leave, or came back. Not seen yet, so not guessed at.
final _notSpent = _re(
  r'\b(declined|failed|unsuccessful|refund(ed)?|reversed|reversal|credited)\b',
);

BankEmail? _axisCard(String subject, String text) {
  final m = _axis.firstMatch(text);
  if (m == null) return null;
  if (_notSpent.hasMatch('$subject ${text.substring(0, m.start)}')) return null;
  int n(int group) => int.parse(m.group(group) ?? '0');
  final kind = m.group(3)!.toLowerCase() == 'debit' ? 'Debit' : 'Credit';
  return BankEmail(
    line:
        'INR ${m.group(1)} spent on Axis Bank $kind Card XX${m.group(4)} at '
        '${m.group(2)} on ${m.group(5)}-${m.group(6)}-${m.group(7)}',
    // Written in Indian time, wherever the phone is.
    at: DateTime.utc(
      n(7),
      n(6),
      n(5),
      n(8),
      n(9),
      n(10),
    ).subtract(const Duration(hours: 5, minutes: 30)),
  );
}

// ---- slice -----------------------------------------------------------------

final _sliceUpi = _re(
  '(?:₹|rs\\.?|inr)\\s*$_amount'
  r'\s*debited from your slice account\s*[x*]*(\d{3,6})\s*via upi\.?\s*'
  r'transaction date\s*(\d{1,2}-[a-z]{3}-\d{2,4})\s*'
  r'to\s+(.+?)\s*rrn\s*(\d{6,})',
);

BankEmail? _slice(String subject, String text) {
  final m = _sliceUpi.firstMatch(text);
  if (m == null) return null;
  return BankEmail(
    line:
        '₹${m.group(1)} debited from your slice account XX${m.group(2)} to '
        '${m.group(4)} on ${m.group(3)} via UPI. RRN ${m.group(5)}',
  );
}
