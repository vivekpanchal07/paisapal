import 'dart:async';

import 'package:drift/drift.dart';

import '../core/money.dart';
import '../domain/budget_math.dart';
import '../domain/budgets.dart';
import '../domain/models.dart';
import 'database.dart';

class DriftBudgetRepository implements BudgetRepository {
  DriftBudgetRepository(this._db, {DateTime Function()? clock})
    : _now = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _now;

  /// The month as UTC instants: [start, end).
  static (DateTime, DateTime) _range(String month) {
    final year = int.parse(month.substring(0, 4));
    final m = int.parse(month.substring(5, 7));
    return (DateTime(year, m).toUtc(), DateTime(year, m + 1).toUtc());
  }

  @override
  Future<void> ensureMonth(String month) => _db.transaction(() async {
    final has =
        await (_db.select(_db.budgets)
              ..where((b) => b.month.equals(month))
              ..limit(1))
            .getSingleOrNull() !=
        null;
    final hasAccounts =
        await (_db.select(_db.accountBudgets)
              ..where((b) => b.month.equals(month))
              ..limit(1))
            .getSingleOrNull() !=
        null;
    if (has || hasAccounts) return;

    final from = await _latestMonthBefore(month);
    if (from == null) return;
    final limits = await (_db.select(
      _db.budgets,
    )..where((b) => b.month.equals(from))).get();
    final accounts = await (_db.select(
      _db.accountBudgets,
    )..where((b) => b.month.equals(from))).get();
    await _db.batch((b) {
      for (final row in limits) {
        b.insert(
          _db.budgets,
          BudgetsCompanion.insert(
            id: newId(),
            month: month,
            categoryId: Value(row.categoryId),
            limitPaise: row.limitPaise,
          ),
        );
      }
      for (final row in accounts) {
        b.insert(
          _db.accountBudgets,
          AccountBudgetsCompanion.insert(
            id: newId(),
            month: month,
            accountId: row.accountId,
            amountPaise: row.amountPaise,
            keepAsidePaise: Value(row.keepAsidePaise),
          ),
        );
      }
    });
  });

  Future<String?> _latestMonthBefore(String month) async {
    Future<String?> latest(String table) async {
      final row = await _db
          .customSelect(
            'SELECT MAX(month) AS m FROM $table WHERE month < ?',
            variables: [Variable.withString(month)],
            readsFrom: {_db.budgets, _db.accountBudgets},
          )
          .getSingle();
      return row.readNullable<String>('m');
    }

    final a = await latest('budgets');
    final b = await latest('account_budgets');
    if (a == null) return b;
    if (b == null) return a;
    return a.compareTo(b) >= 0 ? a : b;
  }

  @override
  Stream<MonthBudget> watchMonth(DateTime now) {
    final month = monthKey(now);
    late final StreamController<MonthBudget> out;
    StreamSubscription<Set<TableUpdate>>? changes;
    var running = false;
    var again = false;

    // One read at a time; changes that arrive during a read cause one more.
    Future<void> refresh() async {
      if (running) {
        again = true;
        return;
      }
      running = true;
      try {
        do {
          again = false;
          final value = await _compute(month);
          if (!out.isClosed) out.add(value);
        } while (again && !out.isClosed);
      } catch (e, s) {
        if (!out.isClosed) out.addError(e, s);
      } finally {
        running = false;
      }
    }

    out = StreamController<MonthBudget>(
      onListen: () async {
        await ensureMonth(month);
        // Listen before the first read, so no change is missed in between.
        changes = _db
            .tableUpdates(
              TableUpdateQuery.onAllTables([
                _db.transactions,
                _db.budgets,
                _db.accountBudgets,
                _db.categories,
                _db.accounts,
              ]),
            )
            .listen((_) => refresh());
        await refresh();
      },
      onCancel: () async {
        await changes?.cancel();
        await out.close();
      },
    );
    return out.stream;
  }

