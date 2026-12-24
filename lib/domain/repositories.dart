/// What screens and the SMS path may ask of the data layer. The Drift
/// implementations are in lib/data/.
library;

import '../core/money.dart';
import 'models.dart';

abstract interface class CategoryRepository {
  /// Active categories in display order.
  Stream<List<Category>> watchActive();
  Future<List<Category>> active();
}

abstract interface class AccountRepository {
  Future<Account> cash();
}

/// What happened to an incoming SMS.
sealed class SmsSaveResult {
  const SmsSaveResult();
}

/// The same message was already saved, so nothing was done.
final class SmsDuplicate extends SmsSaveResult {
  const SmsDuplicate();
}

/// Saved, but it is not a payment (OTP, promotion and so on).
final class SmsNotTransaction extends SmsSaveResult {
  const SmsNotTransaction();
}

/// Saved, and a pending transaction was created.
final class SmsPending extends SmsSaveResult {
  const SmsPending(this.transaction, {this.suggestedCategory});

  final MoneyTransaction transaction;
  final Category? suggestedCategory;
}

abstract interface class TransactionRepository {
  /// Saves a cash expense that is already sorted.
  Future<MoneyTransaction> addCashExpense({
    required Money amount,
    required String categoryId,
    required String whatFor,
    required DateTime occurredAt,
  });

  /// Saves an incoming SMS and, when it is a payment, a pending transaction.
  /// [sentAt] comes from the SMS itself, so the same message read twice is
  /// recognised.
  Future<SmsSaveResult> saveSms({
    required String sender,
    required String body,
    required DateTime sentAt,
    required DateTime receivedAt,
  });

  /// The user picked a category for a pending transaction.
  Future<void> sortInto(String transactionId, String categoryId);

  /// Money in: marked as seen. It has no category and is never spending.
  Future<void> markIncomeSorted(String transactionId);

  Future<MoneyTransaction?> byId(String id);

  Stream<MoneyTransaction?> watchById(String id);

  /// The SMS text a transaction came from, to show on the Sort screen.
  /// Stays on this phone.
  Future<String?> smsBodyFor(String transactionId);

  /// Sum of `my_share_paise` for sorted expenses in the local calendar month
  /// that contains [anyDayInMonth]. Pending payments are left out.
  Stream<Money> watchSpentInMonth(DateTime anyDayInMonth);

  /// Pending transactions, newest first.
  Stream<List<MoneyTransaction>> watchPending();

  /// Sorted transactions, newest first.
  Stream<List<MoneyTransaction>> watchRecent({int limit = 20});

  /// Received bank SMS, newest first, for the Sort tab's test list.
  Stream<List<SmsInboxItem>> watchSmsInbox({int limit = 50});
}
