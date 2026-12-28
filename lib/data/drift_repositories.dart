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
  Stream<List<Account>> watchAll() =>
      (_db.select(_db.accounts)..orderBy([
            (a) => OrderingTerm.asc(a.archived),
            (a) => OrderingTerm.asc(a.name.lower()),
          ]))
          .watch()
          .map((rows) => rows.map(_account).toList());

  static String? _digits(String? text) {
    final clean = text?.trim() ?? '';
    return clean.isEmpty ? null : clean;
  }

  /// Another account with this name, or of this type with these digits.
  Future<Account?> _clash(
    String name,
    AccountType type,
    String? digits, {
    String? except,
  }) async {
    final wanted = name.trim().toLowerCase();
    final rows = await _db.select(_db.accounts).get();
    final row = rows
        .where(
          (a) =>
              a.id != except &&
              (a.name.trim().toLowerCase() == wanted ||
                  (digits != null && a.lastDigits == digits && a.type == type)),
        )
        .firstOrNull;
    return row == null ? null : _account(row);
  }

  Future<Account> _byId(String id) async => _account(
    await (_db.select(_db.accounts)..where((a) => a.id.equals(id))).getSingle(),
  );

  @override
  Future<AccountSaved> add({
    required String name,
    required AccountType type,
    String? lastDigits,
  }) => _db.transaction(() async {
    final digits = _digits(lastDigits);
    if (await _clash(name, type, digits) case final clash?) {
      return (saved: null, clash: clash);
    }
    final id = newId();
    await _db
        .into(_db.accounts)
        .insert(
          AccountsCompanion.insert(
            id: id,
            name: name.trim(),
            type: type,
            lastDigits: Value(digits),
          ),
        );
    return (saved: await _byId(id), clash: null);
  });

  @override
  Future<AccountSaved> edit(
    String id, {
    required String name,
    String? lastDigits,
  }) => _db.transaction(() async {
    final digits = _digits(lastDigits);
    final now = await _byId(id);
    if (await _clash(name, now.type, digits, except: id) case final clash?) {
      return (saved: null, clash: clash);
    }
    await (_db.update(_db.accounts)..where((a) => a.id.equals(id))).write(
      AccountsCompanion(name: Value(name.trim()), lastDigits: Value(digits)),
    );
    return (saved: await _byId(id), clash: null);
  });

  @override
  Future<void> setArchived(String id, bool archived) =>
      (_db.update(_db.accounts)..where((a) => a.id.equals(id))).write(
        AccountsCompanion(archived: Value(archived)),
      );
}

class DriftTransactionRepository implements TransactionRepository {
  DriftTransactionRepository(this._db, {DateTime Function()? clock})
    : _now = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _now;

