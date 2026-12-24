import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';

import '../core/money.dart';
import '../domain/categories.dart';
import '../domain/models.dart';
import '../domain/repositories.dart';
import '../sms/sms_parser.dart';
import 'database.dart';

class DriftCategoryRepository implements CategoryRepository {
  DriftCategoryRepository(this._db);

  final AppDatabase _db;

  SimpleSelectStatement<$CategoriesTable, CategoryRow> _activeQuery() =>
      _db.select(_db.categories)
        ..where((c) => c.archived.equals(false))
        ..orderBy([(c) => OrderingTerm.asc(c.sortOrder)]);

  @override
  Stream<List<Category>> watchActive() =>
      _activeQuery().watch().map((rows) => rows.map(_category).toList());

  @override
  Future<List<Category>> active() async =>
      (await _activeQuery().get()).map(_category).toList();
}

class DriftAccountRepository implements AccountRepository {
  DriftAccountRepository(this._db);

  final AppDatabase _db;

  @override
  Future<Account> cash() async {
    final row =
        await (_db.select(_db.accounts)
              ..where((a) => a.type.equalsValue(AccountType.cash))
              ..where((a) => a.archived.equals(false))
              ..limit(1))
            .getSingle();
    return _account(row);
  }
}

class DriftTransactionRepository implements TransactionRepository {
  DriftTransactionRepository(this._db, {DateTime Function()? clock})
    : _now = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _now;

  @override
  Future<MoneyTransaction> addCashExpense({
    required Money amount,
    required String categoryId,
    required String whatFor,
    required DateTime occurredAt,
  }) async {
    final cash = await DriftAccountRepository(_db).cash();
    final now = _now().toUtc();
    final id = newId();
    await _db
        .into(_db.transactions)
        .insert(
          TransactionsCompanion.insert(
            id: id,
            type: TransactionType.expense,
            status: TransactionStatus.sorted,
            accountId: Value(cash.id),
            amountPaise: amount.paise,
            mySharePaise: amount.paise,
            categoryId: Value(categoryId),
            merchant: Value(whatFor.trim()),
            occurredAt: occurredAt.toUtc(),
            source: TransactionSource.manual,
            createdAt: now,
            updatedAt: now,
          ),
        );
    return (await byId(id))!;
  }

  @override
  Future<SmsSaveResult> saveSms({
    required String sender,
    required String body,
    required DateTime sentAt,
    required DateTime receivedAt,
  }) async {
    final hash = sha256
        .convert(
          utf8.encode(
            '$sender\n${sentAt.toUtc().millisecondsSinceEpoch}\n$body',
          ),
        )
        .toString();

    try {
      return await _db.transaction(
        () => _saveSms(sender, body, receivedAt, hash),
      );
    } catch (_) {
      // Another engine may have saved the same message at the same moment.
      if (await _smsExists(hash)) return const SmsDuplicate();
      rethrow;
    }
  }

  Future<bool> _smsExists(String hash) async =>
      await (_db.select(
        _db.smsMessages,
      )..where((s) => s.contentHash.equals(hash))).getSingleOrNull() !=
      null;

