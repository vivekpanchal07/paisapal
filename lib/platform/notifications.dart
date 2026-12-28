import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../data/database.dart';
import '../data/drift_budgets.dart';
import '../data/drift_repositories.dart';
import '../domain/models.dart';
import '../domain/repositories.dart';
import 'budget_alerts.dart';

/// The "Which category?" notification.
abstract final class SortNotifications {
  static final _plugin = FlutterLocalNotificationsPlugin();

  // Same channel as android/.../FallbackNotification.kt.
  static const _channelId = 'bank_messages';
  static const _channelName = 'Bank messages';

  static const _split = 'split';
  static const _more = 'more';
  static const _categoryPrefix = 'cat:';
  static const _duplicate = 'duplicate';
  static const _cardBill = 'card_bill';

  /// Call once in every isolate that shows notifications. [onOpen] is only
  /// needed in the app itself.
  static Future<void> init({void Function(String route)? onOpen}) async {
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_paisapal'),
      ),
      onDidReceiveNotificationResponse: onOpen == null
          ? null
          : (response) => onOpen(_routeFor(response)),
      onDidReceiveBackgroundNotificationResponse:
          onNotificationActionInBackground,
    );
  }

  /// When a notification started the app, the screen to open first.
  static Future<String?> launchRoute() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    final response = details?.notificationResponse;
    if (details?.didNotificationLaunchApp != true || response == null) {
      return null;
    }
    return _routeFor(response);
  }

  static const _routePrefix = 'route:';

  /// A payload that opens [route] when the notification is tapped.
  static String routePayload(String route) => '$_routePrefix$route';

  /// Removes a payment's notification once it is sorted in the app.
  static Future<void> cancelFor(String transactionId) =>
      _plugin.cancel(id: idFor(transactionId));

  /// A small whole number for the notification, made from the UUID.
  static int idFor(String transactionId) =>
      int.parse(transactionId.replaceAll('-', '').substring(0, 7), radix: 16);

  /// The notification for a payment that was just saved: "Which category?",
  /// or a question when it looks like a duplicate, a card bill or a refund.
  static Future<void> showFor(SmsPending result) async {
    final tx = result.transaction;
    final amount = tx.amount.format();
    final merchant = tx.merchant;
    final isExpense = tx.type == TransactionType.expense;
    final suggested = result.suggestedCategory;

    final String title;
    final String body;
    final List<AndroidNotificationAction> actions;
    if (result.possibleDuplicate case final earlier?) {
      title = '$amount again?';
      body = earlier.source != TransactionSource.sms
          ? 'Looks like the payment you added'
                '${earlier.merchant.isEmpty ? '' : ' for ${earlier.merchant}'}.'
          : earlier.merchant.isEmpty
          ? 'Looks like the same payment as a moment ago.'
          : 'Looks like the same payment as ${earlier.merchant}.';
      actions = const [
        AndroidNotificationAction(_duplicate, 'Same payment'),
        AndroidNotificationAction(_more, 'Different', showsUserInterface: true),
      ];
    } else if (result.hint == SortHint.cardBill) {
      title = '$amount card bill?';
      body = 'Paying a credit card bill does not count as spending.';
      actions = const [
        AndroidNotificationAction(_cardBill, 'Card bill'),
        AndroidNotificationAction(_more, 'More', showsUserInterface: true),
      ];
    } else if (result.hint == SortHint.refund) {
      title = merchant.isEmpty
          ? '$amount refund'
          : '$amount refund from $merchant';
      body = 'Which payment was it for?';
      actions = const [
        AndroidNotificationAction(_more, 'Choose', showsUserInterface: true),
      ];
    } else {
      title = isExpense
          ? (merchant.isEmpty ? '$amount paid' : '$amount at $merchant')
          : (merchant.isEmpty ? '$amount received' : '$amount from $merchant');
      body = isExpense ? 'Which category?' : 'Money received. What is it?';
      actions = [
        if (isExpense && suggested != null)
          AndroidNotificationAction(
            '$_categoryPrefix${suggested.id}',
            suggested.name,
          ),
        if (isExpense)
          const AndroidNotificationAction(
            _split,
            'Split',
            showsUserInterface: true,
          ),
        const AndroidNotificationAction(
          _more,
          'More',
          showsUserInterface: true,
        ),
      ];
    }

    await _plugin.show(
      id: idFor(tx.id),
      title: title,
      body: body,
      payload: tx.id,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: 'Asks which category a payment belongs to.',
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.message,
          color: const Color(0xFFFFB31A),
          actions: actions,
        ),
      ),
    );
  }

  static const _missedId = 2;

  /// One notification for everything a check of the inbox found.
  static Future<void> showMissed(int count) => _plugin.show(
    id: _missedId,
    title: count == 1
        ? 'Found 1 missed payment'
        : 'Found $count missed payments',
    body: 'Tap to sort.',
    payload: routePayload('/sort'),
    notificationDetails: const NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: 'Asks which category a payment belongs to.',
        importance: Importance.high,
        priority: Priority.high,
        category: AndroidNotificationCategory.message,
        color: Color(0xFFFFB31A),
      ),
    ),
  );

  /// A tap that opens the app. The notification itself, More and Split all
  /// open the "Which category?" screen for that payment: Split needs a
  /// category first, then "Split it" there.
  static String _routeFor(NotificationResponse r) {
    final id = r.payload;
    if (id != null && id.startsWith(_routePrefix)) {
      return id.substring(_routePrefix.length);
    }
    return id == null || id.isEmpty ? '/sort' : '/sort/$id';
  }
}

/// A button that answers without opening the app: a category, "Same
/// payment" or "Card bill". Runs in its own engine, often while the app is
/// closed.
@pragma('vm:entry-point')
Future<void> onNotificationActionInBackground(NotificationResponse r) async {
  final id = r.payload;
  final action = r.actionId;
  if (id == null || action == null) return;
  const prefix = SortNotifications._categoryPrefix;
  final known =
      action.startsWith(prefix) ||
      action == SortNotifications._duplicate ||
      action == SortNotifications._cardBill;
  if (!known) return;

  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  final db = AppDatabase();
  try {
    final repo = DriftTransactionRepository(db);
    if (action == SortNotifications._duplicate) {
      await repo.markDuplicate(id);
    } else if (action == SortNotifications._cardBill) {
      // Also sets aside the card's "payment received" half, when it is in.
      final details = await repo.sortDetails(id);
      await repo.markNotExpense(
        id,
        NotExpenseKind.cardBill,
        partnerId: details?.transferPartner?.id,
      );
      if (details?.transferPartner case final partner?) {
        await SortNotifications.cancelFor(partner.id);
      }
    } else {
      await repo.sortInto(id, action.substring(prefix.length));
    }
    // A category tap can push a budget past 80% or 100%.
    await SortNotifications.init();
    await sendDueBudgetAlerts(DriftBudgetRepository(db), DateTime.now());
  } finally {
    await db.close();
  }
}
