/// Apps whose payment notifications PaisaPal can read (design 48). Package
/// names checked on Google Play in December 2026. Each one must also be in
/// `<queries>` of AndroidManifest.xml, or Android hides that it is installed.
library;

enum PaymentAppKind { bank, upi, email }

class PaymentApp {
  const PaymentApp(this.package, this.name, this.kind);

  final String package;
  final String name;

  final PaymentAppKind kind;

  /// Bank apps start switched on, the others off.
  bool get startsOn => kind == PaymentAppKind.bank;
}

/// Its notifications are read by lib/sms/mail_notification.dart first.
const gmailApp = 'com.google.android.gm';

const paymentApps = [
  PaymentApp('com.axis.mobile', 'Axis Bank', PaymentAppKind.bank),
  PaymentApp('com.hdfcbank.android.now', 'HDFC Bank', PaymentAppKind.bank),
  PaymentApp('indwin.c3.shareapp', 'slice', PaymentAppKind.bank),
  PaymentApp(
    'com.google.android.apps.nbu.paisa.user',
    'Google Pay',
    PaymentAppKind.upi,
  ),
  PaymentApp('com.phonepe.app', 'PhonePe', PaymentAppKind.upi),
  PaymentApp(gmailApp, 'Gmail', PaymentAppKind.email),
];

/// "Axis Bank" for its package name; null for an app not in the list.
String? paymentAppName(String? package) =>
    paymentApps.where((a) => a.package == package).firstOrNull?.name;
