import 'package:paisapal/core/money.dart';
import 'package:paisapal/data/database.dart';
import 'package:paisapal/data/drift_repositories.dart';
import 'package:paisapal/domain/models.dart';

import 'fakes.dart';

/// The account of [type] an app starts with or an SMS made. Read directly, as
/// live queries hang under the widget test clock.
Future<String> accountId(
  AppDatabase db, [
  AccountType type = AccountType.cash,
]) async => (await (db.select(
  db.accounts,
)..where((a) => a.type.equalsValue(type))).get()).first.id;

/// An expense typed in and paid from Cash.
Future<MoneyTransaction> addCashExpense(
  AppDatabase db, {
  required Money amount,
  required String categoryId,
  required String whatFor,
  required DateTime occurredAt,
}) async => DriftTransactionRepository(db, clock: () => fakeNow).addPayment(
  type: TransactionType.expense,
  amount: amount,
  accountId: await accountId(db),
  categoryId: categoryId,
  whatFor: whatFor,
  occurredAt: occurredAt,
);
