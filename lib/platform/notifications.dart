import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../data/database.dart';
import '../data/drift_repositories.dart';
import '../domain/models.dart';

/// The "Which category?" notification.
abstract final class SortNotifications {
  static final _plugin = FlutterLocalNotificationsPlugin();

  // Same channel as android/.../FallbackNotification.kt.
  static const _channelId = 'bank_messages';
  static const _channelName = 'Bank messages';

  static const _split = 'split';
  static const _more = 'more';
  static const _categoryPrefix = 'cat:';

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

  /// Removes a payment's notification once it is sorted in the app.
  static Future<void> cancelFor(String transactionId) =>
      _plugin.cancel(id: idFor(transactionId));

  /// A small whole number for the notification, made from the UUID.
  static int idFor(String transactionId) =>
      int.parse(transactionId.replaceAll('-', '').substring(0, 7), radix: 16);

  static Future<void> showFor(
    MoneyTransaction tx, {
    Category? suggested,
  }) async {
    final amount = tx.amount.format();
    final merchant = tx.merchant;
    final isExpense = tx.type == TransactionType.expense;

    final title = isExpense
        ? (merchant.isEmpty ? '$amount paid' : '$amount at $merchant')
        : (merchant.isEmpty ? '$amount received' : '$amount from $merchant');
    final body = isExpense ? 'Which category?' : 'Money received. What is it?';

    final actions = [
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
      const AndroidNotificationAction(_more, 'More', showsUserInterface: true),
    ];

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

  /// A tap that opens the app. The notification itself and More open the
  /// "Which category?" screen for that payment. Split opens the Split tab and
  /// leaves the payment waiting; the split screen comes in step 5.
  static String _routeFor(NotificationResponse r) {
    if (r.actionId == _split) return '/split';
    final id = r.payload;
    return id == null || id.isEmpty ? '/sort' : '/sort/$id';
  }
}

/// A category button. Runs in its own engine, often while the app is closed.
@pragma('vm:entry-point')
Future<void> onNotificationActionInBackground(NotificationResponse r) async {
  final id = r.payload;
  final action = r.actionId;
  if (id == null || action == null) return;
  if (!action.startsWith(SortNotifications._categoryPrefix)) return;

  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  final db = AppDatabase();
  try {
    await DriftTransactionRepository(
      db,
    ).sortInto(id, action.substring(SortNotifications._categoryPrefix.length));
  } finally {
    await db.close();
  }
}
