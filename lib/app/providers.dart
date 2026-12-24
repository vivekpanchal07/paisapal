import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/money.dart';
import '../data/database.dart';
import '../data/drift_repositories.dart';
import '../domain/models.dart';
import '../domain/repositories.dart';
import '../platform/incoming_sms.dart';
import '../platform/notifications.dart';
import '../platform/permissions.dart';
import '../platform/platform_bridge.dart';

/// Where the app opens. Set in main.dart.
final initialLocationProvider = Provider<String>((ref) => '/home');

/// Today, so tests can fix the date.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

// ---- Data ------------------------------------------------------------------

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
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

final categoryRepositoryProvider = Provider<CategoryRepository>(
  (ref) => DriftCategoryRepository(ref.watch(databaseProvider)),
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

/// Clears a payment's notification once it is sorted. Tests replace it.
final cancelNotificationProvider = Provider<Future<void> Function(String)>(
  (ref) => SortNotifications.cancelFor,
);

final platformBridgeProvider = Provider<PlatformBridge>(
  (ref) => const PlatformBridge(),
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
