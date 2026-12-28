import 'package:drift/drift.dart' show DatabaseConnection, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paisapal/core/money.dart';
import 'package:paisapal/data/database.dart';
import 'package:paisapal/data/drift_repositories.dart';
import 'package:paisapal/domain/models.dart';
import 'package:paisapal/domain/repositories.dart';

import '../cash.dart';

/// Step 3: duplicates, "Not an expense", transfers, card bills, merchant
/// rules and refunds.
void main() {
  late AppDatabase db;
  late DriftTransactionRepository txs;
  final t0 = DateTime(2026, 12, 23, 10);

  setUp(() {
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    txs = DriftTransactionRepository(db, clock: () => t0);
  });
  tearDown(() => db.close());

  Future<SmsSaveResult> sms(
    String body, {
    int minutes = 0,
    String from = 'VM-BANK',
  }) {
    final at = t0.add(Duration(minutes: minutes));
    return txs.saveSms(sender: from, body: body, sentAt: at, receivedAt: at);
  }

  Future<MoneyTransaction> pending(String body, {int minutes = 0}) async =>
      (await sms(body, minutes: minutes) as SmsPending).transaction;

  Future<String> categoryId(String name) async =>
      (await DriftCategoryRepository(
        db,
      ).active()).firstWhere((c) => c.name == name).id;

  Future<Money> spent() => txs.watchSpentInMonth(t0).first;

  group('duplicates', () {
    const bankMsg =
        'Rs 2,400.00 debited from A/c XX4821 to SPICE COURT via UPI on '
        '23-12-26. Ref 634512345678.';
    const appMsg =
        'You paid Rs 2,400.00 to SPICE COURT from A/c XX4821. '
        'UPI Ref No 634512345678.';

    test('same reference number and direction: saved once', () async {
      await sms(bankMsg);
      final second = await sms(appMsg, minutes: 1, from: 'VM-UPIAPP');
      expect(second, isA<SmsDuplicate>());
      expect(await txs.watchPending().first, hasLength(1));
      // Both messages are kept on the phone.
      expect(await txs.watchSmsInbox().first, hasLength(2));
    });

    test('same amount a few minutes apart: asks', () async {
      final first = await pending(
        'Rs 300.00 debited from A/c XX4821 to CHAI POINT via UPI on 23-12-26.',
      );
      final second = await sms(
        'Sent Rs.300.00 From A/C XX4821 To CHAI POINT On 23/12/26',
        minutes: 3,
      ) as SmsPending;
      expect(second.possibleDuplicate?.id, first.id);

      await txs.markDuplicate(second.transaction.id);
      final kept = await txs.watchPending().first;
      expect(kept.map((t) => t.id), [first.id]);
    });

    test('same amount half an hour apart: not asked', () async {
      await pending('Rs 300.00 debited from A/c XX4821 to CHAI POINT.');
      final later = await sms(
        'Rs 300.00 debited from A/c XX4821 to CHAI POINT again.',
        minutes: 30,
      ) as SmsPending;
      expect(later.possibleDuplicate, isNull);
    });

    test(
      'money in and money out of the same amount are not duplicates',
      () async {
        await pending('Rs 500.00 debited from A/c XX4821 to AARAV.');
        final back = await sms(
          'Rs 500.00 credited to A/c XX4821 from AARAV.',
          minutes: 2,
        ) as SmsPending;
        expect(back.possibleDuplicate, isNull);
      },
    );
  });

  group('transfers between own accounts', () {
    const out =
        'Rs 10,000.00 debited from A/c XX4821 on 23-12-26 to VIVEK. '
        'UPI Ref 635700000009.';
    const into =
        'Rs 10,000.00 credited to A/c XX7777 on 23-12-26 from VIVEK. '
        'UPI Ref 635700000009.';

    test('the two halves are found and counted once, as no spending', () async {
      final a = await pending(out);
      final b = await pending(into, minutes: 1);

      final details = await txs.sortDetails(a.id);
      expect(details!.transferPartner?.id, b.id);
      expect(details.accountName, 'Bank ••4821');
      expect(details.partnerAccountName, 'Bank ••7777');

      await txs.markNotExpense(
        a.id,
        NotExpenseKind.ownTransfer,
        partnerId: b.id,
      );
      final moved = (await txs.byId(a.id))!;
      expect(moved.type, TransactionType.transfer);
      expect(moved.status, TransactionStatus.sorted);
      expect(moved.myShare, Money.zero);
      expect(moved.accountId, a.accountId);
      expect(moved.toAccountId, b.accountId);
      expect((await txs.byId(b.id))!.status, TransactionStatus.ignored);

      expect(await txs.watchPending().first, isEmpty);
      expect(await spent(), Money.zero);
    });

    test('marking the money-in half works the same way', () async {
      final a = await pending(out);
      final b = await pending(into, minutes: 1);
      await txs.markNotExpense(
        b.id,
        NotExpenseKind.ownTransfer,
        partnerId: a.id,
      );
      final row = (await txs.byId(a.id))!;
      expect(row.type, TransactionType.transfer);
      expect(row.toAccountId, b.accountId);
      expect((await txs.byId(b.id))!.status, TransactionStatus.ignored);
    });

    test('once confirmed, a late second half is not asked about', () async {
      final a = await pending(out);
      await txs.markNotExpense(a.id, NotExpenseKind.ownTransfer);
      expect(await sms(into, minutes: 5), isA<SmsDuplicate>());
    });
  });

  group('card bills', () {
    const bank =
        'Rs 5,000.00 debited from A/c XX4821 on 22-12-26 towards HDFC Bank '
        'Credit Card bill payment. Ref 634599990001.';
    const card =
        'Payment of Rs 5,000.00 received towards your HDFC Bank Credit Card '
        'x9876 on 23-12-26. Thank you.';

    test('noticed from the wording, with no category suggested', () async {
      final result = await sms(bank) as SmsPending;
      expect(result.hint, SortHint.cardBill);
      expect(result.suggestedCategory, isNull);
    });

    test('the card side a day later is the other half', () async {
      final a = await pending(bank);
      final b = await pending(card, minutes: 60 * 20);
      final details = await txs.sortDetails(a.id);
      expect(details!.transferPartner?.id, b.id);

      await txs.markNotExpense(a.id, NotExpenseKind.cardBill, partnerId: b.id);
      expect((await txs.byId(a.id))!.title, 'Card bill');
      expect(await spent(), Money.zero);
    });
  });

  test('"Something else" is set aside', () async {
    final a = await pending('Rs 99.00 debited from A/c XX4821 to TEST.');
    await txs.markNotExpense(a.id, NotExpenseKind.other);
    expect((await txs.byId(a.id))!.status, TransactionStatus.ignored);
    expect(await txs.watchPending().first, isEmpty);
  });

  group('merchant rules', () {
    test(
      'a rule picks the category next time, before the keyword guess',
      () async {
        final fun = await categoryId('Fun');
        await txs.saveMerchantRule('SWIGGY', fun);

        final result = await sms(
          'Sent Rs.450.00 From HDFC Bank A/C x1234 To SWIGGY On 22/12/26',
        ) as SmsPending;
        expect(result.suggestedCategory?.name, 'Fun');
        final details = await txs.sortDetails(result.transaction.id);
        expect(details!.suggested?.name, 'Fun');
        expect(details.fromRule, isTrue);
        // A rule only suggests. The payment still waits.
        expect(result.transaction.status, TransactionStatus.pending);
      },
    );

    test('matches however the bank writes the name', () async {
      await txs.saveMerchantRule('Spice Court', await categoryId('Food'));
      final tx = await pending(
        'Rs 2,400.00 debited from A/c XX4821 to SPICE COURT via UPI.',
      );
      expect((await txs.sortDetails(tx.id))!.suggested?.name, 'Food');
    });

    test('saving again changes the rule', () async {
      await txs.saveMerchantRule('Spice Court', await categoryId('Food'));
      await txs.saveMerchantRule('Spice Court', await categoryId('Fun'));
      final tx = await pending(
        'Rs 2,400.00 debited from A/c XX4821 to SPICE COURT via UPI.',
      );
      expect((await txs.sortDetails(tx.id))!.suggested?.name, 'Fun');
    });
  });

  group('refunds', () {
    const refundMsg =
        'Refund of Rs 499.00 from FLIPKART has been credited to your HDFC '
        'Bank Credit Card x9876 on 23-12-26.';

    test('offers the payment and takes it off the category', () async {
      final shopping = await categoryId('Shopping');
      final bought = await addCashExpense(
        db,
        amount: Money.rupees(499),
        categoryId: shopping,
        whatFor: 'Flipkart',
        occurredAt: t0.subtract(const Duration(days: 2)),
      );
      expect(await spent(), Money.rupees(499));

      final refund = await sms(refundMsg) as SmsPending;
      expect(refund.hint, SortHint.refund);
      final details = await txs.sortDetails(refund.transaction.id);
      expect(details!.refundCandidates.map((t) => t.id), [bought.id]);

      await txs.linkRefund(refund.transaction.id, bought.id);
      final linked = (await txs.byId(refund.transaction.id))!;
      expect(linked.isRefund, isTrue);
      expect(linked.categoryName, 'Shopping');
      expect(linked.myShare, Money.rupees(-499));
      expect(await spent(), Money.zero);
    });

    test('a split payment gives back only my part', () async {
      final food = await categoryId('Food');
      final dinner = await addCashExpense(
        db,
        amount: Money.rupees(1200),
        categoryId: food,
        whatFor: 'Movie night',
        occurredAt: t0.subtract(const Duration(days: 1)),
      );
      // As if split four ways: my share is ₹300.
      await (db.update(db.transactions)..where((t) => t.id.equals(dinner.id)))
          .write(const TransactionsCompanion(mySharePaise: Value(30000)));

      final refund = await pending(
        'Refund of Rs 1,200.00 for Movie night credited to A/c XX4821.',
      );
      await txs.linkRefund(refund.id, dinner.id);
      expect((await txs.byId(refund.id))!.myShare, Money.rupees(-300));
      expect(await spent(), Money.zero);
    });

    test('never gives back more than the payment', () async {
      final food = await categoryId('Food');
      final small = await addCashExpense(
        db,
        amount: Money.rupees(100),
        categoryId: food,
        whatFor: 'Snack',
        occurredAt: t0.subtract(const Duration(hours: 1)),
      );
      final refund = await pending(
        'Refund of Rs 150.00 credited to A/c XX4821.',
      );
      await txs.linkRefund(refund.id, small.id);
      expect((await txs.byId(refund.id))!.myShare, Money.rupees(-100));
    });
  });
}