  Future<MonthBudget> _compute(String month) async {
    final (start, end) = _range(month);
    final t = _db.transactions;

    // The user's share of sorted spending, per category.
    final share = t.mySharePaise.sum();
    final byCategory = <String?, int>{};
    final shareRows =
        await (_db.selectOnly(t)
              ..addColumns([t.categoryId, share])
              ..where(t.status.equalsValue(TransactionStatus.sorted))
              ..where(t.type.equalsValue(TransactionType.expense))
              ..where(t.occurredAt.isBiggerOrEqualValue(start))
              ..where(t.occurredAt.isSmallerThanValue(end))
              ..groupBy([t.categoryId]))
            .get();
    for (final r in shareRows) {
      byCategory[r.read(t.categoryId)] = r.read(share) ?? 0;
    }
    final spent = Money(byCategory.values.fold(0, (a, b) => a + b));

    final categories =
        await (_db.select(_db.categories)
              ..where((c) => c.archived.equals(false))
              ..orderBy([(c) => OrderingTerm.asc(c.sortOrder)]))
            .get();
    final limits = await (_db.select(
      _db.budgets,
    )..where((b) => b.month.equals(month))).get();

    BudgetLine? total;
    final lines = <BudgetLine>[];
    final limited = <String>{};
    for (final b in limits) {
      if (b.categoryId == null) {
        total = BudgetLine(
          budgetId: b.id,
          name: 'Monthly total',
          use: BudgetUse(limit: Money(b.limitPaise), spent: spent),
        );
        continue;
      }
      final category = categories.where((c) => c.id == b.categoryId);
      if (category.isEmpty) continue;
      limited.add(b.categoryId!);
      lines.add(
        BudgetLine(
          budgetId: b.id,
          categoryId: b.categoryId,
          name: category.first.name,
          use: BudgetUse(
            limit: Money(b.limitPaise),
            spent: Money(byCategory[b.categoryId] ?? 0),
          ),
        ),
      );
    }
    // Most used first, as in the design.
    lines.sort((a, b) => b.use.fraction.compareTo(a.use.fraction));

    final unlimited = [
      for (final c in categories)
        if (!limited.contains(c.id))
          UnlimitedCategory(name: c.name, spent: Money(byCategory[c.id] ?? 0)),
    ];

    return MonthBudget(
      month: month,
      spent: spent,
      total: total,
      categories: lines,
      unlimited: unlimited,
      accounts: await _accountLines(month, start, end),
    );
  }

  /// Money that left each account this month: the full amount of payments
  /// and transfers out, sorted or still waiting. Set-aside rows, money in and
  /// refunds are left out.
  Future<List<AccountLine>> _accountLines(
    String month,
    DateTime start,
    DateTime end,
  ) async {
    final ab = _db.accountBudgets;
    final rows =
        await (_db.select(ab).join([
                innerJoin(
                  _db.accounts,
                  _db.accounts.id.equalsExp(ab.accountId),
                ),
              ])
              ..where(ab.month.equals(month))
              ..where(_db.accounts.archived.equals(false)))
            .get();
    if (rows.isEmpty) return const [];

    final t = _db.transactions;
    final out = t.amountPaise.sum();
    final usedRows =
        await (_db.selectOnly(t)
              ..addColumns([t.accountId, out])
              ..where(
                t.accountId.isIn(rows.map((r) => r.readTable(ab).accountId)),
              )
              ..where(t.status.equalsValue(TransactionStatus.ignored).not())
              ..where(
                t.type.equalsValue(TransactionType.expense) |
                    t.type.equalsValue(TransactionType.transfer),
              )
              ..where(t.refundOfId.isNull())
              ..where(t.occurredAt.isBiggerOrEqualValue(start))
              ..where(t.occurredAt.isSmallerThanValue(end))
              ..groupBy([t.accountId]))
            .get();
    final used = {
      for (final r in usedRows) r.read(t.accountId): r.read(out) ?? 0,
    };

    return [
      for (final r in rows)
        AccountLine(
          accountBudgetId: r.readTable(ab).id,
          accountId: r.readTable(ab).accountId,
          name: r.readTable(_db.accounts).name,
          use: AccountUse(
            amount: Money(r.readTable(ab).amountPaise),
            keepAside: Money(r.readTable(ab).keepAsidePaise),
            used: Money(used[r.readTable(ab).accountId] ?? 0),
          ),
        ),
    ];
  }

  @override
  Future<BudgetDraft> draft(String month) async {
    await ensureMonth(month);
    final categories =
        await (_db.select(_db.categories)
              ..where((c) => c.archived.equals(false))
              ..orderBy([(c) => OrderingTerm.asc(c.sortOrder)]))
            .get();
    final accounts =
        await (_db.select(_db.accounts)
              ..where((a) => a.archived.equals(false))
              ..orderBy([(a) => OrderingTerm.asc(a.name)]))
            .get();
    final limits = await (_db.select(
      _db.budgets,
    )..where((b) => b.month.equals(month))).get();
    final amounts = await (_db.select(
      _db.accountBudgets,
    )..where((b) => b.month.equals(month))).get();

    Money? limitFor(String? categoryId) {
      final row = limits.where((b) => b.categoryId == categoryId);
      return row.isEmpty ? null : Money(row.first.limitPaise);
    }

    return BudgetDraft(
      month: month,
      total: limitFor(null),
      categories: [
        for (final c in categories)
          (id: c.id, name: c.name, limit: limitFor(c.id)),
      ],
      accounts: [
        for (final a in accounts)
          switch (amounts.where((b) => b.accountId == a.id).firstOrNull) {
            final row? => (
              id: a.id,
              name: a.name,
              amount: Money(row.amountPaise),
              keepAside: Money(row.keepAsidePaise),
            ),
            null => (
              id: a.id,
              name: a.name,
              amount: null,
              keepAside: Money.zero,
            ),
          },
      ],
    );
  }

