import 'dart:convert';

import 'package:crypto/crypto.dart';

/// What the directory and requests are filed under instead of the email
/// itself. firebase/firestore.rules makes the same key.
String emailKey(String email) =>
    sha256.convert(utf8.encode(email.trim().toLowerCase())).toString();
