import 'dart:async';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:uuid/uuid.dart';

import '../domain/categories.dart';
import '../domain/models.dart';
import 'tables.dart';

part 'database.g.dart';

const _uuid = Uuid();
String newId() => _uuid.v4();

/// Icon keys for the default categories. Screens map them to pictures.
const _defaultIcons = {
  'Food': 'food',
  'Groceries': 'groceries',
  'Travel': 'travel',
  'Shopping': 'shopping',
  'Bills': 'bills',
  'Fun': 'fun',
};

@DriftDatabase(
  tables: [
    Accounts,
    Categories,
    Transactions,
    SmsMessages,
    MerchantRules,
    Budgets,
    BudgetAlerts,
    AccountBudgets,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openOnPhone());

  /// The app, the SMS receiver and the notification buttons run in separate
  /// Flutter engines, so each opens the file itself. WAL and a busy timeout
  /// let them write without "database is locked".
  static QueryExecutor _openOnPhone() => driftDatabase(name: 'paisapal');

  /// 1: the tables of docs/database.md. 2: account_budgets.
  /// 3: sms_messages.source, app and merged_into.
  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await _addDefaults();
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) await m.createTable(accountBudgets);
      if (from < 3) {
        await _addColumnOnce(m, smsMessages, smsMessages.source);
        await _addColumnOnce(m, smsMessages, smsMessages.app);
        await _addColumnOnce(m, smsMessages, smsMessages.mergedInto);
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA journal_mode = WAL');
      await customStatement('PRAGMA busy_timeout = 5000');
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  /// Adds [column] unless it is there. An upgrade may have been cut short, or
  /// the SMS receiver's engine may be upgrading the same file right now.
  Future<void> _addColumnOnce(
    Migrator m,
    TableInfo<Table, dynamic> table,
    GeneratedColumn<Object> column,
  ) async {
    Future<bool> exists() async {
      final rows = await customSelect(
        'PRAGMA table_info(${table.actualTableName})',
      ).get();
      return rows.any((r) => r.read<String>('name') == column.name);
    }

    if (await exists()) return;
    try {
      await m.addColumn(table, column);
    } catch (_) {
      if (!await exists()) rethrow;
    }
  }

  Future<void> _addDefaults() async {
    await batch((b) {
      b.insert(
        accounts,
        AccountsCompanion.insert(
          id: newId(),
          name: 'Cash',
          type: AccountType.cash,
        ),
      );
      for (final (i, name) in defaultCategories.indexed) {
        b.insert(
          categories,
          CategoriesCompanion.insert(
            id: newId(),
            name: name,
            icon: _defaultIcons[name] ?? 'other',
            sortOrder: i,
          ),
        );
      }
    });
  }

  /// Changes each time another connection (another engine) commits.
  Future<int> dataVersion() async {
    final row = await customSelect('PRAGMA data_version').getSingle();
    return row.read<int>('data_version');
  }

  /// Tells this connection's stream queries that another engine may have
  /// changed the tables.
  void markAllTablesChanged() =>
      notifyUpdates({for (final t in allTables) TableUpdate.onTable(t)});
}

/// While the app is open, checks once a second whether the SMS receiver or a
/// notification button wrote to the database, and refreshes the lists.
class OtherWritersWatcher {
  OtherWritersWatcher(this._db);

  static const _every = Duration(seconds: 1);
  final AppDatabase _db;
  Timer? _timer;
  int? _lastVersion;
  bool _checking = false;

  void start() {
    _timer ??= Timer.periodic(_every, (_) => check());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> check() async {
    if (_checking) return;
    _checking = true;
    try {
      final version = await _db.dataVersion();
      if (_lastVersion != null && version != _lastVersion) {
        _db.markAllTablesChanged();
      }
      _lastVersion = version;
    } finally {
      _checking = false;
    }
  }
}