  @override
  Future<void> saveMonth({
    required String month,
    required Money? total,
    required Map<String, Money?> categoryLimits,
    required Map<String, ({Money? amount, Money keepAside})> accounts,
  }) => _db.transaction(() async {
    final existing = await (_db.select(
      _db.budgets,
    )..where((b) => b.month.equals(month))).get();

    Future<void> setLimit(String? categoryId, Money? limit) async {
      final row = existing.where((b) => b.categoryId == categoryId).firstOrNull;
      if (limit == null || limit.isZero) {
        if (row == null) return;
        await (_db.delete(
          _db.budgetAlerts,
        )..where((a) => a.budgetId.equals(row.id))).go();
        await (_db.delete(_db.budgets)..where((b) => b.id.equals(row.id))).go();
        return;
      }
      if (row == null) {
        await _db
            .into(_db.budgets)
            .insert(
              BudgetsCompanion.insert(
                id: newId(),
                month: month,
                categoryId: Value(categoryId),
                limitPaise: limit.paise,
              ),
            );
        return;
      }
      if (row.limitPaise == limit.paise) return;
      // A new limit: its 80% and 100% alerts may be sent again.
      await (_db.delete(
        _db.budgetAlerts,
      )..where((a) => a.budgetId.equals(row.id))).go();
      await (_db.update(_db.budgets)..where((b) => b.id.equals(row.id))).write(
        BudgetsCompanion(limitPaise: Value(limit.paise)),
      );
    }

    await setLimit(null, total);
    for (final MapEntry(key: id, value: limit) in categoryLimits.entries) {
      await setLimit(id, limit);
    }

    final rows = await (_db.select(
      _db.accountBudgets,
    )..where((b) => b.month.equals(month))).get();
    for (final MapEntry(key: accountId, value: v) in accounts.entries) {
      final row = rows.where((r) => r.accountId == accountId).firstOrNull;
      final amount = v.amount;
      if (amount == null || amount.isZero) {
        if (row != null) {
          await (_db.delete(
            _db.accountBudgets,
          )..where((b) => b.id.equals(row.id))).go();
        }
        continue;
      }
      if (row == null) {
        await _db
            .into(_db.accountBudgets)
            .insert(
              AccountBudgetsCompanion.insert(
                id: newId(),
                month: month,
                accountId: accountId,
                amountPaise: amount.paise,
                keepAsidePaise: Value(v.keepAside.paise),
              ),
            );
      } else if (row.amountPaise != amount.paise ||
          row.keepAsidePaise != v.keepAside.paise) {
        await (_db.update(
          _db.accountBudgets,
        )..where((b) => b.id.equals(row.id))).write(
          AccountBudgetsCompanion(
            amountPaise: Value(amount.paise),
            keepAsidePaise: Value(v.keepAside.paise),
            alertedAt: const Value(null),
          ),
        );
      }
    }
  });

  @override
  Future<List<DueAlert>> takeDueAlerts(DateTime now) async {
    final month = monthKey(now);
    await ensureMonth(month);
    final budget = await _compute(month);
    final due = <DueAlert>[];

    for (final line in [?budget.total, ...budget.categories]) {
      var highest = 0;
      for (final threshold in line.use.thresholdsReached) {
        // Only the engine whose insert lands sends the alert.
        final inserted = await _db.customUpdate(
          'INSERT OR IGNORE INTO budget_alerts (budget_id, threshold, sent_at) '
          'VALUES (?, ?, ?)',
          variables: [
            Variable.withString(line.budgetId),
            Variable.withInt(threshold),
            Variable.withDateTime(_now().toUtc()),
          ],
          updates: {_db.budgetAlerts},
          updateKind: UpdateKind.insert,
        );
        if (inserted > 0 && threshold > highest) highest = threshold;
      }
      // Jumping past both at once sends only the 100% one.
      if (highest > 0) {
        due.add(
          BudgetAlertDue(
            budgetId: line.budgetId,
            name: line.name,
            threshold: highest,
            use: line.use,
            isTotal: line.categoryId == null,
          ),
        );
      }
    }

    for (final account in budget.accounts) {
      if (!account.use.onlyKeptAsideLeft) continue;
      final marked = await _db.customUpdate(
        'UPDATE account_budgets SET alerted_at = ? '
        'WHERE id = ? AND alerted_at IS NULL',
        variables: [
          Variable.withDateTime(_now().toUtc()),
          Variable.withString(account.accountBudgetId),
        ],
        updates: {_db.accountBudgets},
      );
      if (marked > 0) {
        due.add(
          AccountAlertDue(
            accountBudgetId: account.accountBudgetId,
            name: account.name,
            use: account.use,
          ),
        );
      }
    }
    return due;
  }
}
