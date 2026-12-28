import 'package:flutter/services.dart';

/// Facts about the phone, from android/.../MainActivity.kt.
class PhoneInfo {
  const PhoneInfo({
    required this.sdkInt,
    required this.manufacturer,
    required this.hasAutoStartScreen,
    required this.debuggable,
  });

  final int sdkInt;
  final String manufacturer;

  /// Xiaomi, Oppo, Vivo, Realme and similar: they block background start-up.
  final bool hasAutoStartScreen;

  /// True for debug builds. The phone-number test switch only works then.
  final bool debuggable;

  /// Android 13 and later can block SMS permission for apps installed from
  /// a file ("restricted settings").
  bool get mayRestrictSms => sdkInt >= 33;
}

/// One message from the phone's SMS inbox.
class InboxSms {
  const InboxSms({
    required this.sender,
    required this.body,
    required this.sentAt,
    required this.receivedAt,
  });

  final String sender;
  final String body;
  final DateTime sentAt;
  final DateTime receivedAt;
}

/// A payment notification kept by the notification test (step 7).
class SeenNotification {
  const SeenNotification({
    required this.appName,
    required this.appId,
    required this.title,
    required this.text,
    required this.at,
  });

  final String appName;

  /// Android's package name, such as `com.phonepe.app`.
  final String appId;
  final String title;
  final String text;
  final DateTime at;
}

class PlatformBridge {
  const PlatformBridge();

  static const _channel = MethodChannel('paisapal/platform');

  Future<PhoneInfo> info() async {
    final map = await _channel.invokeMapMethod<String, Object?>('info') ?? {};
    return PhoneInfo(
      sdkInt: map['sdkInt'] as int? ?? 0,
      manufacturer: map['manufacturer'] as String? ?? '',
      hasAutoStartScreen: map['hasAutoStartScreen'] as bool? ?? false,
      debuggable: map['debuggable'] as bool? ?? false,
    );
  }

  Future<bool> acceptPhoneSenders() async =>
      await _channel.invokeMethod<bool>('getAcceptPhoneSenders') ?? false;

  Future<void> setAcceptPhoneSenders(bool value) =>
      _channel.invokeMethod('setAcceptPhoneSenders', value);

  /// Returns false when the phone has no auto-start screen and the app's
  /// settings were opened instead.
  Future<bool> openAutoStartSettings() async =>
      await _channel.invokeMethod<bool>('openAutoStartSettings') ?? false;

  Future<void> openAppSettings() => _channel.invokeMethod('openAppSettings');

  /// Which SMS permissions Android has given.
  Future<({bool receive, bool read})> smsAccess() async {
    final map = await _channel.invokeMapMethod<String, bool>('smsAccess') ?? {};
    return (receive: map['receive'] ?? false, read: map['read'] ?? false);
  }

  /// When the inbox was last checked for missed bank SMS. Null before the
  /// first check. Kept on this phone.
  Future<DateTime?> lastSmsCheck() async {
    final ms = await _channel.invokeMethod<int>('getLastSmsCheck');
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms).toUtc();
  }

  Future<void> setLastSmsCheck(DateTime at) =>
      _channel.invokeMethod('setLastSmsCheck', at.millisecondsSinceEpoch);

  /// Bank SMS that arrived in this time, oldest first. The same senders the
  /// SMS receiver accepts.
  Future<List<InboxSms>> readSms(DateTime from, DateTime until) async {
    final rows =
        await _channel.invokeListMethod<Map<Object?, Object?>>('readSms', {
          'from': from.millisecondsSinceEpoch,
          'until': until.millisecondsSinceEpoch,
        }) ??
        const [];
    DateTime time(Object? ms) =>
        DateTime.fromMillisecondsSinceEpoch(ms! as int, isUtc: true);
    return [
      for (final r in rows)
        InboxSms(
          sender: r['sender']! as String,
          body: r['body']! as String,
          sentAt: time(r['sentAt']),
          receivedAt: time(r['receivedAt']),
        ),
    ];
  }

  // ---- Payment notifications of other apps ---------------------------------

  Future<bool> notificationAccess() async =>
      await _channel.invokeMethod<bool>('notificationAccess') ?? false;

  Future<void> openNotificationAccess() =>
      _channel.invokeMethod('openNotificationAccess');

  /// Package names of the apps to read. Null before the first choice.
  Future<List<String>?> chosenApps() =>
      _channel.invokeListMethod<String>('chosenApps');

  Future<void> chooseApps(List<String> packages) =>
      _channel.invokeMethod('chooseApps', packages);

  /// Of [packages], the ones on this phone.
  Future<List<String>> installedApps(List<String> packages) async =>
      await _channel.invokeListMethod<String>('installedApps', packages) ??
      const [];

  // ---- Notification test (step 7), only in a test build --------------------

  /// Keeps payment notifications of all apps for a week.
  Future<void> startNotificationTest() =>
      _channel.invokeMethod('startNotificationTest');

  /// Newest first. Kept on this phone for a week.
  Future<List<SeenNotification>> testNotifications() async {
    final rows =
        await _channel.invokeListMethod<Map<Object?, Object?>>(
          'testNotifications',
        ) ??
        const [];
    return [
      for (final r in rows)
        SeenNotification(
          appName: r['name']! as String,
          appId: r['app']! as String,
          title: r['title']! as String,
          text: r['text']! as String,
          at: DateTime.fromMillisecondsSinceEpoch(r['at']! as int),
        ),
    ];
  }

  Future<void> clearTestNotifications() =>
      _channel.invokeMethod('clearTestNotifications');
}
