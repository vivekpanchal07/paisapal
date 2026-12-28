import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';

import '../core/money.dart';
import '../domain/budget_math.dart';
import '../domain/categories.dart';
import '../domain/merchant_key.dart';
import '../domain/models.dart';
import '../domain/reports.dart';
import '../domain/repositories.dart';
import '../domain/shared.dart';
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

  @override
  Stream<List<Category>> watchAll() =>
      (_db.select(_db.categories)..orderBy([
            (c) => OrderingTerm.asc(c.archived),
            (c) => OrderingTerm.asc(c.sortOrder),
          ]))
          .watch()
          .map((rows) => rows.map(_category).toList());

  Future<bool> _nameTaken(String name, {String? except}) async {
    final rows = await _db.select(_db.categories).get();
    final wanted = name.trim().toLowerCase();
    return rows.any(
      (r) => r.id != except && r.name.trim().toLowerCase() == wanted,
    );
  }

  @override
  Future<Category?> add(String name) async {
    final clean = name.trim();
    if (clean.isEmpty || await _nameTaken(clean)) return null;
    final rows = await _db.select(_db.categories).get();
    final order = rows.fold(-1, (m, r) => r.sortOrder > m ? r.sortOrder : m);
    final id = newId();
    await _db
        .into(_db.categories)
        .insert(
          CategoriesCompanion.insert(
            id: id,
            name: clean,
            icon: 'other',
            sortOrder: order + 1,
          ),
        );
    return Category(id: id, name: clean, icon: 'other', sortOrder: order + 1);
  }

  @override
  Future<bool> rename(String id, String name) async {
    final clean = name.trim();
    if (clean.isEmpty || await _nameTaken(clean, except: id)) return false;
    await (_db.update(_db.categories)..where((c) => c.id.equals(id))).write(
      CategoriesCompanion(name: Value(clean)),
    );
    return true;
  }

  @override
  Future<void> setArchived(String id, bool archived) =>
      (_db.update(_db.categories)..where((c) => c.id.equals(id))).write(
        CategoriesCompanion(archived: Value(archived)),
      );

  @override
  Future<int> paymentCount(String id) async {
    final count = _db.transactions.id.count();
    final row =
        await (_db.selectOnly(_db.transactions)
              ..addColumns([count])
              ..where(_db.transactions.categoryId.equals(id)))
            .getSingle();
    return row.read(count) ?? 0;
  }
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
    bool fromInbox = false,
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
        () async => fromInbox && await _receivedAlready(body, receivedAt)
            ? const SmsDuplicate()
            : await _saveSms(sender, body, receivedAt, hash),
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

  /// The SMS receiver already saved this text at about this time.
  Future<bool> _receivedAlready(String body, DateTime receivedAt) async {
    const near = Duration(minutes: 2);
    final at = receivedAt.toUtc();
    final rows =
        await (_db.select(_db.smsMessages)..where(
              (s) =>
                  s.receivedAt.isBetweenValues(at.subtract(near), at.add(near)),
            ))
            .get();
    String plain(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();
    final text = plain(body);
    return rows.any((r) => plain(r.body) == text);
  }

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
    final type = isDebit ? TransactionType.expense : TransactionType.income;
    final amount = parsed.amountPaise!;

    // A second message about a payment already saved, with the same
    // reference number. The SMS is kept; no second payment is made.
    if (await _sameReference(parsed.referenceNo, type, amount, receivedAt)) {
      return const SmsDuplicate();
    }

    final now = _now().toUtc();
    final id = newId();
    await _db
        .into(_db.transactions)
        .insert(
          TransactionsCompanion.insert(
            id: id,
            type: type,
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

    final tx = (await byId(id))!;
    final hint = _sortHint(parsed.hint);
    return SmsPending(
      tx,
      suggestedCategory: isDebit && hint == SortHint.none
          ? (await _suggestionFor(tx.merchant)).$1
          : null,
      possibleDuplicate: await _possibleDuplicate(tx),
      hint: hint,
    );
  }

  static SortHint _sortHint(SmsHint hint) => switch (hint) {
    SmsHint.none => SortHint.none,
    SmsHint.cardBill => SortHint.cardBill,
    SmsHint.refund => SortHint.refund,
  };

  /// Same reference number, same direction, same amount, within 3 days.
  /// A transfer already confirmed also counts, so its second half is not
  /// asked about again.
  Future<bool> _sameReference(
    String? reference,
    TransactionType type,
    int amountPaise,
    DateTime at,
  ) async {
    if (reference == null) return false;
    final t = _db.transactions;
    final query = _db.select(t)
      ..where((r) => r.referenceNo.equals(reference))
      ..where((r) => r.amountPaise.equals(amountPaise))
      ..where(
        (r) =>
            r.type.equalsValue(type) |
            r.type.equalsValue(TransactionType.transfer),
      )
      ..where(
        (r) => r.occurredAt.isBetweenValues(
          at.toUtc().subtract(const Duration(days: 3)),
          at.toUtc().add(const Duration(days: 3)),
        ),
      )
      ..limit(1);
    return await query.getSingleOrNull() != null;
  }

  /// Another SMS payment with the same amount and direction within 10
  /// minutes, on the same account or where an account is not known. Not
  /// certain, so the user is asked.
  Future<MoneyTransaction?> _possibleDuplicate(MoneyTransaction tx) async {
    if (tx.type == TransactionType.transfer) return null;
    final t = _db.transactions;
    final query = _withCategory()
      ..where(t.id.equals(tx.id).not())
      ..where(t.type.equalsValue(tx.type))
      ..where(t.amountPaise.equals(tx.amount.paise))
      ..where(t.source.equalsValue(TransactionSource.sms))
      ..where(t.status.equalsValue(TransactionStatus.ignored).not())
      ..where(
        t.occurredAt.isBetweenValues(
          tx.occurredAt.subtract(_sameMoment),
          tx.occurredAt.add(_sameMoment),
        ),
      )
      ..orderBy([OrderingTerm.asc(t.occurredAt)])
      ..limit(1);
    if (tx.accountId != null) {
      query.where(t.accountId.isNull() | t.accountId.equals(tx.accountId!));
    }
    final row = await query.getSingleOrNull();
    return row == null ? null : _fromJoin(row);
  }

  static const _sameMoment = Duration(minutes: 10);

  /// The other half of a transfer between own accounts or a card bill: the
  /// same amount going the other way, in another of the user's accounts.
  Future<MoneyTransaction?> _transferPartner(
    MoneyTransaction tx,
    SortHint hint,
  ) async {
    final accountId = tx.accountId;
    if (accountId == null || tx.type == TransactionType.transfer) return null;
    final other = tx.type == TransactionType.expense
        ? TransactionType.income
        : TransactionType.expense;
    // A card bill can take a day or two to reach the card.
    final window = hint == SortHint.cardBill
        ? const Duration(days: 3)
        : _sameMoment;
    final t = _db.transactions;
    final query = _withCategory()
      ..where(t.type.equalsValue(other))
      ..where(t.amountPaise.equals(tx.amount.paise))
      ..where(t.status.equalsValue(TransactionStatus.pending))
      ..where(t.accountId.isNotNull())
      ..where(t.accountId.equals(accountId).not())
      ..where(
        t.occurredAt.isBetweenValues(
          tx.occurredAt.subtract(window),
          tx.occurredAt.add(window),
        ),
      )
      ..orderBy([OrderingTerm.asc(t.occurredAt)])
      ..limit(1);
    final row = await query.getSingleOrNull();
    return row == null ? null : _fromJoin(row);
  }

  /// A merchant rule's category first, else a keyword guess.
  Future<(Category?, bool fromRule)> _suggestionFor(String merchant) async {
    if (merchant.isEmpty) return (null, false);
    final key = merchantKey(merchant);
    final rule =
        await (_db.select(_db.merchantRules).join([
                innerJoin(
                  _db.categories,
                  _db.categories.id.equalsExp(_db.merchantRules.categoryId),
                ),
              ])
              ..where(_db.merchantRules.merchantKey.equals(key))
              ..where(_db.categories.archived.equals(false)))
            .getSingleOrNull();
    if (rule != null) return (_category(rule.readTable(_db.categories)), true);

    final guess = guessCategory(merchant);
    if (guess == null) return (null, false);
    final row =
        await (_db.select(_db.categories)
              ..where((c) => c.name.equals(guess))
              ..where((c) => c.archived.equals(false))
              ..limit(1))
            .getSingleOrNull();
    return (row == null ? null : _category(row), false);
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
  Future<void> editCashExpense(
    String id, {
    required Money amount,
    required String whatFor,
    required DateTime occurredAt,
    required String categoryId,
  }) async {
    await (_db.update(_db.transactions)
          ..where((t) => t.id.equals(id))
          ..where((t) => t.source.equalsValue(TransactionSource.manual)))
        .write(
          TransactionsCompanion(
            amountPaise: Value(amount.paise),
            mySharePaise: Value(amount.paise),
            merchant: Value(whatFor.trim()),
            occurredAt: Value(occurredAt.toUtc()),
            categoryId: Value(categoryId),
            updatedAt: Value(_now().toUtc()),
          ),
        );
  }

  @override
  Future<void> deleteCashExpense(String id) async {
    await (_db.delete(_db.transactions)
          ..where((t) => t.id.equals(id))
          ..where((t) => t.source.equalsValue(TransactionSource.manual)))
        .go();
  }

  @override
  Future<MoneyTransaction?> bySharedExpenseId(String expenseId) async {
    final row = await _bySharedId(expenseId);
    return row == null ? null : byId(row.id);
  }

  @override
  Future<void> setNote(String id, String note) =>
      _write(id, TransactionsCompanion(note: Value(note.trim())));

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

  Future<void> _write(String id, TransactionsCompanion values) =>
      (_db.update(_db.transactions)..where((t) => t.id.equals(id))).write(
        values.copyWith(updatedAt: Value(_now().toUtc())),
      );

  @override
  Future<void> markNotExpense(
    String transactionId,
    NotExpenseKind kind, {
    String? partnerId,
  }) async {
    if (kind == NotExpenseKind.other) {
      await _write(
        transactionId,
        const TransactionsCompanion(
          status: Value(TransactionStatus.ignored),
          mySharePaise: Value(0),
          note: Value('Not spending'),
        ),
      );
      return;
    }

    final note = kind == NotExpenseKind.cardBill ? 'Card bill' : 'Transfer';
    await _db.transaction(() async {
      final tx = await byId(transactionId);
      if (tx == null) return;
      final partner = partnerId == null ? null : await byId(partnerId);

      // One row holds the transfer: money out of one account, into the other.
      final out = tx.type == TransactionType.income && partner != null
          ? partner
          : tx;
      final into = identical(out, tx) ? partner : tx;
      await _write(
        out.id,
        TransactionsCompanion(
          type: const Value(TransactionType.transfer),
          status: const Value(TransactionStatus.sorted),
          mySharePaise: const Value(0),
          categoryId: const Value(null),
          note: Value(note),
          // Money that only arrived (no other half known) has no "from".
          accountId: Value(
            out.type == TransactionType.income ? null : out.accountId,
          ),
          toAccountId: Value(
            out.type == TransactionType.income
                ? out.accountId
                : into?.accountId,
          ),
        ),
      );
      // The other half is the same money, so it is set aside.
      if (into != null) {
        await _write(
          into.id,
          TransactionsCompanion(
            type: const Value(TransactionType.transfer),
            status: const Value(TransactionStatus.ignored),
            mySharePaise: const Value(0),
            note: Value('$note, other half'),
          ),
        );
      }
    });
  }

  @override
  Future<void> markDuplicate(String transactionId) => _write(
    transactionId,
    const TransactionsCompanion(
      status: Value(TransactionStatus.ignored),
      note: Value('Same payment as another message'),
    ),
  );

  @override
  Future<void> linkRefund(String refundId, String originalId) async {
    final refund = await byId(refundId);
    final original = await byId(originalId);
    if (refund == null || original == null || original.amount.isZero) return;

    // The user's part of the money back, in the same ratio as the payment.
    // ₹1,200 back on a ₹1,200 bill where my share was ₹300 gives ₹300 back.
    final back = refund.amount > original.amount
        ? original.amount
        : refund.amount;
    final myPart = back.paise * original.myShare.paise ~/ original.amount.paise;
    await _write(
      refundId,
      TransactionsCompanion(
        type: const Value(TransactionType.expense),
        status: const Value(TransactionStatus.sorted),
        mySharePaise: Value(-myPart),
        categoryId: Value(original.categoryId),
        refundOfId: Value(originalId),
      ),
    );
  }

  @override
  Future<void> saveMerchantRule(String merchant, String categoryId) async {
    final key = merchantKey(merchant);
    if (key.isEmpty) return;
    final now = _now().toUtc();
    await _db
        .into(_db.merchantRules)
        .insert(
          MerchantRulesCompanion.insert(
            id: newId(),
            merchantKey: key,
            categoryId: categoryId,
            updatedAt: now,
          ),
          onConflict: DoUpdate(
            (old) => MerchantRulesCompanion(
              categoryId: Value(categoryId),
              updatedAt: Value(now),
            ),
            target: [_db.merchantRules.merchantKey],
          ),
        );
  }

  @override
  Future<SortDetails?> sortDetails(String transactionId) async {
    final tx = await byId(transactionId);
    if (tx == null) return null;
    final body = await _smsBody(transactionId);
    final hint = body == null ? SortHint.none : _sortHint(parseSms(body).hint);
    final pending = tx.status == TransactionStatus.pending;
    final suggestion = tx.type == TransactionType.expense
        ? await _suggestionFor(tx.merchant)
        : (null, false);
    final partner = pending ? await _transferPartner(tx, hint) : null;

    return SortDetails(
      transaction: tx,
      smsBody: body,
      hint: hint,
      suggested: suggestion.$1,
      fromRule: suggestion.$2,
      possibleDuplicate: pending ? await _possibleDuplicate(tx) : null,
      transferPartner: partner,
      accountName: await _accountName(tx.accountId),
      partnerAccountName: await _accountName(partner?.accountId),
      refundCandidates: pending && hint == SortHint.refund
          ? await _refundCandidates(tx)
          : const [],
      settleUp: pending && tx.source == TransactionSource.sms
          ? await _settleUpFor(tx)
          : null,
    );
  }

  /// A settle-up recorded in the app that this bank SMS is the money of:
  /// money out matches a settle-up I paid, money in one I was paid. Same
  /// amount, within 3 days, not matched to another SMS yet.
  Future<MoneyTransaction?> _settleUpFor(MoneyTransaction tx) async {
    if (tx.type == TransactionType.transfer) return null;
    final t = _db.transactions;
    final iPaid = tx.type == TransactionType.expense;
    final query = _withCategory()
      ..where(t.source.equalsValue(TransactionSource.settlement))
      ..where(t.status.equalsValue(TransactionStatus.sorted))
      ..where(t.smsId.isNull())
      ..where(t.amountPaise.equals(tx.amount.paise))
      // A settle-up I paid is stored with an account "from" (null) and
      // marked by its note; see syncSettlement.
      ..where(t.note.like(iPaid ? 'Settle-up with %' : '% paid you back'))
      ..where(
        t.occurredAt.isBetweenValues(
          tx.occurredAt.subtract(const Duration(days: 3)),
          tx.occurredAt.add(const Duration(days: 3)),
        ),
      )
      ..orderBy([OrderingTerm.desc(t.occurredAt)])
      ..limit(1);
    final row = await query.getSingleOrNull();
    return row == null ? null : _fromJoin(row);
  }

  // ---- Sharing --------------------------------------------------------------

  @override
  Future<void> linkSplit(
    String transactionId, {
    required String groupId,
    required String expenseId,
    required Money myShare,
    required String categoryId,
  }) => _write(
    transactionId,
    TransactionsCompanion(
      status: const Value(TransactionStatus.sorted),
      categoryId: Value(categoryId),
      mySharePaise: Value(myShare.paise),
      sharedGroupId: Value(groupId),
      sharedExpenseId: Value(expenseId),
    ),
  );

  Future<TransactionRow?> _bySharedId(String sharedId) =>
      (_db.select(_db.transactions)
            ..where((t) => t.sharedExpenseId.equals(sharedId))
            ..limit(1))
          .getSingleOrNull();

  @override
  Future<void> syncSharedExpense(
    SharedExpense e, {
    required Set<String> myIds,
    required String payerName,
  }) async {
    final mine = myIds.fold<int>(0, (s, id) => s + (e.shares[id]?.paise ?? 0));
    final iPaid = myIds.contains(e.paidBy);
    final existing = await _bySharedId(e.id);

    // Gone, or nothing of it is mine any more: set the local row aside.
    if (e.deleted || (mine == 0 && !iPaid)) {
      if (existing != null && existing.status != TransactionStatus.ignored) {
        await _write(
          existing.id,
          // My own SMS payment counts as mine again once the split is gone.
          existing.source == TransactionSource.sms
              ? TransactionsCompanion(
                  mySharePaise: Value(existing.amountPaise),
                  sharedGroupId: const Value(null),
                  sharedExpenseId: const Value(null),
                )
              : const TransactionsCompanion(
                  status: Value(TransactionStatus.ignored),
                ),
        );
      }
      return;
    }

    if (existing != null) {
      if (existing.mySharePaise != mine ||
          existing.merchant != e.title ||
          (existing.status == TransactionStatus.ignored &&
              existing.source != TransactionSource.sms)) {
        await _write(
          existing.id,
          TransactionsCompanion(
            mySharePaise: Value(mine),
            merchant: Value(e.title),
            status: existing.status == TransactionStatus.ignored
                ? const Value(TransactionStatus.pending)
                : const Value.absent(),
          ),
        );
      }
      return;
    }

    // New to this phone: a friend's payment with a share for me, or one I
    // added in a group without a bank message. It waits for a category.
    final now = _now().toUtc();
    await _db
        .into(_db.transactions)
        .insert(
          TransactionsCompanion.insert(
            id: newId(),
            type: TransactionType.expense,
            status: mine == 0
                ? TransactionStatus.sorted
                : TransactionStatus.pending,
            amountPaise: iPaid ? e.amount.paise : 0,
            mySharePaise: mine,
            merchant: Value(e.title),
            note: Value(iPaid ? '' : '$payerName paid ${e.amount.format()}'),
            occurredAt: e.date.toUtc(),
            source: TransactionSource.split,
            sharedGroupId: Value(e.groupId),
            sharedExpenseId: Value(e.id),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  @override
  Future<void> syncSettlement(
    Settlement s, {
    required Set<String> myIds,
    required String otherName,
  }) async {
    final iPaid = myIds.contains(s.from);
    final iGot = myIds.contains(s.to);
    final key = 'settlement:${s.id}';
    final existing = await _bySharedId(key);
    if (s.deleted || !(iPaid || iGot)) {
      if (existing != null) {
        await _write(
          existing.id,
          const TransactionsCompanion(status: Value(TransactionStatus.ignored)),
        );
      }
      return;
    }
    if (existing != null) return;

    final now = _now().toUtc();
    await _db
        .into(_db.transactions)
        .insert(
          TransactionsCompanion.insert(
            id: newId(),
            type: TransactionType.transfer,
            status: TransactionStatus.sorted,
            amountPaise: s.amount.paise,
            mySharePaise: 0,
            note: Value(
              iPaid ? 'Settle-up with $otherName' : '$otherName paid you back',
            ),
            occurredAt: s.date.toUtc(),
            source: TransactionSource.settlement,
            sharedGroupId: Value(s.groupId),
            sharedExpenseId: Value(key),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  @override
  Future<void> linkSettleUp(String smsTransactionId, String settlementRowId) {
    return _db.transaction(() async {
      final sms = await byId(smsTransactionId);
      final record = await byId(settlementRowId);
      if (sms == null || record == null) return;
      // The SMS row keeps the account, so account amounts see the money move.
      await _write(
        smsTransactionId,
        TransactionsCompanion(
          type: const Value(TransactionType.transfer),
          status: const Value(TransactionStatus.sorted),
          mySharePaise: const Value(0),
          categoryId: const Value(null),
          note: Value(record.note),
        ),
      );
      final smsRow = await (_db.select(
        _db.transactions,
      )..where((t) => t.id.equals(smsTransactionId))).getSingle();
      await _write(
        settlementRowId,
        TransactionsCompanion(
          status: const Value(TransactionStatus.ignored),
          smsId: Value(smsRow.smsId),
        ),
      );
    });
  }

  Future<String?> _smsBody(String transactionId) async {
    final s = _db.smsMessages;
    final t = _db.transactions;
    final query = _db.select(s).join([innerJoin(t, t.smsId.equalsExp(s.id))])
      ..where(t.id.equals(transactionId));
    final row = await query.getSingleOrNull();
    return row?.readTable(s).body;
  }

  Future<String?> _accountName(String? id) async {
    if (id == null) return null;
    final row = await (_db.select(
      _db.accounts,
    )..where((a) => a.id.equals(id))).getSingleOrNull();
    return row?.name;
  }

  /// Sorted payments from the last 90 days with the same merchant or the
  /// same amount, newest first.
  Future<List<MoneyTransaction>> _refundCandidates(
    MoneyTransaction refund,
  ) async {
    final t = _db.transactions;
    final query = _withCategory()
      ..where(t.type.equalsValue(TransactionType.expense))
      ..where(t.status.equalsValue(TransactionStatus.sorted))
      ..where(t.refundOfId.isNull())
      ..where(t.mySharePaise.isBiggerThanValue(0))
      ..where(
        t.occurredAt.isBetweenValues(
          refund.occurredAt.subtract(const Duration(days: 90)),
          refund.occurredAt,
        ),
      )
      ..orderBy([OrderingTerm.desc(t.occurredAt)])
      ..limit(200);
    final key = refund.merchant.isEmpty ? null : merchantKey(refund.merchant);
    final rows = (await query.get()).map(_fromJoin);
    return rows
        .where(
          (p) =>
              p.amount == refund.amount ||
              (key != null && merchantKey(p.merchant) == key),
        )
        .take(5)
        .toList();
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
      toAccountId: r.toAccountId,
      refundOfId: r.refundOfId,
      sharedGroupId: r.sharedGroupId,
      sharedExpenseId: r.sharedExpenseId,
    );

/// Reports read straight from the transactions table (designs 33 and 34).
/// Spending is sorted expenses, my share only, as for budgets.
class DriftReportRepository implements ReportRepository {
  DriftReportRepository(this._db);

  final AppDatabase _db;

  static (DateTime, DateTime) _range(String first, String last) {
    final y1 = int.parse(first.substring(0, 4));
    final m1 = int.parse(first.substring(5, 7));
    final y2 = int.parse(last.substring(0, 4));
    final m2 = int.parse(last.substring(5, 7));
    return (DateTime(y1, m1).toUtc(), DateTime(y2, m2 + 1).toUtc());
  }

  /// (category, when, my share) of spending between two months, kept live.
  Stream<List<({String? categoryId, DateTime at, int paise})>> _spending(
    String first,
    String last,
  ) {
    final (start, end) = _range(first, last);
    final t = _db.transactions;
    final query = _db.selectOnly(t)
      ..addColumns([t.categoryId, t.occurredAt, t.mySharePaise])
      ..where(t.status.equalsValue(TransactionStatus.sorted))
      ..where(t.type.equalsValue(TransactionType.expense))
      ..where(t.occurredAt.isBiggerOrEqualValue(start))
      ..where(t.occurredAt.isSmallerThanValue(end));
    return query.watch().map(
      (rows) => [
        for (final r in rows)
          (
            categoryId: r.read(t.categoryId),
            at: r.read(t.occurredAt)!.toUtc(),
            paise: r.read(t.mySharePaise) ?? 0,
          ),
      ],
    );
  }

  @override
  Stream<MonthReport> watchMonth(String month) {
    final before = previousMonthKey(month);
    return _spending(before, month).asyncMap((rows) async {
      final names = {
        for (final c in await _db.select(_db.categories).get()) c.id: c.name,
      };
      final byCategory = <String?, int>{};
      var previous = 0;
      for (final r in rows) {
        if (monthKey(r.at) == month) {
          byCategory.update(
            r.categoryId,
            (v) => v + r.paise,
            ifAbsent: () => r.paise,
          );
        } else {
          previous += r.paise;
        }
      }
      return MonthReport(
        month: month,
        total: reportTotal(byCategory),
        lines: reportLines(byCategory, names),
        previousTotal: Money(previous < 0 ? 0 : previous),
      );
    });
  }

  @override
  Stream<List<MonthTotal>> watchTrend(String lastMonth, {int count = 6}) {
    final months = monthsEndingWith(lastMonth, count);
    return _spending(months.first, lastMonth).map(
      (rows) => monthTotals(months, [
        for (final r in rows) (at: r.at, paise: r.paise),
      ]),
    );
  }

  @override
  Future<List<MoneyTransaction>> allBetween(DateTime from, DateTime to) async {
    final start = DateTime(from.year, from.month, from.day).toUtc();
    final end = DateTime(to.year, to.month, to.day + 1).toUtc();
    final t = _db.transactions;
    final rows =
        await (_db.select(t).join([
                leftOuterJoin(
                  _db.categories,
                  _db.categories.id.equalsExp(t.categoryId),
                ),
              ])
              ..where(t.occurredAt.isBiggerOrEqualValue(start))
              ..where(t.occurredAt.isSmallerThanValue(end))
              ..orderBy([OrderingTerm.asc(t.occurredAt)]))
            .get();
    return [
      for (final r in rows)
        _transaction(
          r.readTable(_db.transactions),
          r.readTableOrNull(_db.categories),
        ),
    ];
  }

  @override
  Future<Map<String, String>> accountNames() async => {
    for (final a in await _db.select(_db.accounts).get()) a.id: a.name,
  };

  @override
  Stream<List<MoneyTransaction>> watchPayments(
    String month,
    String? categoryId,
  ) {
    final (start, end) = _range(month, month);
    final t = _db.transactions;
    final query =
        _db.select(t).join([
            leftOuterJoin(
              _db.categories,
              _db.categories.id.equalsExp(t.categoryId),
            ),
          ])
          ..where(t.status.equalsValue(TransactionStatus.sorted))
          ..where(t.type.equalsValue(TransactionType.expense))
          ..where(
            categoryId == null
                ? t.categoryId.isNull()
                : t.categoryId.equals(categoryId),
          )
          ..where(t.occurredAt.isBiggerOrEqualValue(start))
          ..where(t.occurredAt.isSmallerThanValue(end))
          ..orderBy([OrderingTerm.desc(t.occurredAt)]);
    return query.watch().map(
      (rows) => [
        for (final r in rows)
          _transaction(
            r.readTable(_db.transactions),
            r.readTableOrNull(_db.categories),
          ),
      ],
    );
  }
}
