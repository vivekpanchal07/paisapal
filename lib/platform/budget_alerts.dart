import 'dart:ui';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../domain/budget_math.dart';
import '../domain/budgets.dart';
import 'notifications.dart';

/// Sends the 80% / 100% and "only the kept-aside money is left" alerts that
/// are newly due. The repository records each as sent, so this can run after
/// every change, in any engine, without sending one twice.
Future<void> sendDueBudgetAlerts(BudgetRepository budgets, DateTime now) async {
  final due = await budgets.takeDueAlerts(now);
  final plugin = FlutterLocalNotificationsPlugin();
  for (final alert in due) {
    final (id, title, body) = _text(alert, now);
    await plugin.show(
      id: id,
      title: title,
      body: body,
      payload: SortNotifications.routePayload('/budgets'),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'budget_alerts',
          'Budget alerts',
          channelDescription: 'Once at 80% and once at 100% of a budget.',
          importance: Importance.high,
          priority: Priority.high,
          color: Color(0xFFFF7A45),
        ),
      ),
    );
  }
}

(int, String, String) _text(DueAlert alert, DateTime now) {
  switch (alert) {
    case BudgetAlertDue(
      :final name,
      :final threshold,
      :final use,
      :final isTotal,
    ):
      final days = daysLeftIncludingToday(now);
      final when = isTotal
          ? 'for ${days == 1 ? 'the last day' : '$days days'}'
          : 'this month';
      final title = threshold == 100
          ? (isTotal ? 'Monthly budget used up' : '$name budget used up')
          : (isTotal ? 'Monthly budget over 80%' : '$name is over 80%');
      final body = use.state == BudgetState.full && use.spent > use.limit
          ? '${(use.spent - use.limit).format()} over $when.'
          : '${use.left.format()} left $when.';
      return (_idFor(alert.budgetId, threshold), title, body);
    case AccountAlertDue(:final name, :final use):
      return (
        _idFor(alert.accountBudgetId, 1),
        name,
        use.used > use.amount
            ? '${(use.used - use.amount).format()} over this month\'s amount.'
            : 'Only the kept-aside ${(use.amount - use.used).format()} is left '
                  'this month.',
      );
  }
}

/// A notification id from the budget's UUID and the threshold.
int _idFor(String uuid, int salt) =>
    (int.parse(uuid.replaceAll('-', '').substring(0, 6), radix: 16) << 4) +
    salt % 16;
