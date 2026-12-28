import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../data/database.dart';
import '../data/drift_repositories.dart';
import 'incoming_sms.dart';
import 'notifications.dart';

/// Started by android/.../SmsDartRunner.kt when an SMS or a payment
/// notification arrives, with no
/// screen. Takes the messages, handles each one, and always says "done" so
/// Android can stop the app again.
@pragma('vm:entry-point')
Future<void> smsReceivedMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  const channel = MethodChannel('paisapal/sms_background');
  AppDatabase? db;

  try {
    await SortNotifications.init();
    final messages =
        await channel.invokeListMethod<Map<Object?, Object?>>('takeMessages') ??
        const [];
    db = AppDatabase();
    final transactions = DriftTransactionRepository(db);

    for (final message in messages) {
      final sender = message['sender'];
      final body = message['body'];
      final sentAt = message['sentAt'];
      final receivedAt = message['receivedAt'];
      final app = message['app'];
      final title = message['title'];
      if (sender is! String ||
          body is! String ||
          sentAt is! int ||
          receivedAt is! int) {
        continue;
      }
      try {
        await handleIncomingSms(
          transactions: transactions,
          sender: sender,
          body: body,
          sentAt: DateTime.fromMillisecondsSinceEpoch(sentAt, isUtc: true),
          receivedAt: DateTime.fromMillisecondsSinceEpoch(
            receivedAt,
            isUtc: true,
          ),
          app: app is String ? app : null,
          title: title is String ? title : '',
        );
      } catch (_) {
        // Skip this message and carry on with the rest. Nothing is printed,
        // because an error could include the message text.
      }
    }
  } finally {
    // Close before saying done: Android may stop the engine right after.
    await db?.close();
    await channel.invokeMethod('done');
  }
}
