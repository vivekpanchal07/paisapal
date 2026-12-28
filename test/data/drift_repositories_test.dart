import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paisapal/core/money.dart';
import 'package:paisapal/data/database.dart';
import 'package:paisapal/data/drift_repositories.dart';
import 'package:paisapal/domain/categories.dart';
import 'package:paisapal/domain/models.dart';
import 'package:paisapal/domain/repositories.dart';

import '../cash.dart';

const _spiceCourt =
    'Rs 2,400.00 debited from A/c XX4821 to SPICE COURT via UPI on 22-12-26. '
    'Ref 634512345678.';
const _swiggy =
    'Sent Rs.450.00 From HDFC Bank A/C x1234 To SWIGGY On 22/12/26 '
    'Ref 634512345679';
const _credit =
    'Received Rs.600.00 in your Kotak Bank AC X4821 from aarav@okaxis on '
    '22-12-26.UPI Ref:634511112222.';
const _otp = '123456 is your OTP. Do not share it.';

void main() {
  late AppDatabase db;
  late DriftTransactionRepository txs;
  late DriftCategoryRepository categories;
  final dec23 = DateTime(2026, 12, 23, 10);

  setUp(() {
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    txs = DriftTransactionRepository(db, clock: () => dec23);
    categories = DriftCategoryRepository(db);
  });
  tearDown(() => db.close());

  Future<SmsSaveResult> sms(
    String body, {
    DateTime? at,
    String from = 'VM-BANK',
  }) => txs.saveSms(
    sender: from,
    body: body,
    sentAt: at ?? dec23,
    receivedAt: at ?? dec23,
  );

  Future<String> categoryId(String name) async =>
      (await categories.active()).firstWhere((c) => c.name == name).id;

  test(
    'starts with the six default categories in order and a Cash account',
    () async {
      expect((await categories.active()).map((c) => c.name), defaultCategories);
      final accounts = await DriftAccountRepository(db).watchAll().first;
      expect(accounts.single.type, AccountType.cash);
    },
  );

  group('SMS', () {
    test('a payment becomes a pending expense', () async {
      final result = await sms(_spiceCourt);
      final tx = (result as SmsPending).transaction;
      expect(tx.status, TransactionStatus.pending);
      expect(tx.type, TransactionType.expense);
      expect(tx.amount, Money.rupees(2400));
      expect(tx.myShare, Money.rupees(2400));
      expect(tx.merchant, 'Spice Court');
      expect(tx.source, TransactionSource.sms);
      expect(tx.referenceNo, '634512345678');
      expect(tx.accountId, isNotNull);
    });

    test('suggests a category from the merchant', () async {
      final result = await sms(_swiggy) as SmsPending;
      expect(result.suggestedCategory?.name, 'Food');
    });

    test('money in is income and is not spending', () async {
      final tx = (await sms(_credit) as SmsPending).transaction;
      expect(tx.type, TransactionType.income);
      expect(tx.amount, Money.rupees(600));
      expect(tx.myShare, Money.zero);
    });

    test('an OTP is saved but makes no transaction', () async {
      expect(await sms(_otp), isA<SmsNotTransaction>());
      final inbox = await txs.watchSmsInbox().first;
      expect(inbox.single.parseStatus, SmsParseStatus.notTransaction);
      expect(inbox.single.transaction, isNull);
      expect(await txs.watchPending().first, isEmpty);
    });

    test('the same message twice is saved once', () async {
      await sms(_spiceCourt);
      expect(await sms(_spiceCourt), isA<SmsDuplicate>());
      expect(await txs.watchPending().first, hasLength(1));
    });

    test('the same words sent at another time are a new payment', () async {
      // No reference number, as for two ₹80 chai payments on one day.
      const chai = 'Rs 80.00 debited from A/c XX4821 to CHAI POINT via UPI.';
      await sms(chai);
      final later = await sms(chai, at: dec23.add(const Duration(hours: 2)));
      expect(later, isA<SmsPending>());
      expect(await txs.watchPending().first, hasLength(2));
    });

    test('the same reference number later is the same payment', () async {
      await sms(_spiceCourt);
      final later = await sms(
        _spiceCourt,
        at: dec23.add(const Duration(hours: 2)),
      );
      expect(later, isA<SmsDuplicate>());
    });

    test('reuses the account with the same last digits', () async {
      final a = (await sms(_spiceCourt) as SmsPending).transaction;
      final b = (await sms(_credit) as SmsPending).transaction;
      expect(b.accountId, a.accountId);
    });
  });

  group('month total', () {
    test('counts only sorted expenses, by my share', () async {
      final pending = (await sms(_spiceCourt) as SmsPending).transaction;
      await sms(_credit);
      final food = await categoryId('Food');

      expect(await txs.watchSpentInMonth(dec23).first, Money.zero);

      await txs.sortInto(pending.id, food);
      await addCashExpense(
        db,
        amount: Money.rupees(200),
        categoryId: await categoryId('Travel'),
        whatFor: 'Metro card recharge',
        occurredAt: dec23,
      );
      // Income was never sorted into spending, and pays nothing towards it.
      expect(await txs.watchSpentInMonth(dec23).first, Money.rupees(2600));
    });

    test('leaves out other months', () async {
      final travel = await categoryId('Travel');
      await addCashExpense(
        db,
        amount: Money.rupees(100),
        categoryId: travel,
        whatFor: '',
        occurredAt: DateTime(2026, 11, 30, 23, 30),
      );
      await addCashExpense(
        db,
        amount: Money.rupees(50),
        categoryId: travel,
        whatFor: '',
        occurredAt: DateTime(2026, 12, 1, 0, 15),
      );
      expect(await txs.watchSpentInMonth(dec23).first, Money.rupees(50));
    });

    test('updates as rows change', () async {
      final totals = <Money>[];
      final sub = txs.watchSpentInMonth(dec23).listen(totals.add);
      addTearDown(sub.cancel);
      await pumpEventQueue();

      await addCashExpense(
        db,
        amount: Money.rupees(80),
        categoryId: await categoryId('Food'),
        whatFor: 'Chai',
        occurredAt: dec23,
      );
      await pumpEventQueue();
      expect(totals.last, Money.rupees(80));
    });
  });

  test('a cash expense is sorted, on Cash, with its category', () async {
    final tx = await addCashExpense(
      db,
      amount: const Money(4550),
      categoryId: await categoryId('Food'),
      whatFor: '  Chai and samosa ',
      occurredAt: dec23,
    );
    expect(tx.status, TransactionStatus.sorted);
    expect(tx.source, TransactionSource.manual);
    expect(tx.categoryName, 'Food');
    expect(tx.merchant, 'Chai and samosa');
    expect(tx.accountId, await accountId(db));
    expect((await txs.watchRecent().first).single.id, tx.id);
  });

  test('recent shows sorted rows only, newest first', () async {
    final food = await categoryId('Food');
    await sms(_spiceCourt);
    await addCashExpense(
      db,
      amount: Money.rupees(10),
      categoryId: food,
      whatFor: 'old',
      occurredAt: DateTime(2026, 12, 20),
    );
    await addCashExpense(
      db,
      amount: Money.rupees(20),
      categoryId: food,
      whatFor: 'new',
      occurredAt: DateTime(2026, 12, 22),
    );
    expect((await txs.watchRecent().first).map((t) => t.merchant), [
      'new',
      'old',
    ]);
  });
}
