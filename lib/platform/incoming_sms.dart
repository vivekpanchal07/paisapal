import '../domain/models.dart';
import '../domain/repositories.dart';
import 'notifications.dart';

/// What happens to every bank SMS, and to a payment notification of [app]:
/// save it, and ask about it when it is a new payment.
///
/// Used by the SMS receiver and by "Test a message". The text is kept only in
/// the database on this phone. It is never printed or sent.
Future<SmsSaveResult> handleIncomingSms({
  required TransactionRepository transactions,
  required String sender,
  required String body,
  required DateTime sentAt,
  required DateTime receivedAt,
  String? app,
}) async {
  final result = await transactions.saveSms(
    sender: sender,
    body: body,
    sentAt: sentAt,
    receivedAt: receivedAt,
    source: app == null ? MessageSource.sms : MessageSource.notification,
    app: app,
  );
  if (result is SmsPending) await SortNotifications.showFor(result);
  return result;
}
