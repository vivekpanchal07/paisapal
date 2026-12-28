import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:paisapal/app/gmail_providers.dart';
import 'package:paisapal/data/database.dart';
import 'package:paisapal/data/drift_repositories.dart';
import 'package:paisapal/data/gmail/gmail_repository.dart';
import 'package:paisapal/domain/bank_mail.dart';
import 'package:paisapal/domain/models.dart';

import '../fakes.dart';
import '../shared_fakes.dart';

/// Signed in, with Gmail access unless [allowed] is false.
class _Auth extends FakeAuth {
  _Auth() : super(vivek);

  bool allowed = true;
  final asked = <bool>[];

  @override
  Future<Map<String, String>?> googleAuthHeaders(
    List<String> scopes, {
    bool prompt = false,
  }) async {
    asked.add(prompt);
    return allowed ? {'Authorization': 'Bearer test'} : null;
  }
}

class _Mail implements BankMailRepository {
  List<BankMail> mails = [];
  BankMailException? error;
  bool access = true;
  List<String>? senders;
  DateTime? since;

  @override
  Future<bool> askAccess() async => access;

  @override
  Future<List<BankMail>> payments(
    List<String> senders,
    DateTime since, {
    bool ask = false,
  }) async {
    this.senders = senders;
    this.since = since;
    if (error case final e?) throw e;
    return mails;
  }
}

const _axis = 'alerts@axis.bank.in';
const _slice = 'noreply@slice.bank.in';

/// Made-up mail in the bank's layout.
String _axisBody(String amount) =>
    '<p>Transaction Amount: INR $amount</p><p>Merchant Name: TEA HOUSE</p>'
    '<p>Axis Bank Credit Card No. XX9876</p>'
    '<p>Date &amp; Time: 23-12-2026, 09:30:00 IST</p>';

Map<String, Object?> _message(
  String body, {
  String from = 'Axis Bank Alerts <$_axis>',
  String results = 'mx.google.com; dmarc=pass',
}) => {
  'internalDate':
      '${DateTime.utc(2026, 12, 23, 4, 0, 5).millisecondsSinceEpoch}',
  'payload': {
    'mimeType': 'multipart/mixed',
    'headers': [
      {'name': 'From', 'value': from},
      {'name': 'Subject', 'value': 'INR 20 spent'},
      {'name': 'Authentication-Results', 'value': results},
    ],
    'parts': [
      {
        'mimeType': 'multipart/alternative',
        'parts': [
          {
            'mimeType': 'text/html',
            // Gmail leaves the "=" at the end out.
            'body': {
              'data': base64Url.encode(utf8.encode(body)).replaceAll('=', ''),
            },
          },
        ],
      },
    ],
  },
};

