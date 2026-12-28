import 'package:flutter_test/flutter_test.dart';
import 'package:paisapal/core/money.dart';
import 'package:paisapal/data/database.dart';
import 'package:paisapal/data/drift_budgets.dart';
import 'package:paisapal/data/drift_repositories.dart';
import 'package:paisapal/domain/models.dart';
import 'package:paisapal/domain/repositories.dart';

import '../cash.dart';
import '../fakes.dart';

/// Accounts, payments typed in by hand, and matching them to bank SMS
/// (designs 42 and 43). Money is never counted twice (rule 4).
void main() {
  late AppDatabase db;
  late DriftAccountRepository accounts;
  late DriftTransactionRepository txs;

  setUp(() {
    db = memoryDatabase();
    accounts = DriftAccountRepository(db);
    txs = DriftTransactionRepository(db, clock: () => fakeNow);
  });
  tearDown(() => db.close());

  Future<Account> account(
    String name,
    AccountType type, [
    String? digits,
  ]) async =>
      (await accounts.add(name: name, type: type, lastDigits: digits)).saved!;

  Future<String> food() async =>
      (await DriftCategoryRepository(db).active()).first.id;

  Future<SmsSaveResult> sms(String body, {Duration after = Duration.zero}) {
    final at = fakeNow.add(after);
    return txs.saveSms(sender: 'BK', body: body, sentAt: at, receivedAt: at);
  }

  Future<Money> spent() => txs.watchSpentInMonth(fakeNow).first;
  Future<MoneyTransaction> row(String id) async => (await txs.byId(id))!;

  const debit =
      'Rs 450.00 debited from A/c XX4821 to SWIGGY via UPI. '
      'Ref 634512345678.';
  const credit = 'Rs 450.00 credited to A/c XX9911 via UPI. Ref 700000000001.';

  group('accounts', () {
    test('a name, or a type with the same digits, is used once', () async {
      final hdfc = await account(' HDFC salary ', AccountType.bank, '4821');
      expect(hdfc.name, 'HDFC salary');
      expect(
        (await accounts.add(
          name: 'hdfc SALARY',
          type: AccountType.cash,
        )).clash!.id,
        hdfc.id,
      );
      expect(
        (await accounts.add(
          name: 'Other',
          type: AccountType.bank,
          lastDigits: '4821',
        )).clash!.id,
        hdfc.id,
      );
      // A card may end in the same digits as a bank account.
      await account('Card', AccountType.card, '4821');
    });

    test('bank SMS find an account added by hand, and a renamed one', () async {
      final hdfc = await account('HDFC salary', AccountType.bank, '4821');
      final first = await sms(debit) as SmsPending;
      expect(first.transaction.accountId, hdfc.id);
      await accounts.edit(hdfc.id, name: 'Salary', lastDigits: '4821');
      final next = await sms(
        'Rs 99.00 debited from A/c XX4821 to ZEPTO via UPI.',
        after: const Duration(hours: 1),
      ) as SmsPending;
      expect(next.transaction.accountId, hdfc.id);
    });

    test('an archived account keeps its SMS and is not made again', () async {
      final hdfc = await account('HDFC salary', AccountType.bank, '4821');
      await accounts.setArchived(hdfc.id, true);
      final result = await sms(debit) as SmsPending;
      expect(result.transaction.accountId, hdfc.id);
      final all = await accounts.watchAll().first;
      expect(all, hasLength(2));
      expect(all.last.archived, isTrue);
    });

    test('an archived account leaves the budget page', () async {
      final wallet = await account('Paytm', AccountType.wallet);
      final budgets = DriftBudgetRepository(db, clock: () => fakeNow);
      await budgets.saveMonth(
        month: '2026-12',
        total: null,
        categoryLimits: const {},
        accounts: {wallet.id: (amount: Money(100000), keepAside: Money.zero)},
      );
      expect((await budgets.watchMonth(fakeNow).first).accounts, hasLength(1));
      await accounts.setArchived(wallet.id, true);
      expect((await budgets.watchMonth(fakeNow).first).accounts, isEmpty);
    });
  });

  group('typed in', () {
    test('only an expense is spending', () async {
      final bank = await account('HDFC', AccountType.bank);
      final wallet = await account('Paytm', AccountType.wallet);
      final card = await account('Card', AccountType.card);
      Future<MoneyTransaction> add(
        TransactionType type, {
        String? to,
        String? category,
      }) => txs.addPayment(
        type: type,
        amount: Money(20000),
        accountId: bank.id,
        toAccountId: to,
        categoryId: category,
        occurredAt: fakeNow,
      );
      await add(TransactionType.expense, category: await food());
      final income = await add(TransactionType.income);
      final moved = await add(TransactionType.transfer, to: wallet.id);
      final bill = await add(TransactionType.transfer, to: card.id);

      expect(await spent(), Money(20000));
      for (final tx in [income, moved, bill]) {
        expect(tx.myShare, Money.zero);
        expect(tx.categoryId, isNull);
        expect(tx.status, TransactionStatus.sorted);
      }
      expect(moved.title, 'Transfer');
      expect(moved.toAccountId, wallet.id);
      expect(bill.title, 'Card bill');
    });

    test('refuses a transfer to the same account and no category', () async {
      final cash = await accountId(db);
      expect(
        () => txs.addPayment(
          type: TransactionType.transfer,
          amount: Money(100),
          accountId: cash,
          toAccountId: cash,
          occurredAt: fakeNow,
        ),
        throwsArgumentError,
      );
      expect(
        () => txs.addPayment(
          type: TransactionType.expense,
          amount: Money(100),
          accountId: cash,
          occurredAt: fakeNow,
        ),
        throwsArgumentError,
      );
    });

    test('a transfer can be changed and stays not spending', () async {
      final bank = await account('HDFC', AccountType.bank);
      final wallet = await account('Paytm', AccountType.wallet);
      final tx = await txs.addPayment(
        type: TransactionType.transfer,
        amount: Money(20000),
        accountId: bank.id,
        toAccountId: wallet.id,
        occurredAt: fakeNow,
      );
      await txs.editPayment(
        tx.id,
        amount: Money(30000),
        accountId: wallet.id,
        toAccountId: bank.id,
        occurredAt: fakeNow,
      );
      final changed = await row(tx.id);
      expect(changed.amount, Money(30000));
      expect(changed.accountId, wallet.id);
      expect(changed.toAccountId, bank.id);
      expect(await spent(), Money.zero);
    });
  });

  group('"Same payment?" with a bank SMS', () {
    Future<MoneyTransaction> typed({String? from, int paise = 45000}) async =>
        txs.addPayment(
          type: TransactionType.expense,
          amount: Money(paise),
          accountId: from ?? await accountId(db),
          categoryId: await food(),
          whatFor: 'Dinner',
          occurredAt: fakeNow,
        );

    test('keeps mine, takes the bank account, and counts once', () async {
      final mine = await typed();
      final result = await sms(debit, after: const Duration(hours: 5));
      final second = (result as SmsPending);
      expect(second.possibleDuplicate?.id, mine.id);
      await txs.markDuplicate(second.transaction.id);

      expect(await spent(), Money(45000));
      expect(await txs.watchPending().first, isEmpty);
      final kept = await row(mine.id);
      expect(kept.merchant, 'Dinner');
      expect(kept.categoryName, 'Food');
      expect(kept.accountId, await accountId(db, AccountType.bank));
      expect(
        (await row(second.transaction.id)).status,
        TransactionStatus.ignored,
      );
      // The message shows once in the list of messages, with my payment.
      final inbox = await txs.watchSmsInbox().first;
      expect(inbox.single.transaction!.id, mine.id);

      // The UPI app's message about it has the same reference number.
      expect(
        await sms(
          'You paid Rs 450.00 to SWIGGY from A/c XX4821. '
          'UPI Ref No 634512345678.',
          after: const Duration(hours: 5, minutes: 1),
        ),
        isA<SmsDuplicate>(),
      );
    });

    test('one typed payment takes one message', () async {
      await typed();
      final a = await sms(debit) as SmsPending;
      await txs.markDuplicate(a.transaction.id);
      final b = await sms(
        'Rs 450.00 debited from A/c XX4821 to SWIGGY via UPI. '
        'Ref 634599999999.',
        after: const Duration(hours: 3),
      ) as SmsPending;
      expect(b.possibleDuplicate, isNull);
    });

    test('asks nothing when the amount, day or bank is different', () async {
      final other = await account('SBI', AccountType.bank, '1111');
      await typed(from: other.id);
      await typed(paise: 45100);
      expect((await sms(debit) as SmsPending).possibleDuplicate, isNull);
      await typed();
      final late = await sms(
        'Rs 450.00 debited from A/c XX4821 to SWIGGY via UPI. '
        'Ref 634588888888.',
        after: const Duration(days: 2),
      ) as SmsPending;
      expect(late.possibleDuplicate, isNull);
    });

    test('a typed transfer covers both bank messages', () async {
      final from = await account('HDFC', AccountType.bank, '4821');
      final to = await account('SBI', AccountType.bank, '9911');
      final mine = await txs.addPayment(
        type: TransactionType.transfer,
        amount: Money(45000),
        accountId: from.id,
        toAccountId: to.id,
        occurredAt: fakeNow,
      );
      final out = await sms(debit) as SmsPending;
      final into = await sms(credit) as SmsPending;
      final details = (await txs.sortDetails(out.transaction.id))!;
      expect(details.possibleDuplicate!.id, mine.id);
      // One question, not also "Looks like a transfer".
      expect(details.transferPartner, isNull);

      await txs.markDuplicate(out.transaction.id);
      expect(
        (await txs.sortDetails(into.transaction.id))!.possibleDuplicate!.id,
        mine.id,
      );
      await txs.markDuplicate(into.transaction.id);
      expect(await txs.watchPending().first, isEmpty);
      expect((await txs.watchRecent().first).single.id, mine.id);
      expect(await spent(), Money.zero);
    });

    test('money in matches money in, not an expense', () async {
      await typed();
      final result = await sms(credit) as SmsPending;
      expect(result.possibleDuplicate, isNull);
      final mine = await txs.addPayment(
        type: TransactionType.income,
        amount: Money(45000),
        accountId: await accountId(db, AccountType.bank),
        occurredAt: fakeNow,
      );
      final details = await txs.sortDetails(result.transaction.id);
      expect(details!.possibleDuplicate!.id, mine.id);
    });
  });

  group('typing in one that is already here', () {
    Future<MoneyTransaction?> look({
      TransactionType type = TransactionType.expense,
      int paise = 45000,
      String? from,
      String? to,
      Duration after = Duration.zero,
    }) async => txs.alreadySaved(
      type: type,
      amount: Money(paise),
      accountId: from ?? await accountId(db),
      toAccountId: to,
      occurredAt: fakeNow.add(after),
    );

    test('finds the bank payment once it is sorted', () async {
      final tx = (await sms(debit) as SmsPending).transaction;
      // Still waiting: Sort asks about it instead.
      expect(await look(), isNull);
      await txs.sortInto(tx.id, await food());
      expect((await look())!.id, tx.id);
      expect((await look(from: tx.accountId))!.id, tx.id);
      expect((await look(after: const Duration(hours: 20)))!.id, tx.id);
    });

    test('not with another amount, type, day or bank, or set aside', () async {
      final other = await account('SBI', AccountType.bank, '1111');
      final tx = (await sms(debit) as SmsPending).transaction;
      await txs.sortInto(tx.id, await food());
      expect(await look(paise: 45100), isNull);
      expect(await look(type: TransactionType.income), isNull);
      expect(await look(after: const Duration(days: 2)), isNull);
      expect(await look(from: other.id), isNull);
      await txs.markNotExpense(tx.id, NotExpenseKind.other);
      expect(await look(), isNull);
    });

    test('not for a typed payment matched to its own SMS', () async {
      final bank = (await sms(debit) as SmsPending).transaction;
      await txs.sortInto(bank.id, await food());
      final mine = await txs.addPayment(
        type: TransactionType.expense,
        amount: Money(9900),
        accountId: await accountId(db),
        categoryId: await food(),
        occurredAt: fakeNow,
      );
      Future<MoneyTransaction?> edited() async => txs.alreadySaved(
        type: TransactionType.expense,
        amount: Money(45000),
        accountId: await accountId(db),
        occurredAt: fakeNow,
        editing: mine.id,
      );
      expect((await edited())!.id, bank.id);
      final second = await sms(
        'Rs 99.00 debited from A/c XX4821 to ZEPTO via UPI.',
      ) as SmsPending;
      await txs.markDuplicate(second.transaction.id);
      expect(await edited(), isNull);
    });

    test('money in and transfers too', () async {
      final wallet = await account('Paytm', AccountType.wallet);
      final into = (await sms(credit) as SmsPending).transaction;
      await txs.markIncomeSorted(into.id);
      expect((await look(type: TransactionType.income))!.id, into.id);

      final out = (await sms(
        debit,
        after: const Duration(hours: 1),
      ) as SmsPending).transaction;
      await txs.markNotExpense(out.id, NotExpenseKind.ownTransfer);
      Future<MoneyTransaction?> moved(String from, String to) =>
          look(type: TransactionType.transfer, from: from, to: to);
      expect((await moved(out.accountId!, wallet.id))!.id, out.id);
      expect(await moved(wallet.id, out.accountId!), isNull);
    });
  });
}
