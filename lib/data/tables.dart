/// The local tables from docs/database.md. Ids are UUID text, times are UTC,
/// money is whole paise.
library;

import 'package:drift/drift.dart';

import '../domain/models.dart';

@DataClassName('AccountRow')
class Accounts extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get type => textEnum<AccountType>()();
  TextColumn get lastDigits => text().nullable()();
  IntColumn get openingBalancePaise =>
      integer().withDefault(const Constant(0))();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('CategoryRow')
class Categories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get icon => text()();
  IntColumn get sortOrder => integer()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('TransactionRow')
@TableIndex(name: 'transactions_occurred_at', columns: {#occurredAt})
@TableIndex(
  name: 'transactions_category_occurred_at',
  columns: {#categoryId, #occurredAt},
)
@TableIndex(name: 'transactions_status', columns: {#status})
@TableIndex(name: 'transactions_reference_no', columns: {#referenceNo})
class Transactions extends Table {
  TextColumn get id => text()();
  TextColumn get type => textEnum<TransactionType>()();
  TextColumn get status => textEnum<TransactionStatus>()();
  @ReferenceName('transactionsFrom')
  TextColumn get accountId => text().nullable().references(Accounts, #id)();
  @ReferenceName('transactionsTo')
  TextColumn get toAccountId => text().nullable().references(Accounts, #id)();

  /// What left or entered the account.
  IntColumn get amountPaise => integer()();

  /// What counts as spending. Budgets always add up this column.
  IntColumn get mySharePaise => integer()();
  TextColumn get categoryId => text().nullable().references(Categories, #id)();
  TextColumn get merchant => text().withDefault(const Constant(''))();
  TextColumn get note => text().withDefault(const Constant(''))();
  DateTimeColumn get occurredAt => dateTime()();
  TextColumn get source => textEnum<TransactionSource>()();
  TextColumn get referenceNo => text().nullable()();
  TextColumn get smsId => text().nullable().references(SmsMessages, #id)();
  TextColumn get refundOfId =>
      text().nullable().references(Transactions, #id)();
  TextColumn get sharedGroupId => text().nullable()();
  TextColumn get sharedExpenseId => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Bank SMS, kept on this phone only. Never uploaded, logged or sent.
@DataClassName('SmsMessageRow')
class SmsMessages extends Table {
  TextColumn get id => text()();
  TextColumn get sender => text()();
  TextColumn get body => text()();
  DateTimeColumn get receivedAt => dateTime()();
  TextColumn get parseStatus => text().map(const SmsParseStatusConverter())();
  TextColumn get contentHash => text().unique()();
  TextColumn get source =>
      textEnum<MessageSource>().withDefault(const Constant('sms'))();

  /// Package name of the app that showed the notification. Empty for SMS.
  TextColumn get app => text().nullable()();

  /// Set when this message is about a payment another message already made:
  /// the id of that payment. After Undo it stays, and the message also has a
  /// payment of its own, so the two are not taken for the same one again.
  TextColumn get mergedInto => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('MerchantRuleRow')
class MerchantRules extends Table {
  TextColumn get id => text()();
  TextColumn get merchantKey => text().unique()();
  TextColumn get categoryId => text().references(Categories, #id)();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('BudgetRow')
class Budgets extends Table {
  TextColumn get id => text()();

  /// YYYY-MM.
  TextColumn get month => text()();

  /// Empty means the monthly total.
  TextColumn get categoryId => text().nullable().references(Categories, #id)();
  IntColumn get limitPaise => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('BudgetAlertRow')
class BudgetAlerts extends Table {
  TextColumn get budgetId => text().references(Budgets, #id)();

  /// 80 or 100.
  IntColumn get threshold => integer()();
  DateTimeColumn get sentAt => dateTime()();

  @override
  Set<Column> get primaryKey => {budgetId, threshold};
}

/// How much to spend from one account in a month, and how much of it must
/// stay untouched. Added in database version 2.
@DataClassName('AccountBudgetRow')
class AccountBudgets extends Table {
  TextColumn get id => text()();

  /// YYYY-MM.
  TextColumn get month => text()();
  TextColumn get accountId => text().references(Accounts, #id)();
  IntColumn get amountPaise => integer()();
  IntColumn get keepAsidePaise => integer().withDefault(const Constant(0))();

  /// When "only the kept-aside money is left" was sent, once a month.
  DateTimeColumn get alertedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
    {month, accountId},
  ];
}

/// Stored as in docs/database.md: parsed, not_transaction, failed.
class SmsParseStatusConverter extends TypeConverter<SmsParseStatus, String> {
  const SmsParseStatusConverter();

  @override
  SmsParseStatus fromSql(String fromDb) => switch (fromDb) {
    'parsed' => SmsParseStatus.parsed,
    'not_transaction' => SmsParseStatus.notTransaction,
    _ => SmsParseStatus.failed,
  };

  @override
  String toSql(SmsParseStatus value) => switch (value) {
    SmsParseStatus.parsed => 'parsed',
    SmsParseStatus.notTransaction => 'not_transaction',
    SmsParseStatus.failed => 'failed',
  };
}
