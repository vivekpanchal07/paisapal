import '../domain/repositories.dart';
import 'notifications.dart';

/// What happens to every bank SMS: save it, and ask about it when it is a
/// payment.
///
/// Used by the SMS receiver and by "Test a message". The text is kept only in
/// the database on this phone. It is never printed or sent.
Future<SmsSaveResult> handleIncomingSms({
  required TransactionRepository transactions,
  required String sender,
  required String body,
  required DateTime sentAt,
  required DateTime receivedAt,
}) async {
  final result = await transactions.saveSms(
    sender: sender,
    body: body,
    sentAt: sentAt,
    receivedAt: receivedAt,
  );
  if (result case SmsPending(:final transaction, :final suggestedCategory)) {
    await SortNotifications.showFor(transaction, suggested: suggestedCategory);
  }
  return result;
}