void main() {
  group('reading Gmail', () {
    late _Auth auth;
    final since = DateTime.utc(2026, 12, 23);

    GmailRepository repo(
      Map<String, Map<String, Object?>> mails, {
      List<Uri>? seen,
      int status = 200,
      String error = '{}',
    }) => GmailRepository(
      auth,
      client: MockClient((r) async {
        seen?.add(r.url);
        expect(r.method, 'GET');
        expect(r.headers['Authorization'], 'Bearer test');
        if (status != 200) return http.Response(error, status);
        final id = r.url.pathSegments.last;
        if (id != 'messages') return http.Response(jsonEncode(mails[id]), 200);
        // One message a page, to try the pages too.
        final at = int.parse(r.url.queryParameters['pageToken'] ?? '0');
        final ids = mails.keys.toList();
        return http.Response(
          jsonEncode({
            if (ids.isNotEmpty)
              'messages': [
                {'id': ids[at]},
              ],
            if (at + 1 < ids.length) 'nextPageToken': '${at + 1}',
          }),
          200,
        );
      }),
    );

    setUp(() => auth = _Auth());

    test('asks only for the bank addresses, and reads every page', () async {
      final seen = <Uri>[];
      final mails = await repo({
        'new': _message(_axisBody('30')),
        'old': _message(_axisBody('20')),
      }, seen: seen).payments([_axis, _slice], since);
      expect(
        seen.first.queryParameters['q'],
        'from:($_axis OR $_slice) after:${since.millisecondsSinceEpoch ~/ 1000}',
      );
      // Oldest first.
      expect(mails.map((m) => m.line), [
        contains('INR 20 spent'),
        contains('INR 30 spent'),
      ]);
      expect(mails.first.paidAt, DateTime.utc(2026, 12, 23, 4));
      expect(mails.first.arrivedAt, DateTime.utc(2026, 12, 23, 4, 0, 5));
    });

    test('leaves out faked senders and mail that is not a payment', () async {
      final mails = await repo({
        'a': _message(_axisBody('1'), from: '$_axis <x@example.com>'),
        'b': _message(_axisBody('2'), results: 'mx.google.com; dmarc=fail'),
        'c': _message('<p>Your EMI request has been approved.</p>'),
      }).payments([_axis], since);
      expect(mails, isEmpty);
    });

    test('says what is wrong', () async {
      auth.allowed = false;
      await expectLater(
        repo({}).payments([_axis], since),
        throwsA(isA<BankMailException>()),
      );
      auth.allowed = true;
      await expectLater(
        repo(
          {},
          status: 403,
          error: '{"error":{"details":[{"reason":"SERVICE_DISABLED"}]}}',
        ).payments([_axis], since),
        throwsA(
          isA<BankMailException>().having(
            (e) => e.message,
            'message',
            contains('Gmail API'),
          ),
        ),
      );
    });

    test('no senders, no request', () async {
      expect(await repo({}).payments([], since), isEmpty);
      expect(auth.asked, isEmpty);
    });
  });

  group('checking', () {
    late AppDatabase db;
    late _Mail mail;
    late FakeGmailSettings store;
    late ProviderContainer app;
    late List<int> told;

    BankMail tea({String? line, Duration later = Duration.zero}) => BankMail(
      sender: _axis,
      line:
          line ??
          'INR 20 spent on Axis Bank Credit Card XX9876 at TEA HOUSE on '
              '23-12-2026',
      arrivedAt: fakeNow.toUtc().add(later),
    );

    setUp(() {
      db = memoryDatabase();
      mail = _Mail();
      store = FakeGmailSettings();
      told = [];
      app = ProviderContainer(
        overrides: [
          ...testOverrides(db: db, user: vivek, gmail: store),
          bankMailRepositoryProvider.overrideWithValue(mail),
          gmailFoundProvider.overrideWithValue((n) async => told.add(n)),
        ],
      );
    });
    tearDown(() async {
      app.dispose();
      await db.close();
    });

    GmailNotifier gmail() => app.read(gmailProvider.notifier);
    Future<List<MoneyTransaction>> waiting() =>
        DriftTransactionRepository(db).watchPending().first;

    test('off: nothing is read', () async {
      expect(await gmail().check(), 0);
      expect(mail.senders, isNull);
    });

    test('refused: stays off', () async {
      mail.access = false;
      expect(await gmail().turnOn(), isFalse);
      expect(store.settings.on, isFalse);
    });

    test('adds each payment once, from the time it was turned on', () async {
      await gmail().turnOn();
      mail.mails = [tea()];
      expect(await gmail().check(), 1);
      expect(mail.since, fakeNow.toUtc());
      expect(mail.senders, [_axis, _slice]);
      final tx = (await waiting()).single;
      expect(tx.merchant, 'Tea House');

      expect(await gmail().check(), 0);
      expect(await waiting(), hasLength(1));
      expect(told, [1]);
    });

    test('counts once with the SMS about the same payment', () async {
      final sms = DriftTransactionRepository(db);
      await sms.saveSms(
        sender: 'VM-AXISBK',
        body: 'INR 20 spent on card XX9876',
        sentAt: fakeNow,
        receivedAt: fakeNow,
      );
      await gmail().turnOn();
      mail.mails = [tea(later: const Duration(minutes: 2))];
      expect(await gmail().check(), 0);
      final tx = (await waiting()).single;
      expect(tx.merchant, 'Tea House');
      expect(
        (await sms.sortDetails(tx.id))!.messages.last.source,
        MessageSource.email,
      );
    });

    test('a failed check is told, and read again next time', () async {
      store.settings = GmailSettings(
        on: true,
        startedAt: DateTime.utc(2026, 12, 20),
        checkedTo: DateTime.utc(2026, 12, 22, 12),
      );
      mail.error = const BankMailException('No connection.');
      expect(await gmail().check(), 0);
      expect(app.read(gmailProvider).value!.problem, 'No connection.');
      expect(store.settings.checkedTo, DateTime.utc(2026, 12, 22, 12));

      mail.error = null;
      await gmail().check();
      // An hour back, for mail listed late.
      expect(mail.since, DateTime.utc(2026, 12, 22, 11));
      expect(app.read(gmailProvider).value!.problem, isNull);
      expect(store.settings.checkedTo, fakeNow.toUtc());
    });

    test('a bank switched off is left out', () async {
      await gmail().turnOn();
      await gmail().setSender(_slice, false);
      await gmail().check();
      expect(mail.senders, [_axis]);
    });
  });
}