  @override
  Future<MoneyTransaction> addPayment({
    required TransactionType type,
    required Money amount,
    required String accountId,
    String? toAccountId,
    String? categoryId,
    String whatFor = '',
    required DateTime occurredAt,
  }) async {
    final now = _now().toUtc();
    final id = newId();
    await _db
        .into(_db.transactions)
        .insert(
          (await _byHand(
            type: type,
            amount: amount,
            accountId: accountId,
            toAccountId: toAccountId,
            categoryId: categoryId,
            whatFor: whatFor,
            occurredAt: occurredAt,
          )).copyWith(
            id: Value(id),
            type: Value(type),
            status: const Value(TransactionStatus.sorted),
            source: const Value(TransactionSource.manual),
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        );
    return (await byId(id))!;
  }

  @override
  Future<MoneyTransaction?> alreadySaved({
    required TransactionType type,
    required Money amount,
    required String accountId,
    String? toAccountId,
    required DateTime occurredAt,
    String? editing,
  }) async {
    if (editing != null) {
      final row = await (_db.select(
        _db.transactions,
      )..where((t) => t.id.equals(editing))).getSingleOrNull();
      if (row?.smsId != null) return null;
    }
    final cash = (await _cashAccounts()).contains(accountId);
    final transfer = type == TransactionType.transfer;
    bool fits(MoneyTransaction p) => transfer
        ? (p.accountId == null || p.accountId == accountId) &&
              (p.toAccountId == null || p.toAccountId == toAccountId)
        : cash || p.accountId == null || p.accountId == accountId;
    final near = await _sameAmountNear(
      amount,
      occurredAt.toUtc(),
      type: type,
      sources: const [TransactionSource.sms, TransactionSource.split],
      statuses: const [TransactionStatus.sorted],
    );
    return near.where(fits).firstOrNull;
  }

  static const _sameDayOrSo = Duration(days: 1);

  /// Payments of the same type and amount within a day of [at], nearest
  /// first. Refunds are left out.
  Future<List<MoneyTransaction>> _sameAmountNear(
    Money amount,
    DateTime at, {
    required TransactionType type,
    required List<TransactionSource> sources,
    required List<TransactionStatus> statuses,
  }) async {
    if (amount.isZero) return const [];
    final t = _db.transactions;
    final rows =
        await (_withCategory()
              ..where(t.type.equalsValue(type))
              ..where(t.amountPaise.equals(amount.paise))
              ..where(t.source.isInValues(sources))
              ..where(t.status.isInValues(statuses))
              ..where(t.refundOfId.isNull())
              ..where(
                t.occurredAt.isBetweenValues(
                  at.subtract(_sameDayOrSo),
                  at.add(_sameDayOrSo),
                ),
              ))
            .get();
    Duration apart(MoneyTransaction p) => p.occurredAt.difference(at).abs();
    return rows.map(_fromJoin).toList()
      ..sort((a, b) => apart(a).compareTo(apart(b)));
  }

  Future<Set<String>> _cashAccounts() async => {
    for (final a in await (_db.select(
      _db.accounts,
    )..where((a) => a.type.equalsValue(AccountType.cash))).get())
      a.id,
  };

  /// The columns the user fills in, checked for the kind of payment.
  Future<TransactionsCompanion> _byHand({
    required TransactionType type,
    required Money amount,
    required String accountId,
    required String? toAccountId,
    required String? categoryId,
    required String whatFor,
    required DateTime occurredAt,
  }) async {
    final expense = type == TransactionType.expense;
    final transfer = type == TransactionType.transfer;
    if (amount.paise <= 0) throw ArgumentError('No amount');
    if (expense && categoryId == null) throw ArgumentError('No category');
    if (transfer && (toAccountId == null || toAccountId == accountId)) {
      throw ArgumentError('A transfer needs two accounts');
    }
    final toCard =
        transfer &&
        (await (_db.select(
              _db.accounts,
            )..where((a) => a.id.equals(toAccountId!))).getSingle()).type ==
            AccountType.card;
    return TransactionsCompanion(
      amountPaise: Value(amount.paise),
      mySharePaise: Value(expense ? amount.paise : 0),
      accountId: Value(accountId),
      toAccountId: Value(transfer ? toAccountId : null),
      categoryId: Value(expense ? categoryId : null),
      merchant: Value(transfer ? '' : whatFor.trim()),
      note: Value(
        transfer
            ? toCard
                  ? 'Card bill'
                  : 'Transfer'
            : '',
      ),
      occurredAt: Value(occurredAt.toUtc()),
    );
  }

  @override
  Future<SmsSaveResult> saveSms({
    required String sender,
    required String body,
    required DateTime sentAt,
    required DateTime receivedAt,
    bool fromInbox = false,
    MessageSource source = MessageSource.sms,
    String? app,
  }) async {
    final hash = sha256
        .convert(
          utf8.encode(
            '$sender\n${sentAt.toUtc().millisecondsSinceEpoch}\n$body',
          ),
        )
        .toString();

    try {
      return await _db.transaction(() async {
        // Takes the write lock before reading. An SMS and a notification
        // about one payment arrive together, in two engines, and each must
        // see what the other saved.
        await _db.customStatement('UPDATE sms_messages SET id = id WHERE 0');
        // Apps show the same notification again when they update it.
        final mayRepeat = fromInbox || source == MessageSource.notification;
        if (mayRepeat &&
            await _receivedAlready(body, receivedAt, source, app)) {
          return const SmsDuplicate();
        }
        return _saveSms(sender, body, receivedAt, hash, source, app);
      });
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

  /// This text from the same place was already saved at about this time.
  Future<bool> _receivedAlready(
    String body,
    DateTime receivedAt,
    MessageSource source,
    String? app,
  ) async {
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
    return rows.any(
      (r) => r.source == source && r.app == app && plain(r.body) == text,
    );
  }

  Future<SmsSaveResult> _saveSms(
    String sender,
    String body,
    DateTime receivedAt,
    String hash,
    MessageSource source,
    String? app,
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
    // Only payments are kept from other apps.
    if (source != MessageSource.sms && status != SmsParseStatus.parsed) {
      return const SmsNotTransaction();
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
            source: Value(source),
            app: Value(app),
          ),
        );
    if (parsed == null || !parsed.isTransaction) {
      return const SmsNotTransaction();
    }

    // A second message about a payment already saved, with the same
    // reference number. The SMS is kept; no second payment is made.
    final same = await _sameReference(
      parsed.referenceNo,
      _typeOf(parsed),
      parsed.amountPaise!,
      receivedAt,
    );
    if (same != null) {
      final own = same.smsId == null ? null : await _message(same.smsId!);
      if (own != null && !_samePlace(own, source, app)) {
        await _setMergedInto(smsId, same.id);
        await _fillIn(same.id, parsed);
      }
      return const SmsDuplicate();
    }

    final other = await _fromAnotherPlace(smsId, parsed);
    if (other != null) {
      await _setMergedInto(smsId, other);
      await _fillIn(other, parsed);
      return const SmsDuplicate();
    }

    final isDebit = parsed.kind == SmsKind.debit;
    final id = await _addPending(parsed, smsId, receivedAt);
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

  static TransactionType _typeOf(ParsedSms parsed) =>
      parsed.kind == SmsKind.debit
      ? TransactionType.expense
      : TransactionType.income;

  Future<String> _addPending(
    ParsedSms parsed,
    String smsId,
    DateTime receivedAt,
  ) async {
    final type = _typeOf(parsed);
    final amount = parsed.amountPaise!;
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
            mySharePaise: type == TransactionType.expense ? amount : 0,
            merchant: Value(parsed.merchant ?? ''),
            occurredAt: receivedAt.toUtc(),
            source: TransactionSource.sms,
            referenceNo: Value(parsed.referenceNo),
            smsId: Value(smsId),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return id;
  }

  // ---- One payment from several places (step 8) -----------------------------

  Future<SmsMessageRow?> _message(String id) => (_db.select(
    _db.smsMessages,
  )..where((s) => s.id.equals(id))).getSingleOrNull();

  Future<void> _setMergedInto(String messageId, String transactionId) =>
      (_db.update(_db.smsMessages)..where((s) => s.id.equals(messageId))).write(
        SmsMessagesCompanion(mergedInto: Value(transactionId)),
      );

  /// SMS is one place, and each app's notifications another.
  static bool _samePlace(SmsMessageRow m, MessageSource source, String? app) =>
      m.source == source && m.app == app;

  /// Two account endings can be the same account: "4821" and "821".
  static bool _digitsFit(String? a, String? b) =>
      a == null || b == null || a.endsWith(b) || b.endsWith(a);

  /// The payment that a message from another place already made: the same
  /// amount and direction within 10 minutes, with no account or reference
  /// number that says otherwise. The oldest one that has no message from this
  /// place yet, so two equal payments in a row still count as two.
  Future<String?> _fromAnotherPlace(String messageId, ParsedSms parsed) async {
    final message = (await _message(messageId))!;
    final s = _db.smsMessages;
    final t = _db.transactions;
    final rows =
        await (_db.select(s).join([leftOuterJoin(t, t.smsId.equalsExp(s.id))])
              ..where(s.id.equals(messageId).not())
              ..where(s.parseStatus.equalsValue(SmsParseStatus.parsed))
              ..where(
                s.receivedAt.isBetweenValues(
                  message.receivedAt.subtract(_sameMoment),
                  message.receivedAt.add(_sameMoment),
                ),
              )
              ..orderBy([OrderingTerm.asc(s.receivedAt)]))
            .get();

    // The messages of each payment, oldest payment first.
    final byPayment = <String, List<SmsMessageRow>>{};
    for (final row in rows) {
      final m = row.readTable(s);
      final paymentId = row.readTableOrNull(t)?.id ?? m.mergedInto;
      if (paymentId == null) continue;
      final list = byPayment.putIfAbsent(paymentId, () => []);
      if (!list.any((other) => other.id == m.id)) list.add(m);
    }

    bool fits(SmsMessageRow m) {
      if (_samePlace(m, message.source, message.app)) return false;
      final p = parseSms(m.body);
      return p.kind == parsed.kind &&
          p.amountPaise == parsed.amountPaise &&
          _digitsFit(p.lastDigits, parsed.lastDigits) &&
          (p.referenceNo == null ||
              parsed.referenceNo == null ||
              p.referenceNo == parsed.referenceNo);
    }

    for (final MapEntry(key: id, value: messages) in byPayment.entries) {
      if (messages.every(fits) && await byId(id) != null) return id;
    }
    return null;
  }

  /// Adds what the first message did not say.
  Future<void> _fillIn(String transactionId, ParsedSms parsed) async {
    final tx = await byId(transactionId);
    if (tx == null || tx.source != TransactionSource.sms) return;
    final merchant = tx.merchant.isEmpty ? parsed.merchant : null;
    final reference = tx.referenceNo == null ? parsed.referenceNo : null;
    final account = tx.accountId == null && tx.type != TransactionType.transfer
        ? await _accountFor(parsed)
        : null;
    if (merchant == null && reference == null && account == null) return;
    await _write(
      transactionId,
      TransactionsCompanion(
        merchant: Value.absentIfNull(merchant),
        referenceNo: reference == null
            ? const Value.absent()
            : Value(reference),
        accountId: account == null ? const Value.absent() : Value(account),
      ),
    );
  }

  /// Takes back what only [parsed] said, when its message is split off.
  Future<void> _takeOut(String transactionId, ParsedSms parsed) async {
    final tx = await byId(transactionId);
    if (tx == null || tx.source != TransactionSource.sms) return;
    final left = [
      for (final m in await _messagesOf(transactionId))
        if (m.state != MessageState.separate) parseSms(m.body),
    ];
    final merchant =
        tx.merchant == parsed.merchant && left.every((p) => p.merchant == null);
    final reference =
        tx.referenceNo == parsed.referenceNo &&
        left.every((p) => p.referenceNo == null);
    final account =
        tx.type != TransactionType.transfer &&
        parsed.lastDigits != null &&
        tx.accountId == await _accountFor(parsed) &&
        left.every((p) => p.lastDigits == null);
    await _write(
      transactionId,
      TransactionsCompanion(
        merchant: merchant ? const Value('') : const Value.absent(),
        referenceNo: reference ? const Value(null) : const Value.absent(),
        accountId: account ? const Value(null) : const Value.absent(),
      ),
    );
  }

  /// The payment's own message, then the ones joined to it, oldest first. One
  /// split off again is listed only while its own payment waits in Sort.
  Future<List<PaymentMessage>> _messagesOf(String transactionId) async {
    final s = _db.smsMessages;
    final t = _db.transactions;
    final own = await (_db.select(s).join([
      innerJoin(t, t.smsId.equalsExp(s.id)),
    ])..where(t.id.equals(transactionId))).getSingleOrNull();
    final first = own?.readTable(s);
    final joined =
        await (_db.select(s).join([leftOuterJoin(t, t.smsId.equalsExp(s.id))])
              ..where(s.mergedInto.equals(transactionId))
              ..orderBy([OrderingTerm.asc(s.receivedAt)]))
            .get();
    final reference = first == null ? null : parseSms(first.body).referenceNo;

    PaymentMessage message(SmsMessageRow m, MessageState state) =>
        PaymentMessage(
          id: m.id,
          body: m.body,
          source: m.source,
          app: m.app,
          receivedAt: m.receivedAt.toUtc(),
          state: state,
        );
    return [
      if (first != null) message(first, MessageState.own),
      for (final row in joined)
        if (row.readTable(s) case final m when m.id != first?.id)
          if (row.readTableOrNull(t)?.status case final status?)
            if (status == TransactionStatus.pending)
              message(m, MessageState.separate)
            else
              ...const <PaymentMessage>[]
          else
            message(
              m,
              reference != null && parseSms(m.body).referenceNo == reference
                  ? MessageState.sameReference
                  : MessageState.merged,
            ),
    ];
  }

  Future<List<TransactionRow>> _paymentsOfMessage(String messageId) =>
      (_db.select(
        _db.transactions,
      )..where((t) => t.smsId.equals(messageId))).get();

  @override
  Future<void> undoMerge(String messageId) => _db.transaction(() async {
    final message = await _message(messageId);
    final from = message?.mergedInto;
    if (message == null || from == null) return;
    if ((await _paymentsOfMessage(messageId)).isNotEmpty) return;
    final parsed = parseSms(message.body);
    if (!parsed.isTransaction) return;
    await _addPending(parsed, messageId, message.receivedAt);
    await _takeOut(from, parsed);
  });

  @override
  Future<void> mergeAgain(String messageId) => _db.transaction(() async {
    final message = await _message(messageId);
    final into = message?.mergedInto;
    if (message == null || into == null) return;
    final own = await _paymentsOfMessage(messageId);
    // Sorted since: it is a payment the user has said something about.
    if (own.length != 1 || own.single.status != TransactionStatus.pending) {
      return;
    }
    // Messages joined to the one that goes belong to the first one now.
    await (_db.update(_db.smsMessages)
          ..where((s) => s.mergedInto.equals(own.single.id)))
        .write(SmsMessagesCompanion(mergedInto: Value(into)));
    await (_db.delete(
      _db.transactions,
    )..where((t) => t.id.equals(own.single.id))).go();
    await _fillIn(into, parseSms(message.body));
  });

  /// Payments the user took apart from [transactionId]. Not asked about again.
  Future<Set<String>> _takenApartFrom(String transactionId) async {
    final s = _db.smsMessages;
    final t = _db.transactions;
    final rows =
        await (_db.select(s).join([innerJoin(t, t.smsId.equalsExp(s.id))])
              ..where(s.mergedInto.isNotNull())
              ..where(
                t.id.equals(transactionId) | s.mergedInto.equals(transactionId),
              ))
            .get();
    return {
      for (final row in rows) ...[
        row.readTable(t).id,
        row.readTable(s).mergedInto!,
      ],
    }..remove(transactionId);
  }

  @override
  Stream<DateTime?> watchLastMessage(MessageSource source) {
    final s = _db.smsMessages;
    final last = s.receivedAt.max();
    return (_db.selectOnly(s)
          ..addColumns([last])
          ..where(s.source.equalsValue(source)))
        .watchSingle()
        .map((row) => row.read(last)?.toUtc());
  }

  static SortHint _sortHint(SmsHint hint) => switch (hint) {
    SmsHint.none => SortHint.none,
    SmsHint.cardBill => SortHint.cardBill,
    SmsHint.refund => SortHint.refund,
  };

  /// Same reference number, same direction, same amount, within 3 days.
  /// A transfer already confirmed also counts, so its second half is not
  /// asked about again.
  Future<TransactionRow?> _sameReference(
    String? reference,
    TransactionType type,
    int amountPaise,
    DateTime at,
  ) async {
    if (reference == null) return null;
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
    return query.getSingleOrNull();
  }

  /// Another SMS payment with the same amount and direction within 10
  /// minutes, on the same account or where an account is not known. Not
  /// certain, so the user is asked.
  Future<MoneyTransaction?> _possibleDuplicate(MoneyTransaction tx) async {
    if (tx.type == TransactionType.transfer) return null;
    if (tx.source == TransactionSource.split) return _paymentOfBill(tx);
    final t = _db.transactions;
    final apart = await _takenApartFrom(tx.id);
    final query = _withCategory()
      ..where(t.id.isNotIn({tx.id, ...apart}))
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
    if (row != null) return _fromJoin(row);
    return await _billOfPayment(tx) ?? await _addedByHand(tx);
  }

  static const _notSetAside = [
    TransactionStatus.pending,
    TransactionStatus.sorted,
  ];

  /// The payment behind a bill I paid and added in a group without picking
  /// one: a bank SMS, or one I typed in, that is not split yet.
  Future<MoneyTransaction?> _paymentOfBill(MoneyTransaction bill) async {
    final near = await _sameAmountNear(
      // Zero when a friend paid, which finds nothing.
      bill.amount,
      bill.occurredAt,
      type: TransactionType.expense,
      sources: const [TransactionSource.sms, TransactionSource.manual],
      statuses: _notSetAside,
    );
    return near.where((p) => !p.isSharedWithFriends).firstOrNull;
  }

  /// The other way round: the group bill this bank SMS is the payment of.
  Future<MoneyTransaction?> _billOfPayment(MoneyTransaction sms) async {
    if (sms.type != TransactionType.expense || sms.isSharedWithFriends) {
      return null;
    }
    final near = await _sameAmountNear(
      sms.amount,
      sms.occurredAt,
      type: TransactionType.expense,
      sources: const [TransactionSource.split],
      statuses: _notSetAside,
    );
    return near.where((b) => b.isSharedWithFriends).firstOrNull;
  }

  static const _sameMoment = Duration(minutes: 10);

  /// A payment I typed in that this bank SMS may be about: the same amount
  /// and direction within a day (a typed-in day has no exact time). The
  /// account must fit too. Cash fits any, as it is what the form starts with.
  Future<MoneyTransaction?> _addedByHand(MoneyTransaction tx) async {
    if (tx.source != TransactionSource.sms) return null;
    final t = _db.transactions;
    final rows =
        await (_withCategory()
              ..where(t.source.equalsValue(TransactionSource.manual))
              ..where(t.status.equalsValue(TransactionStatus.sorted))
              ..where(t.amountPaise.equals(tx.amount.paise))
              ..where(
                t.type.equalsValue(tx.type) |
                    t.type.equalsValue(TransactionType.transfer),
              )
              ..where(
                t.occurredAt.isBetweenValues(
                  tx.occurredAt.subtract(_sameDayOrSo),
                  tx.occurredAt.add(_sameDayOrSo),
                ),
              ))
            .get();
    if (rows.isEmpty) return null;
    final cash = await _cashAccounts();

    final fits = <({MoneyTransaction tx, bool sameAccount})>[];
    for (final row in rows) {
      final p = _fromJoin(row);
      final linkedSms = row.readTable(t).smsId;
      final transfer = p.type == TransactionType.transfer;
      final account = transfer && tx.type == TransactionType.income
          ? p.toAccountId
          : p.accountId;
      final same = tx.accountId != null && account == tx.accountId;
      final accountFits =
          same ||
          tx.accountId == null ||
          account == null ||
          (!transfer && cash.contains(account));
      // One message each, but a transfer has two: money out and money in.
      final free =
          linkedSms == null ||
          (transfer && await _smsDirection(linkedSms) != tx.type);
      if (accountFits && free) fits.add((tx: p, sameAccount: same));
    }
    Duration apart(MoneyTransaction p) =>
        p.occurredAt.difference(tx.occurredAt).abs();
    fits.sort(
      (a, b) => a.sameAccount != b.sameAccount
          ? (a.sameAccount ? -1 : 1)
          : apart(a.tx).compareTo(apart(b.tx)),
    );
    return fits.firstOrNull?.tx;
  }

  Future<TransactionType?> _smsDirection(String smsId) async {
    final row = await (_db.select(
      _db.smsMessages,
    )..where((s) => s.id.equals(smsId))).getSingleOrNull();
    if (row == null) return null;
    return parseSms(row.body).kind == SmsKind.debit
        ? TransactionType.expense
        : TransactionType.income;
  }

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
              // An archived one still takes its own messages, so it does not
              // come back as a new account.
              ..orderBy([(a) => OrderingTerm.asc(a.archived)])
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
  Future<void> editPayment(
    String id, {
    required Money amount,
    required String accountId,
    String? toAccountId,
    String? categoryId,
    String whatFor = '',
    required DateTime occurredAt,
  }) async {
    final tx = await byId(id);
    if (tx == null || tx.source != TransactionSource.manual) return;
    // A bill's amount and my share of it are changed in the group.
    if (tx.isSharedWithFriends) return;
    await _write(
      id,
      await _byHand(
        type: tx.type,
        amount: amount,
        accountId: accountId,
        toAccountId: toAccountId,
        categoryId: categoryId,
        whatFor: whatFor,
        occurredAt: occurredAt,
      ),
    );
  }

  @override
  Future<void> deletePayment(String id) async {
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
  Future<void> markDuplicate(String transactionId) => _db.transaction(() async {
    final tx = await byId(transactionId);
    final earlier = tx == null ? null : await _possibleDuplicate(tx);
    if (tx != null && earlier != null) {
      if (tx.source == TransactionSource.split) return _joinBill(earlier, tx);
      if (earlier.source == TransactionSource.split) {
        return _joinBill(tx, earlier);
      }
    }
    if (tx != null && earlier?.source == TransactionSource.manual) {
      return _linkToTypedIn(tx, earlier!);
    }
    await _write(
      transactionId,
      const TransactionsCompanion(
        status: Value(TransactionStatus.ignored),
        note: Value('Same payment as another message'),
      ),
    );
  });

  /// [payment] becomes the one [bill] was split from, as if it had been
  /// picked when the bill was added. The bill's own row is set aside.
  Future<void> _joinBill(
    MoneyTransaction payment,
    MoneyTransaction bill,
  ) async {
    final sorted = payment.status == TransactionStatus.sorted;
    await _write(
      payment.id,
      TransactionsCompanion(
        status: Value(sorted ? payment.status : bill.status),
        categoryId: Value(sorted ? payment.categoryId : bill.categoryId),
        mySharePaise: Value(bill.myShare.paise),
        sharedGroupId: Value(bill.sharedGroupId),
        sharedExpenseId: Value(bill.sharedExpenseId),
      ),
    );
    await _write(
      bill.id,
      const TransactionsCompanion(
        status: Value(TransactionStatus.ignored),
        note: Value('Same payment as another one'),
        sharedGroupId: Value(null),
        sharedExpenseId: Value(null),
      ),
    );
  }

  /// The payment I typed in now has the bank's message, its reference number
  /// (so another message about it is recognised) and its account.
  Future<void> _linkToTypedIn(
    MoneyTransaction sms,
    MoneyTransaction mine,
  ) async {
    Future<TransactionRow> row(String id) => (_db.select(
      _db.transactions,
    )..where((t) => t.id.equals(id))).getSingle();
    final smsRow = await row(sms.id);
    // The second message of a transfer stays with its own row.
    final first = (await row(mine.id)).smsId == null;
    await _write(
      mine.id,
      TransactionsCompanion(
        smsId: first ? Value(smsRow.smsId) : const Value.absent(),
        referenceNo: mine.referenceNo == null
            ? Value(sms.referenceNo)
            : const Value.absent(),
        accountId:
            mine.type == TransactionType.transfer || sms.accountId == null
            ? const Value.absent()
            : Value(sms.accountId),
      ),
    );
    await _write(
      sms.id,
      TransactionsCompanion(
        status: const Value(TransactionStatus.ignored),
        note: const Value('Same payment as one you added'),
        smsId: first ? const Value(null) : const Value.absent(),
      ),
    );
  }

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
    final duplicate = pending ? await _possibleDuplicate(tx) : null;
    // A transfer I typed in already covers both messages.
    final partner = pending && duplicate?.type != TransactionType.transfer
        ? await _transferPartner(tx, hint)
        : null;

    return SortDetails(
      transaction: tx,
      smsBody: body,
      messages: await _messagesOf(transactionId),
      hint: hint,
      suggested: suggestion.$1,
      fromRule: suggestion.$2,
      possibleDuplicate: duplicate,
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
          // My own payment counts as mine again once the split is gone.
          existing.source != TransactionSource.split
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
      // The bank's amount stays; any other follows the bill.
      final amount = switch (existing.source) {
        TransactionSource.split => iPaid ? e.amount.paise : 0,
        TransactionSource.manual when iPaid && existing.smsId == null =>
          e.amount.paise,
        _ => existing.amountPaise,
      };
      if (existing.mySharePaise != mine ||
          existing.amountPaise != amount ||
          existing.merchant != e.title ||
          (existing.status == TransactionStatus.ignored &&
              existing.source != TransactionSource.sms)) {
        await _write(
          existing.id,
          TransactionsCompanion(
            amountPaise: Value(amount),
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
    final id = newId();
    await _db
        .into(_db.transactions)
        .insert(
          TransactionsCompanion.insert(
            id: id,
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
    if (mine != 0 || !iPaid) return;
    // A bill all for others has nothing to sort, unless its payment is here
    // and counts as mine. Then it waits, so Sort can ask.
    if (await _paymentOfBill((await byId(id))!) != null) {
      await _write(
        id,
        const TransactionsCompanion(status: Value(TransactionStatus.pending)),
      );
    }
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
  Stream<List<MoneyTransaction>> watchRecent({int? limit = 20}) {
    final t = _db.transactions;
    final query = _withCategory()
      ..where(t.status.equalsValue(TransactionStatus.sorted))
      ..orderBy([
        OrderingTerm.desc(t.occurredAt),
        OrderingTerm.desc(t.createdAt),
      ]);
    if (limit != null) query.limit(limit);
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
