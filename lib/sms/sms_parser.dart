/// Reads Indian bank, UPI and card SMS. Pure Dart: no Flutter imports here.
///
/// The parser never stores or prints the message. It only returns what it
/// found.
library;

import '../core/money.dart';
import 'parsed_sms.dart';

export 'parsed_sms.dart';

ParsedSms parseSms(String body) {
  final text = body.replaceAll(RegExp(r'\s+'), ' ').trim();

  if (_otp.hasMatch(text)) return const ParsedSms.ignored(IgnoreReason.otp);
  if (_request.hasMatch(text)) {
    return const ParsedSms.ignored(IgnoreReason.paymentRequest);
  }
  if (_upcoming.hasMatch(text)) {
    return const ParsedSms.ignored(IgnoreReason.upcoming);
  }
  // "Rs 450 reversed to your A/c for failed txn" is money back, not a failure.
  if (_failed.hasMatch(text) && !_refund.hasMatch(text)) {
    return const ParsedSms.ignored(IgnoreReason.failed);
  }
  if (_promotion.hasMatch(text)) {
    return const ParsedSms.ignored(IgnoreReason.promotion);
  }

  final kind = _direction(text);
  final amount = kind == null ? null : _amount(text);
  if (kind == null || amount == null) {
    return const ParsedSms.ignored(IgnoreReason.notTransaction);
  }

  final channel = _channel(text);
  return ParsedSms.transaction(
    kind: kind,
    amountPaise: amount,
    merchant: channel == PayChannel.atm ? 'ATM' : _merchant(text, kind),
    lastDigits: _firstGroup(_lastDigits, text),
    referenceNo: _firstGroup(_reference, text),
    date: _date(text),
    channel: channel,
    hint: _hint(text, kind),
  );
}

// ---- Hints -------------------------------------------------------------

final _cardBill = _re(
  r'(credit\s*card\s*(bill\s*)?payment|card\s*bill|'
  r'towards\s+(your\s+)?([a-z]+\s+){0,3}credit\s*card|'
  r'payment\s+(of\s+(\S+\s+){1,2})?received\s+(on|towards|for)\s+(your\s+)?'
  r'([a-z]+\s+){0,3}card)',
);
final _refund = _re(r'\b(refund(ed)?|reversed|reversal)\b');

SmsHint _hint(String text, SmsKind kind) {
  if (_cardBill.hasMatch(text)) return SmsHint.cardBill;
  if (kind == SmsKind.credit && _refund.hasMatch(text)) return SmsHint.refund;
  return SmsHint.none;
}

RegExp _re(String pattern) => RegExp(pattern, caseSensitive: false);

// ---- Messages that are not transactions --------------------------------

final _otp = _re(r'\b(otp|one[- ]time password|verification code)\b');
final _request = _re(
  r'\b(has requested|requested money|collect request|is requesting|'
  r'payment request)\b',
);
final _upcoming = _re(
  r'\b(will be (auto[- ]?)?debited|will be deducted|'
  r'will be (reversed|refunded|credited)|minimum amount due|'
  r'total amount due|due on|due date|is due)\b',
);
final _failed = _re(
  r'\b(failed|declined|unsuccessful|could not be processed)\b',
);
final _promotion = _re(
  r'(\bpre-?approved\b|\bapply now\b|\bt&c\b|\boffers?\b|\bwin\b|\bwon\b|'
  r'\bvouchers?\b|\bcoupons?\b|\blucky\b)',
);

// ---- Direction ---------------------------------------------------------

final _debitWord = _re(
  r'\b(debited|spent|paid|withdrawn|sent|purchase|deducted|debit(?! card))\b',
);
final _creditWord = _re(
  r'\b(credited|received|deposited|refund(ed)?|reversed|credit(?! card))\b',
);

/// The first money word in the message decides. "debited ...; X credited"
/// is a debit.
SmsKind? _direction(String text) {
  final debit = _debitWord.firstMatch(text)?.start;
  final credit = _creditWord.firstMatch(text)?.start;
  if (debit == null && credit == null) return null;
  if (credit == null) return SmsKind.debit;
  if (debit == null) return SmsKind.credit;
  return debit < credit ? SmsKind.debit : SmsKind.credit;
}

// ---- Amount ------------------------------------------------------------

const _number = r'(\d[\d,]*(?:\.\d{1,2})?)';

/// "Rs 80", "Rs.80", "INR 80", "INR. 80", "₹80". Rs and INR must be whole
/// words, so "users 500" is not an amount.
final _currencyAmount = _re('(?:\\b(?:rs|inr)\\b\\.?|₹)\\s*$_number');
final _verbAmount = _re('(?:debited|credited) (?:by|for|with) $_number');

/// The few words just before an amount that make it a balance or limit.
final _balanceBefore = _re(r'\b(bal|balance|lmt|limit)\b(\s+is)?[\s.:]*$');

int? _amount(String text) {
  for (final match in _currencyAmount.allMatches(text)) {
    final before = text.substring(0, match.start);
    final recent = before.substring(
      before.length < 16 ? 0 : before.length - 16,
    );
    if (_balanceBefore.hasMatch(recent)) continue;
    return Money.tryParse(match.group(1)!)?.paise;
  }
  final verb = _verbAmount.firstMatch(text);
  return verb == null ? null : Money.tryParse(verb.group(1)!)?.paise;
}

// ---- Merchant ----------------------------------------------------------

const _vpa = r'[\w.\-]+@[a-z]+';

