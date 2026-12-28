import 'package:permission_handler/permission_handler.dart';

import 'platform_bridge.dart';

class PermissionState {
  const PermissionState({required this.sms, required this.notifications});

  final PermissionStatus sms;
  final PermissionStatus notifications;

  bool get smsGranted => sms.isGranted;

  /// Android will not show the request again; only Settings can change it.
  bool get smsPermanentlyDenied => sms.isPermanentlyDenied;
  bool get notificationsGranted => notifications.isGranted;
  bool get allGranted => smsGranted && notificationsGranted;
}

/// SMS and notification permission.
///
/// SMS is two Android permissions: receiving new messages, which the app
/// cannot do without, and reading the inbox, which only finds missed ones.
class AppPermissions {
  const AppPermissions([this._bridge = const PlatformBridge()]);

  final PlatformBridge _bridge;

  Future<PermissionState> status() async => PermissionState(
    // Versions before 1.1.1 only asked to receive. That still counts as
    // allowed, so an update does not send anyone back to the set-up screen.
    sms: (await _bridge.smsAccess()).receive
        ? PermissionStatus.granted
        : await Permission.sms.status,
    notifications: await Permission.notification.status,
  );

  /// Asks for whatever is missing, notifications first.
  Future<PermissionState> request() async {
    if (!await Permission.notification.isGranted) {
      await Permission.notification.request();
    }
    if (!await Permission.sms.isGranted) await Permission.sms.request();
    return status();
  }

  /// Whether the inbox can be read. After an update from a version that only
  /// received SMS, Android normally adds this without showing a question.
  Future<bool> ensureSmsRead() async {
    final access = await _bridge.smsAccess();
    if (access.read) return true;
    if (!access.receive) return false;
    await Permission.sms.request();
    return (await _bridge.smsAccess()).read;
  }
}
