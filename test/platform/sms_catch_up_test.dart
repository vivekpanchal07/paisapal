import 'package:flutter_test/flutter_test.dart';
import 'package:paisapal/data/database.dart';
import 'package:paisapal/data/drift_repositories.dart';
import 'package:paisapal/platform/platform_bridge.dart';
import 'package:paisapal/platform/sms_catch_up.dart';

import '../fakes.dart';

void main() {
  late AppDatabase db;
  late DriftTransactionRepository txs;
  late DateTime now;
  late bool allowed;
  DateTime? last;
  late List<InboxSms> inbox;
  late List<int> notified;

  setUp(() {
    db = memoryDatabase();
    now = DateTime.utc(2026, 12, 23, 10);
    txs = DriftTransactionRepository(db, clock: () => now);
    allowed = true;
    last = now.subtract(const Duration(hours: 5));
    inbox = [];
    notified = [];
  });
  tearDown(() => db.close());

  SmsCatchUp catchUp() => SmsCatchUp(
    canRead: () async => allowed,
    lastCheck: () async => last,
    setLastCheck: (at) async => last = at,
    read: (from, until) async => [
      for (final m in inbox)
        if (!m.receivedAt.isBefore(from) && !m.receivedAt.isAfter(until)) m,
    ],
    transactions: txs,
    notify: (count) async => notified.add(count),
    clock: () => now,
  );

  String paid(int rupees, [String shop = 'SPICE COURT']) =>
      'Rs $rupees.00 debited from A/c XX4821 to $shop via UPI on 23-12-26.';

  InboxSms sms(
    String body,
    Duration ago, {
    Duration sentBefore = Duration.zero,
  }) {
    final at = now.subtract(ago);
    return InboxSms(
      sender: 'VM-BANK',
      body: body,
      sentAt: at.subtract(sentBefore),
      receivedAt: at,
    );
  }

  Future<int> pending() async => (await txs.watchPending().first).length;

  test('the first check only remembers the time', () async {
    last = null;
    inbox = [sms(paid(100), const Duration(hours: 1))];
    expect(await catchUp().run(), 0);
    expect(await pending(), 0);
    expect(last, now.subtract(const Duration(seconds: 20)));
  });

  test('adds missed payments with one notification', () async {
    inbox = [
      sms(paid(100), const Duration(hours: 2)),
      sms('123456 is your OTP. Do not share it.', const Duration(hours: 1)),
      sms(paid(250, 'SWIGGY'), const Duration(minutes: 30)),
    ];
    expect(await catchUp().run(), 2);
    expect(await pending(), 2);
    expect(notified, [2]);
  });

  test('a payment keeps the time its SMS arrived', () async {
    inbox = [sms(paid(100), const Duration(hours: 2))];
    await catchUp().run();
    final tx = (await txs.watchPending().first).single;
    expect(tx.occurredAt.toUtc(), now.subtract(const Duration(hours: 2)));
  });

  test('messages before the last check are left out', () async {
    inbox = [sms(paid(100), const Duration(hours: 9))];
    expect(await catchUp().run(), 0);
    expect(notified, isEmpty);
  });

  test('checking again adds nothing twice', () async {
    inbox = [sms(paid(100), const Duration(minutes: 2))];
    expect(await catchUp().run(), 1);
    now = now.add(const Duration(minutes: 1));
    expect(await catchUp().run(), 0);
    expect(await pending(), 1);
    expect(notified, [1]);
  });

  test('one the receiver saved is not added, even with other times', () async {
    final m = sms(
      paid(100),
      const Duration(hours: 1),
      sentBefore: const Duration(seconds: 3),
    );
    await txs.saveSms(
      sender: m.sender,
      body: m.body,
      sentAt: m.sentAt.add(const Duration(milliseconds: 400)),
      receivedAt: m.receivedAt.add(const Duration(seconds: 2)),
    );
    inbox = [m];
    expect(await catchUp().run(), 0);
    expect(await pending(), 1);
  });

  test('the same text an hour apart is two payments', () async {
    inbox = [
      sms(paid(80, 'METRO'), const Duration(hours: 2)),
      sms(paid(80, 'METRO'), const Duration(hours: 1)),
    ];
    expect(await catchUp().run(), 2);
  });

  test('leaves a message that just arrived to the receiver', () async {
    inbox = [sms(paid(100), const Duration(seconds: 5))];
    expect(await catchUp().run(), 0);
    now = now.add(const Duration(minutes: 1));
    expect(await catchUp().run(), 1);
  });

  test('without permission nothing is read and the time stays', () async {
    allowed = false;
    final before = last;
    inbox = [sms(paid(100), const Duration(hours: 1))];
    expect(await catchUp().run(), 0);
    expect(last, before);
  });

  test('a failed read keeps the last check, to try again', () async {
    final before = last;
    final broken = SmsCatchUp(
      canRead: () async => true,
      lastCheck: () async => last,
      setLastCheck: (at) async => last = at,
      read: (_, _) async => throw Exception('no inbox'),
      transactions: txs,
      notify: (count) async => notified.add(count),
      clock: () => now,
    );
    expect(await broken.run(), 0);
    expect(last, before);
  });

  test('a clock moved back starts again from now', () async {
    last = now.add(const Duration(days: 2));
    expect(await catchUp().run(), 0);
    expect(last, now.subtract(const Duration(seconds: 20)));
  });
}
