/// App models. Pure Dart, and free of Drift and Firebase types, so the data
/// layer can change without touching screens.
library;

import '../core/money.dart';

enum AccountType { bank, cash, card, wallet }

enum TransactionType { expense, income, transfer }

enum TransactionStatus { pending, sorted, ignored }

enum TransactionSource { sms, manual, split, settlement }

enum SmsParseStatus { parsed, notTransaction, failed }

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

  /// The name to show: the merchant, or else the category.
  String get title => merchant.isNotEmpty
      ? merchant
      : (categoryName ??
            (type == TransactionType.income ? 'Money in' : 'Payment'));

  /// True when the user paid more than their own share, as in a split.
  bool get isShared => type == TransactionType.expense && myShare != amount;
}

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
