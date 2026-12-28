import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paisapal/core/money.dart';
import 'package:paisapal/data/database.dart';
import 'package:paisapal/data/drift_repositories.dart';
import 'package:paisapal/data/shared_sync.dart';
import 'package:paisapal/domain/models.dart';
import 'package:paisapal/domain/repositories.dart';
import 'package:paisapal/domain/shared.dart';

import '../shared_fakes.dart';

/// Step 5: keeping the phone's rows in step with shared expenses.
void main() {
  late AppDatabase db;
  late DriftTransactionRepository txs;
  late InMemoryShared shared;
  final dec23 = DateTime.utc(2026, 12, 23, 9);

  const goa = SharedGroup(
    id: 'goa',
    name: 'Goa trip',
    type: GroupType.group,
    memberIds: ['vivek', 'aarav'],
    createdBy: 'aarav',
    memberInfo: {
      'vivek': (name: 'Vivek', upiId: null),
      'aarav': (name: 'Aarav', upiId: 'aarav@ok'),
    },
    guests: {'g_diya': (name: 'Diya', email: 'vivek@gmail.com')},
  );

  SharedExpense expense({
    String id = 'e1',
    String paidBy = 'aarav',
    int total = 240000,
    Map<String, int> shares = const {'vivek': 60000, 'aarav': 180000},
    bool deleted = false,
  }) => SharedExpense(
    id: id,
    groupId: 'goa',
    title: 'Beach shack',
    amount: Money(total),
    date: dec23,
    paidBy: paidBy,
    shares: {for (final e in shares.entries) e.key: Money(e.value)},
    splitMode: SplitMode.amount,
    createdBy: paidBy,
    deleted: deleted,
  );

  setUp(() {
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    txs = DriftTransactionRepository(db, clock: () => dec23);
    shared = InMemoryShared(uid: 'vivek');
  });
  tearDown(() => db.close());

  Future<MoneyTransaction?> row(String sharedId) async {
    final all = await db.select(db.transactions).get();
    final r = all.where((t) => t.sharedExpenseId == sharedId).firstOrNull;
    return r == null ? null : txs.byId(r.id);
  }

  Future<Money> spent() => txs.watchSpentInMonth(DateTime(2026, 12, 23)).first;

  group('a friend\'s expense', () {
    test('with a share for me waits to be sorted, as my share only', () async {
      await txs.syncSharedExpense(
        expense(),
        myIds: {'vivek'},
        payerName: 'Aarav',
      );
      final r = (await row('e1'))!;
      expect(r.status, TransactionStatus.pending);
      expect(r.source, TransactionSource.split);
      expect(r.amount, Money.zero);
      expect(r.myShare, const Money(60000));
      expect(r.note, 'Aarav paid ₹2,400');
      expect(r.accountId, isNull);
      // Not spending until I give it a category.
      expect(await spent(), Money.zero);
    });

    test('once sorted, only my share counts', () async {
      await txs.syncSharedExpense(
        expense(),
        myIds: {'vivek'},
        payerName: 'Aarav',
      );
      final r = (await row('e1'))!;
      final food = (await DriftCategoryRepository(db).active()).first;
      await txs.sortInto(r.id, food.id);
      expect(await spent(), const Money(60000));
    });

    test('a change to my share follows; the row stays sorted', () async {
      await txs.syncSharedExpense(
        expense(),
        myIds: {'vivek'},
        payerName: 'Aarav',
      );
      final food = (await DriftCategoryRepository(db).active()).first;
      await txs.sortInto((await row('e1'))!.id, food.id);
      await txs.syncSharedExpense(
        expense(shares: {'vivek': 80000, 'aarav': 160000}),
        myIds: {'vivek'},
        payerName: 'Aarav',
      );
      final r = (await row('e1'))!;
      expect(r.myShare, const Money(80000));
      expect(r.status, TransactionStatus.sorted);
    });

    test('deleted, it is set aside', () async {
      await txs.syncSharedExpense(
        expense(),
        myIds: {'vivek'},
        payerName: 'Aarav',
      );
      await txs.syncSharedExpense(
        expense(deleted: true),
        myIds: {'vivek'},
        payerName: 'Aarav',
      );
      expect((await row('e1'))!.status, TransactionStatus.ignored);
    });

    test('with nothing for me, nothing is made', () async {
      await txs.syncSharedExpense(
        expense(shares: {'aarav': 240000}),
        myIds: {'vivek'},
        payerName: 'Aarav',
      );
      expect(await row('e1'), isNull);
    });

    test('a share for a guest I took over is mine', () async {
      await txs.syncSharedExpense(
        expense(shares: {'g_diya': 50000, 'aarav': 190000}),
        myIds: {'vivek', 'g_diya'},
        payerName: 'Aarav',
      );
      expect((await row('e1'))!.myShare, const Money(50000));
    });
  });

  group('my own SMS payment, split', () {
    Future<MoneyTransaction> smsPayment() async {
      final r = await txs.saveSms(
        sender: 'VM-BANK',
        body: 'Rs 2,400.00 debited from A/c XX4821 to SPICE COURT.',
        sentAt: dec23,
        receivedAt: dec23,
      ) as SmsPending;
      return r.transaction;
    }

    test('counts only my share, and the sync adds no copy', () async {
      final tx = await smsPayment();
      final food = (await DriftCategoryRepository(db).active()).first;
      await txs.linkSplit(
        tx.id,
        groupId: 'goa',
        expenseId: 'e9',
        myShare: const Money(60000),
        categoryId: food.id,
      );
      await txs.syncSharedExpense(
        expense(id: 'e9', paidBy: 'vivek'),
        myIds: {'vivek'},
        payerName: 'You',
      );
      final all = await db.select(db.transactions).get();
      expect(all, hasLength(1));
      expect((await txs.byId(tx.id))!.myShare, const Money(60000));
      expect(await spent(), const Money(60000));
    });

    test('if the split is deleted, the whole payment is mine again', () async {
      final tx = await smsPayment();
      final food = (await DriftCategoryRepository(db).active()).first;
      await txs.linkSplit(
        tx.id,
        groupId: 'goa',
        expenseId: 'e9',
        myShare: const Money(60000),
        categoryId: food.id,
      );
      await txs.syncSharedExpense(
        expense(id: 'e9', paidBy: 'vivek', deleted: true),
        myIds: {'vivek'},
        payerName: 'You',
      );
      expect((await txs.byId(tx.id))!.myShare, const Money(240000));
    });
  });

  group('a bill I added without its payment', () {
    Future<MoneyTransaction> bank({Duration after = Duration.zero}) async {
      final at = dec23.add(after);
      return (await txs.saveSms(
        sender: 'VM-BANK',
        body: 'Rs 2,400.00 debited from A/c XX4821 to SPICE COURT.',
        sentAt: at,
        receivedAt: at,
      ) as SmsPending).transaction;
    }

    Future<void> sync({
      bool deleted = false,
      int total = 240000,
      Map<String, int> shares = const {'vivek': 60000, 'aarav': 180000},
    }) => txs.syncSharedExpense(
      expense(paidBy: 'vivek', deleted: deleted, total: total, shares: shares),
      myIds: {'vivek'},
      payerName: 'You',
    );

    Future<String> category(int i) async =>
        (await DriftCategoryRepository(db).active())[i].id;

    Future<MoneyTransaction?> asked(String id) async =>
        (await txs.sortDetails(id))!.possibleDuplicate;

    Future<MoneyTransaction> typedIn() async => txs.addPayment(
      type: TransactionType.expense,
      amount: const Money(240000),
      accountId: (await db.select(db.accounts).get()).first.id,
      categoryId: await category(0),
      occurredAt: dec23,
    );

    test('then its bank SMS: one payment, my share, my category', () async {
      await sync();
      final bill = (await row('e1'))!;
      await txs.sortInto(bill.id, await category(1));
      final sms = await bank(after: const Duration(hours: 3));
      expect((await asked(sms.id))!.id, bill.id);
      await txs.markDuplicate(sms.id);

      final kept = (await row('e1'))!;
      expect(kept.id, sms.id);
      expect(kept.status, TransactionStatus.sorted);
      expect(kept.categoryId, await category(1));
      expect(kept.accountId, isNotNull);
      expect(await spent(), const Money(60000));
      expect((await txs.byId(bill.id))!.status, TransactionStatus.ignored);

      // The next sync changes nothing and brings no copy back.
      await sync();
      expect(await db.select(db.transactions).get(), hasLength(2));
      expect(await txs.watchPending().first, isEmpty);
      expect(await spent(), const Money(60000));
      // Deleting the bill leaves what my bank says I paid.
      await sync(deleted: true);
      expect(await spent(), const Money(240000));
    });

    test('after its bank SMS was sorted: Sort asks about the bill', () async {
      final sms = await bank();
      await txs.sortInto(sms.id, await category(0));
      await sync();
      final bill = (await row('e1'))!;
      expect(bill.status, TransactionStatus.pending);
      expect((await asked(bill.id))!.id, sms.id);
      await txs.markDuplicate(bill.id);
      await sync();
      expect(await txs.watchPending().first, isEmpty);
      expect((await row('e1'))!.id, sms.id);
      expect((await row('e1'))!.categoryId, await category(0));
      expect(await spent(), const Money(60000));
    });

    test('both waiting: one is left to sort', () async {
      final sms = await bank();
      await sync();
      await txs.markDuplicate((await row('e1'))!.id);
      final left = (await txs.watchPending().first).single;
      expect(left.id, sms.id);
      expect(left.myShare, const Money(60000));
      expect(await asked(sms.id), isNull);
    });

    test('a bill all for others also asks, when the payment is here', () async {
      final sms = await bank();
      await txs.sortInto(sms.id, await category(0));
      await sync(shares: {'aarav': 240000});
      final bill = (await txs.watchPending().first).single;
      await txs.markDuplicate(bill.id);
      expect(await spent(), Money.zero);
    });

    test('a payment typed in becomes the bill, and its SMS fits too', () async {
      final mine = await typedIn();
      await sync();
      final bill = (await row('e1'))!;
      expect((await asked(bill.id))!.id, mine.id);
      await txs.markDuplicate(bill.id);
      expect((await row('e1'))!.id, mine.id);
      expect(await spent(), const Money(60000));

      // Its amount follows the bill, and the form can't undo the split.
      await sync(total: 200000, shares: {'vivek': 50000, 'aarav': 150000});
      expect((await txs.byId(mine.id))!.amount, const Money(200000));
      await txs.editPayment(
        mine.id,
        amount: const Money(100),
        accountId: mine.accountId!,
        categoryId: await category(0),
        occurredAt: dec23,
      );
      expect(await spent(), const Money(50000));
      await sync();

      final sms = await bank(after: const Duration(hours: 1));
      expect((await asked(sms.id))!.id, mine.id);
      await txs.markDuplicate(sms.id);
      expect(await txs.watchPending().first, isEmpty);
      expect(await spent(), const Money(60000));
      await sync(deleted: true);
      expect(await spent(), const Money(240000));
    });

    test('typing it in after the bill is asked about', () async {
      await sync();
      final bill = (await row('e1'))!;
      await txs.sortInto(bill.id, await category(0));
      final same = await txs.alreadySaved(
        type: TransactionType.expense,
        amount: const Money(240000),
        accountId: (await db.select(db.accounts).get()).first.id,
        occurredAt: dec23,
      );
      expect(same!.id, bill.id);
    });

    test('never for a bill a friend paid, or one already matched', () async {
      final sms = await bank();
      await txs.syncSharedExpense(
        expense(),
        myIds: {'vivek'},
        payerName: 'Aarav',
      );
      expect(await asked((await row('e1'))!.id), isNull);
      expect(await asked(sms.id), isNull);

      await txs.linkSplit(
        sms.id,
        groupId: 'goa',
        expenseId: 'e9',
        myShare: const Money(60000),
        categoryId: await category(0),
      );
      await sync();
      expect(await asked((await row('e1'))!.id), isNull);
    });
  });

  group('settle-ups', () {
    Settlement settle({String from = 'vivek', String to = 'aarav'}) =>
        Settlement(
          id: 's1',
          groupId: 'goa',
          from: from,
          to: to,
          amount: const Money(85000),
          date: dec23,
          method: SettleMethod.upi,
          createdBy: from,
        );

    test('are never spending (rule 4)', () async {
      await txs.syncSettlement(settle(), myIds: {'vivek'}, otherName: 'Aarav');
      final r = (await row('settlement:s1'))!;
      expect(r.type, TransactionType.transfer);
      expect(r.myShare, Money.zero);
      expect(r.note, 'Settle-up with Aarav');
      expect(await spent(), Money.zero);
    });

    test('the bank SMS for it is matched and counted once', () async {
      await txs.syncSettlement(settle(), myIds: {'vivek'}, otherName: 'Aarav');
      final sms = (await txs.saveSms(
        sender: 'VM-BANK',
        body: 'Sent Rs.850.00 From A/C XX4821 To aarav@ok',
        sentAt: dec23.add(const Duration(minutes: 3)),
        receivedAt: dec23.add(const Duration(minutes: 3)),
      ) as SmsPending).transaction;
      final details = (await txs.sortDetails(sms.id))!;
      expect(details.settleUp?.note, 'Settle-up with Aarav');

      await txs.linkSettleUp(sms.id, details.settleUp!.id);
      final linked = (await txs.byId(sms.id))!;
      expect(linked.type, TransactionType.transfer);
      expect(linked.status, TransactionStatus.sorted);
      expect(linked.myShare, Money.zero);
      expect(
        (await txs.byId(details.settleUp!.id))!.status,
        TransactionStatus.ignored,
      );
      expect(await txs.watchPending().first, isEmpty);
    });

    test('money paid back to me matches a bank credit', () async {
      await txs.syncSettlement(
        settle(from: 'aarav', to: 'vivek'),
        myIds: {'vivek'},
        otherName: 'Aarav',
      );
      final sms = (await txs.saveSms(
        sender: 'VM-BANK',
        body: 'Rs 850.00 credited to A/c XX4821 from AARAV.',
        sentAt: dec23,
        receivedAt: dec23,
      ) as SmsPending).transaction;
      expect(
        (await txs.sortDetails(sms.id))!.settleUp?.note,
        'Aarav paid you back',
      );
    });
  });

  test('the sync follows groups and makes the waiting rows', () async {
    final sync = SharedSync(shared: shared, local: txs, uid: 'vivek')..start();
    addTearDown(sync.stop);
    shared.seedGroup(goa);
    await pumpEventQueue();
    shared.seedExpense(expense());
    await pumpEventQueue();
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final r = (await row('e1'))!;
    expect(r.status, TransactionStatus.pending);
    expect(r.myShare, const Money(60000));
    expect(sync.myIdsIn(goa), {'vivek'});
  });
}
