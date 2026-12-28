import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/bank_mail.dart';
import '../../domain/shared_repositories.dart';
import '../../sms/bank_email.dart';

/// Reads bank mail straight from Gmail to this phone. Read-only access: it
/// cannot send, change or delete mail. Nothing is logged.
class GmailRepository implements BankMailRepository {
  GmailRepository(this._auth, {http.Client? client})
    : _http = client ?? http.Client();

  final AuthRepository _auth;
  final http.Client _http;

  static const scope = 'https://www.googleapis.com/auth/gmail.readonly';
  static const _api = 'https://gmail.googleapis.com/gmail/v1/users/me/messages';

  @override
  Future<bool> askAccess() async =>
      await _auth.googleAuthHeaders([scope], prompt: true) != null;

  @override
  Future<List<BankMail>> payments(
    List<String> senders,
    DateTime since, {
    bool ask = false,
  }) async {
    if (senders.isEmpty) return const [];
    final headers = await _auth.googleAuthHeaders([scope], prompt: ask);
    if (headers == null) {
      throw const BankMailException(
        'PaisaPal may not read Gmail. Tap Check now to allow it again.',
      );
    }

    final ids = <String>[];
    String? page;
    do {
      final list = await _get(
        Uri.parse(_api).replace(
          queryParameters: {
            'q':
                'from:(${senders.join(' OR ')}) '
                'after:${since.millisecondsSinceEpoch ~/ 1000}',
            'maxResults': '100',
            'pageToken': ?page,
          },
        ),
        headers,
      );
      for (final m in (list['messages'] as List?) ?? const []) {
        ids.add((m as Map)['id'] as String);
      }
      page = list['nextPageToken'] as String?;
    } while (page != null);

    final found = <BankMail>[];
    // Gmail lists the newest first.
    for (final id in ids.reversed) {
      final mail = _read(
        await _get(Uri.parse('$_api/$id?format=full'), headers),
        senders,
      );
      if (mail != null) found.add(mail);
    }
    return found;
  }

  Future<Map<String, dynamic>> _get(
    Uri uri,
    Map<String, String> headers,
  ) async {
    final http.Response r;
    try {
      r = await _http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 30));
    } catch (_) {
      throw const BankMailException(
        'Could not reach Gmail. Check the internet connection.',
      );
    }
    if (r.statusCode != 200) {
      throw BankMailException(gmailErrorMessage(r.statusCode, r.body));
    }
    return jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
  }

  static BankMail? _read(Map<String, dynamic> message, List<String> senders) {
    final payload = message['payload'] as Map?;
    if (payload == null) return null;
    String header(String name) => [
      for (final h in (payload['headers'] as List?) ?? const [])
        if ('${(h as Map)['name']}'.toLowerCase() == name) '${h['value']}',
    ].join('\n');

    // Gmail found that someone else sent it in the bank's name.
    if (header('authentication-results').contains('dmarc=fail')) return null;
    final sender = emailAddress(header('from'));
    if (!senders.contains(sender)) return null;

    final arrived = int.tryParse('${message['internalDate']}');
    if (arrived == null) return null;
    for (final type in ['text/html', 'text/plain']) {
      final body = _part(payload, type);
      if (body == null) continue;
      final email = readBankEmail(
        from: sender,
        subject: header('subject'),
        body: body,
      );
      if (email != null) {
        return BankMail(
          sender: sender,
          line: email.line,
          arrivedAt: DateTime.fromMillisecondsSinceEpoch(arrived, isUtc: true),
          paidAt: email.at,
        );
      }
    }
    return null;
  }

  /// The first part of this type, however deep. Attachments are left alone.
  static String? _part(Map part, String type) {
    final data = (part['body'] as Map?)?['data'];
    if (part['mimeType'] == type && data is String) {
      try {
        return utf8.decode(
          base64Url.decode(base64Url.normalize(data)),
          allowMalformed: true,
        );
      } on FormatException {
        return null;
      }
    }
    for (final p in (part['parts'] as List?) ?? const []) {
      final found = _part(p as Map, type);
      if (found != null) return found;
    }
    return null;
  }
}

/// What to tell the user when Gmail refuses. Only the reason is read.
String gmailErrorMessage(int status, String body) {
  if (body.contains('accessNotConfigured') ||
      body.contains('SERVICE_DISABLED')) {
    return 'Gmail is switched off for PaisaPal. Turn on the Gmail API in the '
        'Google Cloud console, wait a few minutes, then try again.';
  }
  return switch (status) {
    401 ||
    403 => 'PaisaPal may not read Gmail. Tap Check now to allow it again.',
    429 => 'Gmail is busy. Try again in a minute.',
    _ => 'Gmail said no ($status).',
  };
}
