import 'dart:typed_data';

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/money.dart';
import '../data/database.dart';
import '../data/drift_budgets.dart';
import '../data/drift_repositories.dart';
import '../data/export/excel_export.dart';
import '../domain/budgets.dart';
import '../platform/budget_alerts.dart';
import '../domain/models.dart';
import '../domain/payment_apps.dart';
import '../domain/reports.dart';
import '../domain/repositories.dart';
import '../platform/incoming_sms.dart';
import '../platform/notifications.dart';
import '../platform/permissions.dart';
import '../platform/platform_bridge.dart';
import '../platform/sms_catch_up.dart';

/// Where the app opens. Set in main.dart.
final initialLocationProvider = Provider<String>((ref) => '/home');

/// Today, so tests can fix the date.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

// ---- Data ------------------------------------------------------------------

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  // A restore closes it first; closing twice is then harmless.
  ref.onDispose(() => db.close().catchError((Object _) {}));
  return db;
});

/// While the app is in front, notices writes by the SMS receiver and the
/// notification buttons (they run in other engines) and refreshes the lists.
/// Watched by the app root. Tests replace it with nothing.
final otherWritersProvider = Provider<void>((ref) {
  final watcher = OtherWritersWatcher(ref.watch(databaseProvider))..start();
  final lifecycle = AppLifecycleListener(
    onResume: () => watcher
      ..check()
      ..start(),
    onPause: watcher.stop,
  );
  ref.onDispose(() {
    lifecycle.dispose();
    watcher.stop();
  });
});

final budgetRepositoryProvider = Provider<BudgetRepository>(
  (ref) => DriftBudgetRepository(
    ref.watch(databaseProvider),
    clock: ref.watch(clockProvider),
  ),
);

/// This month's budgets, limits and accounts, kept up to date.
final monthBudgetProvider = StreamProvider<MonthBudget>(
  (ref) => ref
      .watch(budgetRepositoryProvider)
      .watchMonth(ref.watch(clockProvider)()),
);

/// What the Edit budget screen starts with, read fresh each time it opens.
final budgetDraftProvider = FutureProvider.autoDispose
    .family<BudgetDraft, String>(
      (ref, month) => ref.watch(budgetRepositoryProvider).draft(month),
    );

/// Sends 80% / 100% alerts whenever this month's numbers change while the
/// app is open. The notification buttons send their own. Watched by the app
/// root. Tests replace it with nothing.
final budgetAlertsProvider = Provider<void>((ref) {
  ref.listen(monthBudgetProvider, (previous, next) {
    if (next.hasValue) {
      sendDueBudgetAlerts(
        ref.read(budgetRepositoryProvider),
        ref.read(clockProvider)(),
      );
    }
  });
});

final categoryRepositoryProvider = Provider<CategoryRepository>(
  (ref) => DriftCategoryRepository(ref.watch(databaseProvider)),
);

final accountRepositoryProvider = Provider<AccountRepository>(
  (ref) => DriftAccountRepository(ref.watch(databaseProvider)),
);

/// Every account, active ones first.
final accountsProvider = StreamProvider<List<Account>>(
  (ref) => ref.watch(accountRepositoryProvider).watchAll(),
);

final transactionRepositoryProvider = Provider<TransactionRepository>(
  (ref) => DriftTransactionRepository(
    ref.watch(databaseProvider),
    clock: ref.watch(clockProvider),
  ),
);

final categoriesProvider = StreamProvider<List<Category>>(
  (ref) => ref.watch(categoryRepositoryProvider).watchActive(),
);

/// Archived ones too, for Settings and for finding old payments.
final allCategoriesProvider = StreamProvider<List<Category>>(
  (ref) => ref.watch(categoryRepositoryProvider).watchAll(),
);

/// Makes the Excel file of design 36 for a date range (local days).
final excelExportProvider =
    Provider<Future<Uint8List> Function(DateTime from, DateTime to)>(
      (ref) =>
          (from, to) => exportExcel(
            ref.read(reportRepositoryProvider),
            from: from,
            to: to,
          ),
    );

/// Reports (designs 33 and 34).
final reportRepositoryProvider = Provider<ReportRepository>(
  (ref) => DriftReportRepository(ref.watch(databaseProvider)),
);

final monthReportProvider = StreamProvider.family<MonthReport, String>(
  (ref, month) => ref.watch(reportRepositoryProvider).watchMonth(month),
);

final trendProvider = StreamProvider.family<List<MonthTotal>, String>(
  (ref, lastMonth) => ref.watch(reportRepositoryProvider).watchTrend(lastMonth),
);

final reportPaymentsProvider =
    StreamProvider.family<
      List<MoneyTransaction>,
      ({String month, String? categoryId})
    >(
      (ref, key) => ref
          .watch(reportRepositoryProvider)
          .watchPayments(key.month, key.categoryId),
    );

final spentThisMonthProvider = StreamProvider<Money>(
  (ref) => ref
      .watch(transactionRepositoryProvider)
      .watchSpentInMonth(ref.watch(clockProvider)()),
);

final pendingProvider = StreamProvider<List<MoneyTransaction>>(
  (ref) => ref.watch(transactionRepositoryProvider).watchPending(),
);

