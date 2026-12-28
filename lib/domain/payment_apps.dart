/// Apps whose payment notifications PaisaPal can read (design 48). Package
/// names checked on Google Play in December 2026. Each one must also be in
/// `<queries>` of AndroidManifest.xml, or Android hides that it is installed.
library;

class PaymentApp {
  const PaymentApp(this.package, this.name, {required this.isBank});

  final String package;
  final String name;

  /// Bank apps start switched on, UPI apps off.
  final bool isBank;
}

const paymentApps = [
  PaymentApp('com.axis.mobile', 'Axis Bank', isBank: true),
  PaymentApp('com.hdfcbank.android.now', 'HDFC Bank', isBank: true),
  PaymentApp('indwin.c3.shareapp', 'slice', isBank: true),
  PaymentApp(
    'com.google.android.apps.nbu.paisa.user',
    'Google Pay',
    isBank: false,
  ),
  PaymentApp('com.phonepe.app', 'PhonePe', isBank: false),
];

/// "Axis Bank" for its package name; null for an app not in the list.
String? paymentAppName(String? package) =>
    paymentApps.where((a) => a.package == package).firstOrNull?.name;