  Future<SmsSaveResult> _saveSms(
    String sender,
    String body,
    DateTime receivedAt,
    String hash,
  ) async {
    if (await _smsExists(hash)) return const SmsDuplicate();

    ParsedSms? parsed;
    var status = SmsParseStatus.failed;
    try {
      parsed = parseSms(body);
      status = parsed.isTransaction
          ? SmsParseStatus.parsed
          : SmsParseStatus.notTransaction;
    } catch (_) {
      // Kept as "failed" so a later parser can try again.
    }

    final smsId = newId();
    await _db
        .into(_db.smsMessages)
        .insert(
          SmsMessagesCompanion.insert(
            id: smsId,
            sender: sender,
            body: body,
            receivedAt: receivedAt.toUtc(),
            parseStatus: status,
            contentHash: hash,
          ),
        );
    if (parsed == null || !parsed.isTransaction) {
      return const SmsNotTransaction();
    }

    final isDebit = parsed.kind == SmsKind.debit;
    final amount = parsed.amountPaise!;
    final now = _now().toUtc();
    final id = newId();
    await _db
        .into(_db.transactions)
        .insert(
          TransactionsCompanion.insert(
            id: id,
            type: isDebit ? TransactionType.expense : TransactionType.income,
            status: TransactionStatus.pending,
            accountId: Value(await _accountFor(parsed)),
            amountPaise: amount,
            // Money in is not spending.
            mySharePaise: isDebit ? amount : 0,
            merchant: Value(parsed.merchant ?? ''),
            occurredAt: receivedAt.toUtc(),
            source: TransactionSource.sms,
            referenceNo: Value(parsed.referenceNo),
            smsId: Value(smsId),
            createdAt: now,
            updatedAt: now,
          ),
        );

    Category? suggested;
    final guess = isDebit ? guessCategory(parsed.merchant) : null;
    if (guess != null) {
      final row =
          await (_db.select(_db.categories)
                ..where((c) => c.name.equals(guess))
                ..where((c) => c.archived.equals(false))
                ..limit(1))
              .getSingleOrNull();
      if (row != null) suggested = _category(row);
    }
    return SmsPending((await byId(id))!, suggestedCategory: suggested);
  }

  /// The account the SMS names by its last digits, created the first time.
  Future<String?> _accountFor(ParsedSms parsed) async {
    final digits = parsed.lastDigits;
    if (digits == null) return null;
    final type = parsed.channel == PayChannel.card
        ? AccountType.card
        : AccountType.bank;

    final existing =
        await (_db.select(_db.accounts)
              ..where((a) => a.lastDigits.equals(digits))
              ..where((a) => a.type.equalsValue(type))
              ..where((a) => a.archived.equals(false))
              ..limit(1))
            .getSingleOrNull();
    if (existing != null) return existing.id;

    final id = newId();
    await _db
        .into(_db.accounts)
        .insert(
          AccountsCompanion.insert(
            id: id,
            name: '${type == AccountType.card ? 'Card' : 'Bank'} ••$digits',
            type: type,
            lastDigits: Value(digits),
          ),
        );
    return id;
  }

  @override
  Future<void> sortInto(String transactionId, String categoryId) async {
    await (_db.update(
      _db.transactions,
    )..where((t) => t.id.equals(transactionId))).write(
      TransactionsCompanion(
        status: const Value(TransactionStatus.sorted),
        categoryId: Value(categoryId),
        updatedAt: Value(_now().toUtc()),
      ),
    );
  }

  @override
  Future<void> markIncomeSorted(String transactionId) async {
    await (_db.update(_db.transactions)
          ..where((t) => t.id.equals(transactionId))
          ..where((t) => t.type.equalsValue(TransactionType.income)))
        .write(
          TransactionsCompanion(
            status: const Value(TransactionStatus.sorted),
            updatedAt: Value(_now().toUtc()),
          ),
        );
  }

  JoinedSelectStatement<HasResultSet, dynamic> _withCategory() =>
      _db.select(_db.transactions).join([
        leftOuterJoin(
          _db.categories,
          _db.categories.id.equalsExp(_db.transactions.categoryId),
        ),
      ]);

  MoneyTransaction _fromJoin(TypedResult r) => _transaction(
    r.readTable(_db.transactions),
    r.readTableOrNull(_db.categories),
  );

  @override
  Future<MoneyTransaction?> byId(String id) async {
    final row = await (_withCategory()..where(_db.transactions.id.equals(id)))
        .getSingleOrNull();
    return row == null ? null : _fromJoin(row);
  }

  @override
  Stream<MoneyTransaction?> watchById(String id) =>
      (_withCategory()..where(_db.transactions.id.equals(id)))
          .watchSingleOrNull()
          .map((row) => row == null ? null : _fromJoin(row));

