import 'package:permission_handler/permission_handler.dart';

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

/// SMS (RECEIVE_SMS only) and notification permission.
class AppPermissions {
  const AppPermissions();

  Future<PermissionState> status() async => PermissionState(
    sms: await Permission.sms.status,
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
}
