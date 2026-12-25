/// Backing up what is on the phone. The Drive version is in
/// lib/data/backup/; screens only see this.
library;

import 'dart:typed_data';

class BackupInfo {
  const BackupInfo({
    required this.madeAt,
    required this.device,
    required this.payments,
  });

  /// UTC.
  final DateTime madeAt;
  final String device;

  /// How many payments it holds, to show before restoring.
  final int payments;
}

abstract interface class BackupRepository {
  /// The backup in the user's Drive, if any. [askAccess] lets Google ask the
  /// user once for permission to use the app's private Drive folder.
  Future<BackupInfo?> latestOnDrive({bool askAccess = false});

  /// Copies, compresses, encrypts and uploads the database now. With
  /// [askAccess] false (the automatic daily backup) it never shows a prompt
  /// and fails quietly instead.
  Future<BackupInfo> backUpNow({bool askAccess = true});

  /// The last successful backup from this phone, if any.
  Future<DateTime?> lastBackupAt();

  /// Downloads and decrypts the Drive backup, ready for [restore].
  Future<Uint8List> downloadFromDrive();

  /// A password-locked backup file of the database.
  Future<Uint8List> exportFile(String password);

  /// Opens a backup file with its password, ready for [restore].
  Future<Uint8List> openFile(Uint8List file, String password);

  /// Number of payments on this phone: 0 means a fresh phone.
  Future<int> paymentsHere();
}
