/// What the parser made of one SMS. Pure Dart: no Flutter imports here.
library;

enum SmsKind { debit, credit, ignored }

/// How the money moved, when the message says so.
enum PayChannel { upi, card, atm, netBanking }

/// Why a message was not treated as a transaction.
enum IgnoreReason {
  otp,
  paymentRequest,
  upcoming,
  failed,
  promotion,
  notTransaction,
}

class ParsedSms {
  const ParsedSms.transaction({
    required this.kind,
    required int this.amountPaise,
    this.merchant,
    this.lastDigits,
    this.referenceNo,
    this.date,
    this.channel,
  }) : ignoreReason = null;

  const ParsedSms.ignored(IgnoreReason this.ignoreReason)
    : kind = SmsKind.ignored,
      amountPaise = null,
      merchant = null,
      lastDigits = null,
      referenceNo = null,
      date = null,
      channel = null;

  final SmsKind kind;
  final IgnoreReason? ignoreReason;

  /// Whole paise. Null only when ignored.
  final int? amountPaise;

  /// Who was paid, or who paid. Null when the message does not say.
  final String? merchant;

  /// Last digits of the account or card.
  final String? lastDigits;
  final String? referenceNo;

  /// The date written in the message (no time). Null when there is none.
  final DateTime? date;
  final PayChannel? channel;

  bool get isTransaction => kind != SmsKind.ignored;

  @override
  String toString() => isTransaction
      ? 'ParsedSms($kind, $amountPaise, merchant: $merchant, '
            'digits: $lastDigits, ref: $referenceNo, date: $date, $channel)'
      : 'ParsedSms(ignored: $ignoreReason)';
}
