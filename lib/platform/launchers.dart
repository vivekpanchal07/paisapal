import 'package:url_launcher/url_launcher.dart';

import '../core/money.dart';

/// Opens other apps: a UPI app to pay, and WhatsApp to remind or invite.
/// Screens reach this through a provider, so tests can replace it.
class Launchers {
  const Launchers();

  /// Opens a UPI app with the amount filled in. False if none opened. The
  /// app never assumes the payment went through (features.md).
  Future<bool> payByUpi({
    required String upiId,
    required String name,
    required Money amount,
    required String note,
  }) {
    final rupees =
        '${amount.paise ~/ 100}.'
        '${(amount.paise % 100).toString().padLeft(2, '0')}';
    final uri = Uri(
      scheme: 'upi',
      host: 'pay',
      queryParameters: {
        'pa': upiId,
        'pn': name,
        'am': rupees,
        'cu': 'INR',
        'tn': note,
      },
    );
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  /// Opens WhatsApp with [text] ready; the user picks the chat.
  Future<bool> whatsApp(String text) => launchUrl(
    Uri.https('wa.me', '/', {'text': text}),
    mode: LaunchMode.externalApplication,
  );
}

/// "Hi Aarav, a reminder from PaisaPal: you owe me ₹1,240 for Goa trip."
String reminderText({
  required String friendName,
  required Money amount,
  required String groupName,
  String? myUpiId,
}) {
  final pay = myUpiId == null ? '' : ' You can pay me by UPI at $myUpiId.';
  return 'Hi $friendName, a reminder from PaisaPal: you owe me '
      '${amount.format()} for $groupName.$pay';
}

String friendCodeText({required String code}) =>
    "Let's split bills on PaisaPal. Open the app, go to Split, tap "
    '"I have a code from a friend" and enter $code. The code works for 7 days.';

String inviteText({required String groupName, required String code}) =>
    'Join my group "$groupName" on PaisaPal. Open the app, go to Split, '
    'tap "I have a code" and enter $code. The code works for 7 days.';
