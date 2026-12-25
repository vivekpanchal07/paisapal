import 'dart:typed_data';

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/backup/drive_backup_repository.dart';
import '../domain/backup.dart';
import 'providers.dart';
import 'shared_providers.dart';

final backupRepositoryProvider = Provider<BackupRepository>(
  (ref) => DriveBackupRepository(
    ref.watch(databaseProvider),
    ref.watch(authRepositoryProvider),
    ref.watch(profileRepositoryProvider),
    deviceName:
        ref.watch(phoneInfoProvider).value?.manufacturer.toUpperCase() ??
        'Android phone',
  ),
);

/// The last backup from this phone. Invalidate after backing up.
final lastBackupProvider = FutureProvider<DateTime?>(
  (ref) => ref.watch(backupRepositoryProvider).lastBackupAt(),
);

/// Puts a restored database in place: close the open one, swap the file,
/// open it again. Every list reloads from the restored data.
Future<void> restoreDatabase(Ref ref, Uint8List database) async {
  await ref.read(databaseProvider).close();
  await replaceDatabaseFile(database);
  ref.invalidate(databaseProvider);
}

/// Restore from a widget.
final restoreProvider = Provider<Future<void> Function(Uint8List)>(
  (ref) =>
      (bytes) => restoreDatabase(ref, bytes),
);

/// Once a day while the app is used: when the user leaves the app and the
/// last backup is over a day old, back up quietly. Never asks for anything;
/// if Drive access is missing it simply tries again next time. Watched by the
/// app root; tests replace it with nothing.
final autoBackupProvider = Provider<void>((ref) {
  var running = false;
  Future<void> maybeBackUp() async {
    if (running) return;
    if (ref.read(currentUserProvider).value == null) return;
    final repo = ref.read(backupRepositoryProvider);
    final last = await repo.lastBackupAt();
    if (last != null &&
        DateTime.now().difference(last) < const Duration(hours: 24)) {
      return;
    }
    running = true;
    try {
      await repo.backUpNow(askAccess: false);
      ref.invalidate(lastBackupProvider);
    } catch (_) {
      // No Drive access yet, or no connection: next time.
    } finally {
      running = false;
    }
  }

  final listener = AppLifecycleListener(onHide: maybeBackUp);
  ref.onDispose(listener.dispose);
});
