/// App models. Pure Dart, and free of Drift and Firebase types, so the data
/// layer can change without touching screens.
library;

import '../core/money.dart';

enum AccountType { bank, cash, card, wallet }

enum TransactionType { expense, income, transfer }

enum TransactionStatus { pending, sorted, ignored }

enum TransactionSource { sms, manual, split, settlement }

enum SmsParseStatus { parsed, notTransaction, failed }

/// Where a bank message was read from.
enum MessageSource { sms, notification, email }

/// One message about a payment, for the Payment screen (design 49).
class PaymentMessage {
  const PaymentMessage({
    required this.id,
    required this.body,
    required this.source,
    required this.receivedAt,
    this.app,
    this.state = MessageState.own,
  });

  final String id;

  /// Stays on this phone.
  final String body;
  final MessageSource source;

  /// Package name of the app that showed the notification.
  final String? app;

  /// UTC.
  final DateTime receivedAt;
  final MessageState state;
}

enum MessageState {
  /// The message that made the payment.
  own,

  /// Has the same reference number, so it is certainly the same payment.
  sameReference,

  /// Counted once because of the amount and time. Can be undone.
  merged,

  /// Undone: it now has a payment of its own, waiting in Sort.
  separate,
}

class Account {
  const Account({
    required this.id,
    required this.name,
    required this.type,
    this.lastDigits,
    this.archived = false,
  });

  final String id;
  final String name;
  final AccountType type;
  final String? lastDigits;
  final bool archived;
}

class Category {
  const Category({
    required this.id,
    required this.name,
    required this.icon,
    required this.sortOrder,
    this.archived = false,
  });

  final String id;
  final String name;
  final String icon;
  final int sortOrder;
  final bool archived;
}

/// One row of the `transactions` table, with its category name when it has
/// one.
class MoneyTransaction {
  const MoneyTransaction({
    required this.id,
    required this.type,
    required this.status,
    required this.amount,
    required this.myShare,
    required this.merchant,
    required this.occurredAt,
    required this.source,
    this.note = '',
    this.accountId,
    this.categoryId,
    this.categoryName,
    this.referenceNo,
    this.toAccountId,
    this.refundOfId,
    this.sharedGroupId,
    this.sharedExpenseId,
  });

  final String id;
  final TransactionType type;
  final TransactionStatus status;

  /// What left or entered the account.
  final Money amount;

  /// What counts as the user's spending. Budgets add this up, never [amount].
  final Money myShare;
  final String merchant;
  final String note;

  /// UTC.
  final DateTime occurredAt;
  final TransactionSource source;
  final String? accountId;
  final String? categoryId;
  final String? categoryName;
  final String? referenceNo;

  /// For a transfer or card bill: where the money went.
  final String? toAccountId;

  /// For a refund: the payment it gives money back for.
  final String? refundOfId;

  bool get isRefund => refundOfId != null;

  /// Set when this payment is part of an expense shared with friends.
  final String? sharedGroupId;

  /// The shared expense's id, or `settlement:{id}` for a settle-up.
  final String? sharedExpenseId;

  bool get isSharedWithFriends => sharedExpenseId != null;
  bool get isSettleUp => source == TransactionSource.settlement;

  /// The name to show: the merchant, or else what kind of row it is.
  String get title {
    if (merchant.isNotEmpty) return merchant;
    if (type == TransactionType.transfer && note.isNotEmpty) return note;
    return categoryName ??
        (type == TransactionType.income ? 'Money in' : 'Payment');
  }

  /// True when the user paid more than their own share, as in a split.
  bool get isShared =>
      type == TransactionType.expense && !isRefund && myShare != amount;
}

/// What "Not an expense" can mean. None of them count as spending.
enum NotExpenseKind {
  /// Money moved between the user's own accounts.
  ownTransfer,

  /// Paying off a credit card.
  cardBill,

  /// Anything else that is not spending. Saved as ignored.
  other,
}

/// Everything the Sort screen needs about one waiting payment.
class SortDetails {
  const SortDetails({
    required this.transaction,
    this.smsBody,
    this.messages = const [],
    this.hint = SortHint.none,
    this.suggested,
    this.fromRule = false,
    this.possibleDuplicate,
    this.transferPartner,
    this.accountName,
    this.partnerAccountName,
    this.refundCandidates = const [],
    this.settleUp,
  });

  final MoneyTransaction transaction;

  /// Stays on this phone.
  final String? smsBody;

  /// Every message about this payment, the one that made it first.
  final List<PaymentMessage> messages;
  final SortHint hint;

  /// The category to pick first: from a merchant rule, else a keyword guess.
  final Category? suggested;

  /// True when [suggested] came from an "Always use …" rule.
  final bool fromRule;

  /// An earlier payment that looks like the same one (same amount and
  /// direction within a few minutes).
  final MoneyTransaction? possibleDuplicate;

  /// The other half of what looks like a transfer between own accounts or a
  /// card bill: same amount, the other direction, another account.
  final MoneyTransaction? transferPartner;
  final String? accountName;
  final String? partnerAccountName;

  /// For a refund: recent payments it could be giving money back for.
  final List<MoneyTransaction> refundCandidates;

  /// A recorded settle-up this bank SMS looks like (same amount, same
  /// direction, within 3 days). Its note names the friend.
  final MoneyTransaction? settleUp;
}

/// What the message's wording suggests, as worked out by the parser.
enum SortHint { none, cardBill, refund }

/// A received bank SMS and the transaction it became, if any. Used by the
/// Sort tab's test list.
class SmsInboxItem {
  const SmsInboxItem({
    required this.smsId,
    required this.receivedAt,
    required this.parseStatus,
    this.transaction,
  });

  final String smsId;

  /// UTC.
  final DateTime receivedAt;
  final SmsParseStatus parseStatus;
  final MoneyTransaction? transaction;
}