/// A name runs until one of these words or punctuation.
const _nameEnd =
    r'(?=\s+(?:on|via|ref\w*|upi|avl\w*|avbl\w*|bal\w*|using|thru|through|'
    r'dated|info|not|has|have|is|was|been|credited|debited|in|towards|for|'
    r'with|at)\b|[.,;:()]|\s*$)';
const _name = '([a-z&][^.,;:()]*?)$_nameEnd';

final _debitMerchant = [
  _re(r';\s*([^;.]+?)\s+credited'),
  // "UPI/P2M/634512345678/SWIGGY" and "UPI/635742749063/dhruv".
  _re(r'upi/(?:p2[am]/)?\d+/([^/]+?)(?=/|\s+not you|\.|,|\s*$)'),
  _re('\\btrf to\\s+($_vpa|[a-z&][^.,;:()]*?)$_nameEnd'),
  _re('\\bat\\s+$_name'),
  _re('\\bto\\s+(?:vpa\\s+)?($_vpa)'),
  _re('\\bto\\s+$_name'),
];

final _creditMerchant = [
  _re(r'upi/(?:p2[am]/)?\d+/([^/]+?)(?=/|\s+not you|\.|,|\s*$)'),
  _re('\\b(?:from|by)\\s+(?:a/c linked to\\s+)?(?:vpa\\s+)?($_vpa)'),
  _re('\\bfrom\\s+$_name'),
  _re('\\bby\\s+$_name'),
];

/// Names that are really the user's own account or bank, not a merchant.
final _notAName = _re(
  r'^(a/?c|ac|acct|account|your|you|card|bank|the|inr|rs|hdfc bank|sbi|icici bank|'
  r'axis bank|kotak bank|\w+ bank (a/?c|ac|card))\b',
);

String? _merchant(String text, SmsKind kind) {
  final patterns = kind == SmsKind.debit ? _debitMerchant : _creditMerchant;
  for (final pattern in patterns) {
    for (final match in pattern.allMatches(text)) {
      final raw = match.group(1)!.trim();
      if (raw.isEmpty || _notAName.hasMatch(raw)) continue;
      if (RegExp(r'^[\d\s]+$').hasMatch(raw)) continue;
      return _tidyName(raw);
    }
  }
  return null;
}

String _tidyName(String raw) {
  var name = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (name.contains('@')) return name.toLowerCase();
  if (name == name.toUpperCase()) {
    name = name
        .split(' ')
        .map(
          (w) => w.length <= 1
              ? w
              : w[0].toUpperCase() + w.substring(1).toLowerCase(),
        )
        .join(' ');
  }
  return name.length > 40 ? name.substring(0, 40).trim() : name;
}

// ---- Account, reference, date, channel ---------------------------------

final _lastDigits = _re(
  r'(?:a/c|acct|account|\bac\b|card)(?:\s*no\.?)?\s*'
  r'(?:ending\s*(?:with\s*)?)?[x*]*\s*(\d{3,6})\b',
);

final _reference = _re(
  r'(?:upi/(?:p2[am]/)?|(?:upi\s*ref(?:erence)?|ref(?:erence)?|refno|rrn|utr|'
  r'txn\s*id|upi)(?:\s*(?:no|number))?\.?\s*[:#.]?\s*)(\d{6,})',
);

String? _firstGroup(RegExp pattern, String text) =>
    pattern.firstMatch(text)?.group(1);

const _months = {
  'jan': 1,
  'feb': 2,
  'mar': 3,
  'apr': 4,
  'may': 5,
  'jun': 6,
  'jul': 7,
  'aug': 8,
  'sep': 9,
  'oct': 10,
  'nov': 11,
  'dec': 12,
};

final _isoDate = RegExp(r'\b(\d{4})-(\d{2})-(\d{2})');
final _numericDate = RegExp(r'\b(\d{1,2})[-/.](\d{1,2})[-/.](\d{4}|\d{2})\b');
final _wordDate = _re(
  r'\b(\d{1,2})[- ]?(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*'
  r'[- ,]*(\d{4}|\d{2})\b',
);

DateTime? _date(String text) {
  final iso = _isoDate.firstMatch(text);
  if (iso != null) {
    return _validDate(iso.group(1)!, iso.group(2)!, iso.group(3)!);
  }
  final numeric = _numericDate.firstMatch(text);
  if (numeric != null) {
    return _validDate(numeric.group(3)!, numeric.group(2)!, numeric.group(1)!);
  }
  final word = _wordDate.firstMatch(text);
  if (word != null) {
    final month = _months[word.group(2)!.toLowerCase()]!;
    return _validDate(word.group(3)!, '$month', word.group(1)!);
  }
  return null;
}

/// Day first, as Indian banks write it. Two-digit years are 20xx.
DateTime? _validDate(String y, String m, String d) {
  var year = int.parse(y);
  if (year < 100) year += 2000;
  final month = int.parse(m);
  final day = int.parse(d);
  final date = DateTime(year, month, day);
  if (date.year != year || date.month != month || date.day != day) return null;
  return date;
}

final _atm = _re(r'\batm\b');
final _upi = _re(r'(\bupi\b|\bvpa\b|@)');
final _card = _re(r'\bcard\b');
final _netBanking = _re(r'\b(neft|imps|rtgs|net ?banking)\b');

PayChannel? _channel(String text) {
  if (_atm.hasMatch(text)) return PayChannel.atm;
  if (_upi.hasMatch(text)) return PayChannel.upi;
  if (_card.hasMatch(text)) return PayChannel.card;
  if (_netBanking.hasMatch(text)) return PayChannel.netBanking;
  return null;
}
