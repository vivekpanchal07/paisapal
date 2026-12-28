/// Payment emails from banks (step 9). Screens see only this; Gmail itself is
/// in lib/data/gmail/.
library;

/// What is left of a bank's email about a payment.
class BankMail {
  const BankMail({
    required this.sender,
    required this.line,
    required this.arrivedAt,
    this.paidAt,
  });

  final String sender;

  /// One line about the payment. The email itself is not kept.
  final String line;

  /// UTC.
  final DateTime arrivedAt;

  /// UTC. Null when the email does not give the time.
  final DateTime? paidAt;
}

abstract interface class BankMailRepository {
  /// Payments in mail from [senders] that arrived after [since], oldest
  /// first. With [ask], Google may ask the user for access. Throws
  /// [BankMailException].
  Future<List<BankMail>> payments(
    List<String> senders,
    DateTime since, {
    bool ask = false,
  });

  /// Asks for access to read mail. False when the user said no.
  Future<bool> askAccess();
}

/// [message] is for the user. It never holds anything from a mail.
class BankMailException implements Exception {
  const BankMailException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Kept on this phone only, not in backups.
class GmailSettings {
  const GmailSettings({
    this.on = false,
    this.startedAt,
    this.checkedTo,
    this.off = const {},
  });

  final bool on;

  /// When it was turned on (UTC). Older mail is not added.
  final DateTime? startedAt;

  /// Mail up to here was read (UTC).
  final DateTime? checkedTo;

  /// Bank addresses the user switched off.
  final Set<String> off;

  GmailSettings copyWith({bool? on, DateTime? checkedTo, Set<String>? off}) =>
      GmailSettings(
        on: on ?? this.on,
        startedAt: startedAt,
        checkedTo: checkedTo ?? this.checkedTo,
        off: off ?? this.off,
      );
}

abstract interface class GmailSettingsStore {
  Future<GmailSettings> load();
  Future<void> save(GmailSettings settings);
}