  @override
  Future<String?> smsBodyFor(String transactionId) async {
    final s = _db.smsMessages;
    final t = _db.transactions;
    final query = _db.select(s).join([innerJoin(t, t.smsId.equalsExp(s.id))])
      ..where(t.id.equals(transactionId));
    final row = await query.getSingleOrNull();
    return row?.readTable(s).body;
  }

  @override
  Stream<Money> watchSpentInMonth(DateTime anyDayInMonth) {
    final local = anyDayInMonth.toLocal();
    final start = DateTime(local.year, local.month).toUtc();
    final end = DateTime(local.year, local.month + 1).toUtc();
    final t = _db.transactions;
    final total = t.mySharePaise.sum();
    final query = _db.selectOnly(t)
      ..addColumns([total])
      ..where(t.status.equalsValue(TransactionStatus.sorted))
      ..where(t.type.equalsValue(TransactionType.expense))
      ..where(t.occurredAt.isBiggerOrEqualValue(start))
      ..where(t.occurredAt.isSmallerThanValue(end));
    return query.watchSingle().map((r) => Money(r.read(total) ?? 0));
  }

  @override
  Stream<List<MoneyTransaction>> watchPending() {
    final t = _db.transactions;
    final query = _withCategory()
      ..where(t.status.equalsValue(TransactionStatus.pending))
      ..orderBy([
        OrderingTerm.desc(t.occurredAt),
        OrderingTerm.desc(t.createdAt),
      ]);
    return query.watch().map((rows) => rows.map(_fromJoin).toList());
  }

  @override
  Stream<List<MoneyTransaction>> watchRecent({int limit = 20}) {
    final t = _db.transactions;
    final query = _withCategory()
      ..where(t.status.equalsValue(TransactionStatus.sorted))
      ..orderBy([
        OrderingTerm.desc(t.occurredAt),
        OrderingTerm.desc(t.createdAt),
      ])
      ..limit(limit);
    return query.watch().map((rows) => rows.map(_fromJoin).toList());
  }

  @override
  Stream<List<SmsInboxItem>> watchSmsInbox({int limit = 50}) {
    final s = _db.smsMessages;
    final t = _db.transactions;
    final query =
        _db.select(s).join([
            leftOuterJoin(t, t.smsId.equalsExp(s.id)),
            leftOuterJoin(
              _db.categories,
              _db.categories.id.equalsExp(t.categoryId),
            ),
          ])
          ..orderBy([OrderingTerm.desc(s.receivedAt)])
          ..limit(limit);
    return query.watch().map(
      (rows) => [
        for (final r in rows)
          SmsInboxItem(
            smsId: r.readTable(s).id,
            receivedAt: r.readTable(s).receivedAt.toUtc(),
            parseStatus: r.readTable(s).parseStatus,
            transaction: switch (r.readTableOrNull(t)) {
              final row? => _transaction(
                row,
                r.readTableOrNull(_db.categories),
              ),
              null => null,
            },
          ),
      ],
    );
  }
}

Category _category(CategoryRow r) => Category(
  id: r.id,
  name: r.name,
  icon: r.icon,
  sortOrder: r.sortOrder,
  archived: r.archived,
);

Account _account(AccountRow r) => Account(
  id: r.id,
  name: r.name,
  type: r.type,
  lastDigits: r.lastDigits,
  archived: r.archived,
);

MoneyTransaction _transaction(TransactionRow r, CategoryRow? c) =>
    MoneyTransaction(
      id: r.id,
      type: r.type,
      status: r.status,
      amount: Money(r.amountPaise),
      myShare: Money(r.mySharePaise),
      merchant: r.merchant,
      note: r.note,
      occurredAt: r.occurredAt.toUtc(),
      source: r.source,
      accountId: r.accountId,
      categoryId: r.categoryId,
      categoryName: c?.name,
      referenceNo: r.referenceNo,
    );