final recentProvider = StreamProvider<List<MoneyTransaction>>(
  (ref) => ref.watch(transactionRepositoryProvider).watchRecent(),
);

/// Every sorted payment, for All payments (design 45). Let go when it closes.
final allPaymentsProvider = StreamProvider.autoDispose<List<MoneyTransaction>>(
  (ref) => ref.watch(transactionRepositoryProvider).watchRecent(limit: null),
);

final transactionProvider = StreamProvider.family<MoneyTransaction?, String>(
  (ref, id) => ref.watch(transactionRepositoryProvider).watchById(id),
);

/// What the Sort screen shows for one payment. Read again each time the
/// screen opens, and when the payment or the waiting list changes.
final sortDetailsProvider = FutureProvider.autoDispose
    .family<SortDetails?, String>((ref, id) {
      ref.watch(transactionProvider(id));
      ref.watch(pendingProvider);
      return ref.watch(transactionRepositoryProvider).sortDetails(id);
    });

final smsInboxProvider = StreamProvider<List<SmsInboxItem>>(
  (ref) => ref.watch(transactionRepositoryProvider).watchSmsInbox(),
);

/// Runs pasted text through the same path as a received SMS.
final testMessageProvider = Provider<Future<SmsSaveResult> Function(String)>((
  ref,
) {
  final transactions = ref.watch(transactionRepositoryProvider);
  return (body) {
    final now = DateTime.now();
    return handleIncomingSms(
      transactions: transactions,
      sender: 'TEST',
      body: body,
      // Each paste counts as a new message, so the same text can be tried
      // again.
      sentAt: now,
      receivedAt: now,
    );
  };
});

// ---- Phone -----------------------------------------------------------------

/// Finds bank SMS the receiver missed, when the app opens and each time it
/// comes back to the front. Watched by the app root. Tests replace it with
/// nothing.
final smsCatchUpProvider = Provider<void>((ref) {
  final bridge = ref.watch(platformBridgeProvider);
  final catchUp = SmsCatchUp(
    canRead: ref.watch(appPermissionsProvider).ensureSmsRead,
    lastCheck: bridge.lastSmsCheck,
    setLastCheck: bridge.setLastSmsCheck,
    read: bridge.readSms,
    transactions: ref.watch(transactionRepositoryProvider),
    notify: SortNotifications.showMissed,
  );
  final lifecycle = AppLifecycleListener(onResume: catchUp.run);
  ref.onDispose(lifecycle.dispose);
  catchUp.run();
});

/// Clears a payment's notification once it is sorted. Tests replace it.
final cancelNotificationProvider = Provider<Future<void> Function(String)>(
  (ref) => SortNotifications.cancelFor,
);

/// True only in a build made with `--dart-define=NOTIFICATION_TEST=true`.
final notificationTestProvider = Provider<bool>(
  (ref) => const bool.fromEnvironment('NOTIFICATION_TEST'),
);

final platformBridgeProvider = Provider<PlatformBridge>(
  (ref) => const PlatformBridge(),
);

/// Whether Android lets PaisaPal see notifications. Invalidate to check again,
/// for example after returning from the phone's settings.
final notificationAccessProvider = FutureProvider<bool>(
  (ref) => ref.watch(platformBridgeProvider).notificationAccess(),
);

/// The known payment apps on this phone and whether each is read. Bank apps
/// start on, UPI apps and Gmail off.
final chosenAppsProvider =
    AsyncNotifierProvider<ChosenApps, Map<PaymentApp, bool>>(ChosenApps.new);

class ChosenApps extends AsyncNotifier<Map<PaymentApp, bool>> {
  @override
  Future<Map<PaymentApp, bool>> build() async {
    final bridge = ref.watch(platformBridgeProvider);
    final installed = await bridge.installedApps([
      for (final a in paymentApps) a.package,
    ]);
    final chosen = await bridge.chosenApps();
    final apps = {
      for (final a in paymentApps)
        if (installed.contains(a.package))
          a: chosen?.contains(a.package) ?? a.startsOn,
    };
    // Nothing is read until the list was opened once with access given.
    if (chosen == null && await bridge.notificationAccess()) await _save(apps);
    return apps;
  }

  Future<void> set(PaymentApp app, bool on) async {
    final apps = {...?state.value, app: on};
    state = AsyncData(apps);
    await _save(apps);
  }

  Future<void> _save(Map<PaymentApp, bool> apps) =>
      ref.read(platformBridgeProvider).chooseApps([
        for (final MapEntry(key: a, value: on) in apps.entries)
          if (on) a.package,
      ]);
}

/// When the last payment notification was read.
final lastNotificationProvider = StreamProvider<DateTime?>(
  (ref) => ref
      .watch(transactionRepositoryProvider)
      .watchLastMessage(MessageSource.notification),
);

final phoneInfoProvider = FutureProvider<PhoneInfo>(
  (ref) => ref.watch(platformBridgeProvider).info(),
);

final appPermissionsProvider = Provider<AppPermissions>(
  (ref) => const AppPermissions(),
);

/// Invalidate to check again, for example after returning from Settings.
final permissionStateProvider = FutureProvider<PermissionState>(
  (ref) => ref.watch(appPermissionsProvider).status(),
);
