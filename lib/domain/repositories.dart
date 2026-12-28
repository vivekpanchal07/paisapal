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

  /// Active ones first, then archived (design 31).
  Stream<List<Category>> watchAll();

  /// A new category at the end. Null when one with that name (any case)
  /// already exists.
  Future<Category?> add(String name);

  /// False when another category already has [name].
  Future<bool> rename(String id, String name);
  Future<void> setArchived(String id, bool archived);

  /// How many payments are in the category, to say what a rename changes.
  Future<int> paymentCount(String id);
}

/// What came of adding or changing an account: it was saved, or [clash] is
/// the account that already has the name or the last digits.
typedef AccountSaved = ({Account? saved, Account? clash});

abstract interface class AccountRepository {
  /// Active ones by name, then archived.
  Stream<List<Account>> watchAll();

  Future<AccountSaved> add({
    required String name,
    required AccountType type,
    String? lastDigits,
  });

  /// The type stays: bank SMS are matched by type and last digits.
  Future<AccountSaved> edit(
    String id, {
    required String name,
    String? lastDigits,
  });

  /// Archived accounts are not offered. Their payments stay, and bank SMS
  /// for them still find them.
  Future<void> setArchived(String id, bool archived);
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
  /// Saves a payment typed in by hand, already sorted. An expense needs
  /// [categoryId]. Money in goes into [accountId]. A transfer goes from
  /// [accountId] to [toAccountId], and one to a credit card is a card bill.
  /// Only an expense counts as spending (rule 4).
  Future<MoneyTransaction> addPayment({
    required TransactionType type,
    required Money amount,
    required String accountId,
    String? toAccountId,
    String? categoryId,
    String whatFor = '',
    required DateTime occurredAt,
  });

  /// A payment already sorted, from a bank SMS or a bill I paid in a group,
  /// that one about to be typed in may be: the same type and amount within a
  /// day, and an account that fits. The app asks before adding a second one.
  /// (A bank SMS still waiting is asked about when it is sorted.)
  ///
  /// [editing] is the typed payment being changed, if any. One already
  /// matched to its own bank SMS is never another payment too.
  Future<MoneyTransaction?> alreadySaved({
    required TransactionType type,
    required Money amount,
    required String accountId,
    String? toAccountId,
    required DateTime occurredAt,
    String? editing,
  });

  /// Saves an incoming SMS and, when it is a payment, a pending transaction.
  /// [sentAt] comes from the SMS itself, so the same message read twice is
  /// recognised. Set [fromInbox] when it was read from the phone's inbox:
  /// some phones store slightly different times there, so the text and the
  /// time it arrived are compared too.
  ///
  /// For a notification, [app] is the package name of the app that showed it.
  /// One that is not a payment is not kept. A message from another place with
  /// the same amount and direction within 10 minutes is the same payment: it
  /// is joined to that one ([undoMerge] takes it apart).
  Future<SmsSaveResult> saveSms({
    required String sender,
    required String body,
    required DateTime sentAt,
    required DateTime receivedAt,
    bool fromInbox = false,
    MessageSource source = MessageSource.sms,
    String? app,
  });

  /// "Undo" on a payment counted once: the message gets a payment of its own,
  /// waiting in Sort.
  Future<void> undoMerge(String messageId);

  /// "Count once" after an undo, while the second payment still waits.
  Future<void> mergeAgain(String messageId);

  /// When the last payment came from [source].
  Stream<DateTime?> watchLastMessage(MessageSource source);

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

  /// "Same payment": this one is a second message about an earlier payment,
  /// or the bank's message about one I typed in. The one I typed in is kept,
  /// with its category, and takes the account from the message. When one of
  /// the two is a bill I added in a group, the payment is kept and becomes
  /// that bill's, so only my share counts.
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

  /// Changes a payment I typed in (designs 30 and 43). Nothing else can
  /// change its amount: an SMS amount comes from the bank. The type stays.
  Future<void> editPayment(
    String id, {
    required Money amount,
    required String accountId,
    String? toAccountId,
    String? categoryId,
    String whatFor = '',
    required DateTime occurredAt,
  });

  /// Removes a payment I typed in. Other rows are set aside instead.
  Future<void> deletePayment(String id);

  /// My own payment a shared bill was split from, if any. Its amount then
  /// comes from the bank and stays fixed.
  Future<MoneyTransaction?> bySharedExpenseId(String expenseId);

  /// My own note on a payment from SMS (design 29).
  Future<void> setNote(String id, String note);

  Stream<MoneyTransaction?> watchById(String id);

  /// Sum of `my_share_paise` for sorted expenses in the local calendar month
  /// that contains [anyDayInMonth]. Pending payments are left out.
  Stream<Money> watchSpentInMonth(DateTime anyDayInMonth);

  /// Pending transactions, newest first.
  Stream<List<MoneyTransaction>> watchPending();

  /// Sorted transactions, newest first; all of them when [limit] is null.
  Stream<List<MoneyTransaction>> watchRecent({int? limit = 20});

  /// Received bank SMS, newest first, for the Sort tab's test list.
  Stream<List<SmsInboxItem>> watchSmsInbox({int limit = 50});
}
