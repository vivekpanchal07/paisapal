import 'package:drift/drift.dart' show DatabaseConnection, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paisapal/core/money.dart';
import 'package:paisapal/data/database.dart';
import 'package:paisapal/data/drift_budgets.dart';
import 'package:paisapal/data/drift_repositories.dart';
import 'package:paisapal/domain/budgets.dart';
import 'package:paisapal/domain/models.dart';
import 'package:paisapal/domain/repositories.dart';

import '../cash.dart';

void main() {
  late AppDatabase db;
  late DriftTransactionRepository txs;
  late DriftBudgetRepository budgets;
  final dec23 = DateTime(2026, 12, 23, 10);

  setUp(() {
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    txs = DriftTransactionRepository(db, clock: () => dec23);
    budgets = DriftBudgetRepository(db, clock: () => dec23);
  });
  tearDown(() => db.close());

  Future<String> cat(String name) async => (await DriftCategoryRepository(
    db,
  ).active()).firstWhere((c) => c.name == name).id;

  Future<void> cash(int rupees, String category, {DateTime? at}) async =>
      addCashExpense(
        db,
        amount: Money.rupees(rupees),
        categoryId: await cat(category),
        whatFor: '',
        occurredAt: at ?? dec23,
      );

  Future<MonthBudget> month() => budgets.watchMonth(dec23).first;

  Future<void> save({
    Money? total,
    Map<String, int?> limits = const {},
    Map<String, ({Money? amount, Money keepAside})> accounts = const {},
    String month = '2026-12',
  }) async => budgets.saveMonth(
    month: month,
    total: total,
    categoryLimits: {
      for (final MapEntry(key: name, value: r) in limits.entries)
        await cat(name): r == null ? null : Money.rupees(r),
    },
    accounts: accounts,
  );

  test('no budget yet', () async {
    expect((await month()).isEmpty, isTrue);
  });

  test('saves, reads back and updates a month', () async {
    await save(total: Money.rupees(30000), limits: {'Food': 8000, 'Fun': null});
    await cash(6480, 'Food');
    await cash(600, 'Fun');

    final b = await month();
    expect(b.total!.use.limit, Money.rupees(30000));
    expect(b.total!.use.spent, Money.rupees(7080));
    expect(b.categories.single.name, 'Food');
    expect(b.categories.single.use.label, 'Over 80%, ₹1,520 left');
    final fun = b.unlimited.firstWhere((u) => u.name == 'Fun');
    expect(fun.spent, Money.rupees(600));

    final draft = await budgets.draft('2026-12');
    expect(draft.total, Money.rupees(30000));
    expect(
      draft.categories.firstWhere((c) => c.name == 'Food').limit,
      Money.rupees(8000),
    );

    // An empty limit removes it.
    await save(total: Money.rupees(30000), limits: {'Food': null});
    expect((await month()).categories, isEmpty);
  });

  test('the month updates by itself after saving a budget', () async {
    final seen = <bool>[];
    final sub = budgets.watchMonth(dec23).listen((b) => seen.add(b.isEmpty));
    addTearDown(sub.cancel);
    await pumpEventQueue();
    expect(seen, [true]);

    await save(total: Money.rupees(30000));
    await pumpEventQueue();
    expect(seen.last, isFalse, reason: 'seen: $seen');
  });

  test('categories are most used first', () async {
    await save(limits: {'Food': 1000, 'Travel': 1000, 'Bills': 1000});
    await cash(200, 'Food');
    await cash(900, 'Travel');
    await cash(500, 'Bills');
    expect((await month()).categories.map((c) => c.name), [
      'Travel',
      'Bills',
      'Food',
    ]);
  });

  test('only my share of sorted spending counts', () async {
    await save(total: Money.rupees(10000));
    // Waiting, not yet sorted: left out.
    await txs.saveSms(
      sender: 'VM-BANK',
      body: 'Rs 500.00 debited from A/c XX4821 to CHAI POINT via UPI.',
      sentAt: dec23,
      receivedAt: dec23,
    );
    // A transfer: never spending.
    final t = (await txs.saveSms(
      sender: 'VM-BANK',
      body: 'Rs 9,000.00 debited from A/c XX4821 to VIVEK.',
      sentAt: dec23,
      receivedAt: dec23.add(const Duration(minutes: 20)),
    ) as SmsPending).transaction;
    await txs.markNotExpense(t.id, NotExpenseKind.ownTransfer);
    await cash(1200, 'Food');
    expect((await month()).total!.use.spent, Money.rupees(1200));
  });

  test('a new month copies the last month with a budget', () async {
    await save(
      month: '2026-11',
      total: Money.rupees(25000),
      limits: {'Food': 7000},
    );
    final b = await month();
    expect(b.month, '2026-12');
    expect(b.total!.use.limit, Money.rupees(25000));
    expect(b.categories.single.use.limit, Money.rupees(7000));

    // Changing December leaves November alone.
    await save(total: Money.rupees(30000));
    final nov = await budgets.draft('2026-11');
    expect(nov.total, Money.rupees(25000));
  });

  group('alerts', () {
    test('once at 80% and once at 100%', () async {
      await save(limits: {'Food': 1000});
      await cash(500, 'Food');
      expect(await budgets.takeDueAlerts(dec23), isEmpty);

      await cash(350, 'Food');
      final first = await budgets.takeDueAlerts(dec23);
      expect(first.single, isA<BudgetAlertDue>());
      expect((first.single as BudgetAlertDue).threshold, 80);
      expect(await budgets.takeDueAlerts(dec23), isEmpty);

      await cash(200, 'Food');
      final second = await budgets.takeDueAlerts(dec23);
      expect((second.single as BudgetAlertDue).threshold, 100);
      expect(await budgets.takeDueAlerts(dec23), isEmpty);
    });

    test('jumping past both sends only the 100% alert, once', () async {
      await save(total: Money.rupees(1000));
      await cash(1500, 'Shopping');
      final due = await budgets.takeDueAlerts(dec23);
      expect(due, hasLength(1));
      expect((due.single as BudgetAlertDue).threshold, 100);
      expect((due.single as BudgetAlertDue).isTotal, isTrue);
      expect(await budgets.takeDueAlerts(dec23), isEmpty);
    });

    test('a new limit can alert again', () async {
      await save(limits: {'Food': 1000});
      await cash(900, 'Food');
      expect(await budgets.takeDueAlerts(dec23), hasLength(1));
      await save(limits: {'Food': 1100});
      expect(await budgets.takeDueAlerts(dec23), hasLength(1));
    });
  });

  group('accounts', () {
    Future<String> bankAccount() async {
      await txs.saveSms(
        sender: 'VM-BANK',
        body: 'Rs 2,400.00 debited from A/c XX4821 to SPICE COURT via UPI.',
        sentAt: dec23,
        receivedAt: dec23,
      );
      return (await db.select(db.accounts).get())
          .firstWhere((a) => a.lastDigits == '4821')
          .id;
    }

    test('counts the full amount out, sorted or waiting', () async {
      final bank = await bankAccount();
      await save(
        accounts: {
          bank: (amount: Money.rupees(10000), keepAside: Money.rupees(2000)),
        },
      );
      // As if the ₹2,400 bill were split four ways: still ₹2,400 left HDFC.
      final bill = (await txs.watchPending().first).single;
      await txs.sortInto(bill.id, await cat('Food'));
      await (db.update(db.transactions)..where((t) => t.id.equals(bill.id)))
          .write(const TransactionsCompanion(mySharePaise: Value(60000)));

      // Money in does not add to it, and is not counted as used.
      await txs.saveSms(
        sender: 'VM-BANK',
        body: 'Rs 1,800.00 credited to A/c XX4821 from AARAV.',
        sentAt: dec23,
        receivedAt: dec23.add(const Duration(hours: 1)),
      );

      final line = (await month()).accounts.single;
      expect(line.name, 'Bank ••4821');
      expect(line.use.used, Money.rupees(2400));
      expect(line.use.free, Money.rupees(5600));
    });

    test('set-aside duplicates are not counted', () async {
      final bank = await bankAccount();
      await save(
        accounts: {bank: (amount: Money.rupees(5000), keepAside: Money.zero)},
      );
      final again = await txs.saveSms(
        sender: 'VM-BANK',
        body: 'Sent Rs.2,400.00 From A/C XX4821 To SPICE COURT',
        sentAt: dec23,
        receivedAt: dec23.add(const Duration(minutes: 2)),
      ) as SmsPending;
      await txs.markDuplicate(again.transaction.id);
      expect((await month()).accounts.single.use.used, Money.rupees(2400));
    });

    test('alerts once when only the kept-aside money is left', () async {
      final bank = await bankAccount();
      await save(
        accounts: {
          bank: (amount: Money.rupees(3000), keepAside: Money.rupees(600)),
        },
      );
      final due = await budgets.takeDueAlerts(dec23);
      expect(due.single, isA<AccountAlertDue>());
      expect(await budgets.takeDueAlerts(dec23), isEmpty);
    });

    test('an empty amount stops tracking it', () async {
      final bank = await bankAccount();
      await save(
        accounts: {bank: (amount: Money.rupees(5000), keepAside: Money.zero)},
      );
      await save(accounts: {bank: (amount: null, keepAside: Money.zero)});
      expect((await month()).accounts, isEmpty);
    });
  });
}
