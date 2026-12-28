import 'package:flutter_test/flutter_test.dart';
import 'package:paisapal/core/money.dart';
import 'package:paisapal/data/database.dart';
import 'package:paisapal/data/drift_repositories.dart';
import 'package:paisapal/domain/models.dart';
import 'package:paisapal/domain/repositories.dart';

import '../fakes.dart';

/// Step 8: an SMS and notifications about one payment count once.
void main() {
  late AppDatabase db;
  late DriftTransactionRepository txs;
  final t0 = DateTime(2026, 12, 23, 10);

  const axis = 'com.axis.mobile';
  const gpay = 'com.google.android.apps.nbu.paisa.user';
  const smsText =
      'INR 640.00 debited from A/c no. XX4821 on 23-12-26 to FRESH BASKET.';
  const appText = 'Rs 640.00 debited from your account.';

  setUp(() {
    db = memoryDatabase();
    txs = DriftTransactionRepository(db, clock: () => t0);
  });
  tearDown(() => db.close());

  Future<SmsSaveResult> save(
    String body, {
    int minutes = 0,
    String? app,
    bool fromInbox = false,
  }) {
    final at = t0.add(Duration(minutes: minutes));
    return txs.saveSms(
      sender: app ?? 'VM-BANK',
      body: body,
      sentAt: at,
      receivedAt: at,
      fromInbox: fromInbox,
      source: app == null ? MessageSource.sms : MessageSource.notification,
      app: app,
    );
  }

  Future<List<MoneyTransaction>> waiting() => txs.watchPending().first;

  test('an app notification alone makes a payment', () async {
    expect(await save(appText, app: axis), isA<SmsPending>());
    final tx = (await waiting()).single;
    expect(tx.amount, const Money(64000));
    final m = (await txs.sortDetails(tx.id))!.messages.single;
    expect((m.source, m.app), (MessageSource.notification, axis));
    expect(
      await txs.watchLastMessage(MessageSource.notification).first,
      t0.toUtc(),
    );
    expect(await txs.watchLastMessage(MessageSource.sms).first, isNull);
  });

  test('a notification that is not a payment is not kept', () async {
    final result = await save('Win Rs 500! Apply now', app: axis);
    expect(result, isA<SmsNotTransaction>());
    expect(await db.select(db.smsMessages).get(), isEmpty);
  });

  test('the same amount from another place counts once and fills in what '
      'was missing', () async {
    await save(appText, app: axis);
    expect(await save(smsText, minutes: 1), isA<SmsDuplicate>());
    final tx = (await waiting()).single;
    expect(tx.merchant, 'Fresh Basket');
    final d = (await txs.sortDetails(tx.id))!;
    expect(d.accountName, 'Bank ••4821');
    expect(d.messages.map((m) => m.state), [
      MessageState.own,
      MessageState.merged,
    ]);
  });

  test('a third message, from another app, joins too', () async {
    await save(smsText);
    await save(appText, app: axis);
    await save('You paid ₹640.00 to Fresh Basket', app: gpay, minutes: 2);
    expect(await waiting(), hasLength(1));
  });

  test('also when the first is already sorted or set aside', () async {
    await save(appText, app: axis);
    final tx = (await waiting()).single;
    await txs.markNotExpense(tx.id, NotExpenseKind.other);
    expect(await save(smsText, minutes: 3), isA<SmsDuplicate>());
    expect(await waiting(), isEmpty);
  });

  test('two equal payments in a row, each from two places, stay two', () async {
    await save('Rs 20 debited from your account. Tea', app: axis);
    await save('Rs 20 debited to TEA STALL');
    await save('Rs 20 debited from your account. Tea 2', app: axis, minutes: 3);
    await save('Rs 20 debited to TEA STALL 2', minutes: 3);
    expect(await waiting(), hasLength(2));

    // Both notifications first, then both SMS.
    await save('Rs 30 debited from your account. A', app: axis, minutes: 30);
    await save('Rs 30 debited from your account. B', app: axis, minutes: 31);
    await save('Rs 30 debited to SHOP A', minutes: 32);
    await save('Rs 30 debited to SHOP B', minutes: 33);
    expect(await waiting(), hasLength(4));
  });

  test('not joined: other account, direction, or too late', () async {
    await save('Rs 100 debited from A/c XX1111');
    await save('Rs 100 debited from A/c XX2222', app: axis);
    await save('Rs 100 credited to A/c XX1111', app: axis, minutes: 1);
    await save('Rs 100 debited', app: 'other', minutes: 11);
    expect(await waiting(), hasLength(4));
  });

  test('not joined when the reference numbers differ; it asks', () async {
    await save('Rs 100 debited. UPI Ref 111111111111');
    final second = await save(
      'Rs 100 debited. UPI Ref 222222222222',
      app: gpay,
    );
    expect((second as SmsPending).possibleDuplicate, isNotNull);
  });

  test('the same notification shown again is one', () async {
    await save(appText, app: axis);
    expect(await save(appText, app: axis, minutes: 1), isA<SmsDuplicate>());
    expect(await db.select(db.smsMessages).get(), hasLength(1));
  });

  test('a missed SMS found later joins the notification payment', () async {
    await save(appText, app: axis);
    expect(await save(smsText, fromInbox: true), isA<SmsDuplicate>());
    expect(await waiting(), hasLength(1));
  });

  test('the same reference number needs no undo', () async {
    await save('Rs 640 debited. UPI Ref 635512345678', app: axis);
    await save('Rs 640 debited from A/c XX4821. UPI Ref 635512345678');
    final tx = (await waiting()).single;
    expect((await txs.sortDetails(tx.id))!.messages.map((m) => m.state), [
      MessageState.own,
      MessageState.sameReference,
    ]);
  });

  group('undo', () {
    late MoneyTransaction first;
    late String smsId;

    setUp(() async {
      await save(appText, app: axis);
      await save(smsText, minutes: 1);
      first = (await waiting()).single;
      smsId = (await txs.sortDetails(first.id))!.messages.last.id;
    });

    test('makes two payments, and does not ask if they are the same', () async {
      await txs.undoMerge(smsId);
      final all = await waiting();
      expect(all, hasLength(2));
      final second = all.firstWhere((t) => t.id != first.id);
      expect(second.merchant, 'Fresh Basket');
      // What only the SMS said goes with it.
      final d = (await txs.sortDetails(first.id))!;
      expect(d.transaction.merchant, '');
      expect(d.accountName, isNull);
      expect(d.messages.last.state, MessageState.separate);
      expect(d.possibleDuplicate, isNull);
      expect((await txs.sortDetails(second.id))!.possibleDuplicate, isNull);

      // Twice does nothing more.
      await txs.undoMerge(smsId);
      expect(await waiting(), hasLength(2));
    });

    test('can be taken back while the second one waits', () async {
      await txs.undoMerge(smsId);
      await txs.mergeAgain(smsId);
      final tx = (await waiting()).single;
      expect(tx.id, first.id);
      expect(tx.merchant, 'Fresh Basket');
      expect(
        (await txs.sortDetails(tx.id))!.messages.last.state,
        MessageState.merged,
      );
    });

    test('a second payment already sorted is kept', () async {
      await txs.undoMerge(smsId);
      final second = (await waiting()).firstWhere((t) => t.id != first.id);
      final food = (await DriftCategoryRepository(db).active()).first;
      await txs.sortInto(second.id, food.id);
      await txs.mergeAgain(smsId);
      expect(await txs.byId(second.id), isNotNull);
      expect((await txs.sortDetails(first.id))!.messages, hasLength(1));
    });
  });
}
