/// What screens and the SMS path may ask of the data layer. The Drift
/// implementations are in lib/data/.
library;

import '../core/money.dart';
import 'models.dart';
import 'shared.dart';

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
  const SmsPending(
    this.transaction, {
    this.suggestedCategory,
    this.possibleDuplicate,
    this.hint = SortHint.none,
  });

  final MoneyTransaction transaction;
  final Category? suggestedCategory;

  /// Set when an earlier payment looks like the same one. The app asks.
  final MoneyTransaction? possibleDuplicate;
  final SortHint hint;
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

  /// "Not an expense". A transfer or card bill keeps the amount but counts
  /// nothing as spending. When [partnerId] is the other half (the money
  /// arriving in the other account), that half is set aside so the transfer
  /// is not counted twice.
  Future<void> markNotExpense(
    String transactionId,
    NotExpenseKind kind, {
    String? partnerId,
  });

  /// "Same payment": this one is a second message about an earlier payment.
  Future<void> markDuplicate(String transactionId);

  /// Links a refund to the payment it gives back for. The refund takes the
  /// user's part of it off that payment's category.
  Future<void> linkRefund(String refundId, String originalId);

  /// Saves "Always use [categoryId] for [merchant]".
  Future<void> saveMerchantRule(String merchant, String categoryId);

  /// Everything the Sort screen shows for one waiting payment.
  Future<SortDetails?> sortDetails(String transactionId);

  // ---- Sharing (step 5) ---------------------------------------------------

  /// "Save split" on one of my own payments: it now belongs to a shared
  /// expense, and only [myShare] counts as my spending.
  Future<void> linkSplit(
    String transactionId, {
    required String groupId,
    required String expenseId,
    required Money myShare,
    required String categoryId,
  });

  /// Keeps the local row for a shared expense in step with Firestore:
  /// a friend's payment with a share for me becomes a waiting payment; a
  /// change updates my share; a deletion sets it aside. [myIds] is my uid
  /// and any guest ids I have claimed.
  Future<void> syncSharedExpense(
    SharedExpense expense, {
    required Set<String> myIds,
    required String payerName,
  });

  /// Keeps the local row for a settle-up in step. Never spending (rule 4).
  Future<void> syncSettlement(
    Settlement settlement, {
    required Set<String> myIds,
    required String otherName,
  });

  /// A bank SMS that is the money of a recorded settle-up: the SMS row
  /// becomes the settle-up (not spending) and the duplicate record is set
  /// aside.
  Future<void> linkSettleUp(String smsTransactionId, String settlementRowId);

  Future<MoneyTransaction?> byId(String id);

  Stream<MoneyTransaction?> watchById(String id);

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
