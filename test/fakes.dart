import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:paisapal/app/backup_providers.dart';
import 'package:paisapal/app/gmail_providers.dart';
import 'package:paisapal/app/providers.dart';
import 'package:paisapal/app/shared_providers.dart';
import 'package:paisapal/data/database.dart';
import 'package:paisapal/domain/bank_mail.dart';
import 'package:paisapal/domain/shared_repositories.dart';
import 'package:paisapal/app/app_lock_providers.dart';
import 'package:paisapal/platform/app_info.dart';
import 'package:paisapal/platform/app_lock.dart';
import 'package:paisapal/platform/permissions.dart';
import 'package:paisapal/platform/platform_bridge.dart';
import 'package:permission_handler/permission_handler.dart'
    show PermissionStatus;

import 'shared_fakes.dart';

const fakePhone = PhoneInfo(
  sdkInt: 35,
  manufacturer: 'xiaomi',
  hasAutoStartScreen: true,
  debuggable: false,
);

/// Wed 23 Dec 2026, 10:00 local.
final fakeNow = DateTime(2026, 12, 23, 10);

/// An in-memory database. Streams close at once, as widget tests need.
AppDatabase memoryDatabase() => AppDatabase(
  DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true),
);

/// Everything a widget test needs instead of the phone and Firebase.
/// Signed out unless [user] is given.
List<Override> testOverrides({
  required AppDatabase db,
  String start = '/home',
  PhoneInfo phone = fakePhone,
  Future<void> Function(String transactionId)? onCancelNotification,
  SignedInUser? user,
  InMemoryShared? shared,
  FakeProfile? profile,
  FakeFriends? friends,
  FakeBackup? backup,
  FakeLaunchers? launchers,
  FakeLockBridge? lockBridge,
  FakeLockStore? lockStore,
  bool sync = false,
  bool phoneAnswers = true,
  FakeGmailSettings? gmail,
}) => [
  initialLocationProvider.overrideWithValue(start),
  databaseProvider.overrideWithValue(db),
  otherWritersProvider.overrideWithValue(null),
  smsCatchUpProvider.overrideWithValue(null),
  gmailCatchUpProvider.overrideWithValue(null),
  gmailSettingsStoreProvider.overrideWithValue(gmail ?? FakeGmailSettings()),
  budgetAlertsProvider.overrideWithValue(null),
  autoBackupProvider.overrideWithValue(null),
  if (!sync) sharedSyncProvider.overrideWithValue(null),
  if (friends == null) friendSyncProvider.overrideWithValue(null),
  friendRepositoryProvider.overrideWithValue(
    friends ?? FakeFriends(shared ?? InMemoryShared(uid: 'vivek')),
  ),
  clockProvider.overrideWithValue(() => fakeNow),
  phoneInfoProvider.overrideWith((ref) async => phone),
  // Settings shows both. Off for a test that has its own.
  if (phoneAnswers) ...[
    permissionStateProvider.overrideWith(
      (ref) async => const PermissionState(
        sms: PermissionStatus.granted,
        notifications: PermissionStatus.granted,
      ),
    ),
    notificationAccessProvider.overrideWith((ref) async => false),
  ],
  cancelNotificationProvider.overrideWithValue(
    onCancelNotification ?? (_) async {},
  ),
  authRepositoryProvider.overrideWithValue(FakeAuth(user)),
  profileRepositoryProvider.overrideWithValue(profile ?? FakeProfile()),
  sharedRepositoryProvider.overrideWithValue(
    shared ?? InMemoryShared(uid: user?.uid ?? 'vivek'),
  ),
  backupRepositoryProvider.overrideWithValue(backup ?? FakeBackup()),
  launchersProvider.overrideWithValue(launchers ?? FakeLaunchers()),
  appVersionProvider.overrideWith((ref) async => 'Version 1.0.0 (build 1)'),
  appLockBridgeProvider.overrideWithValue(lockBridge ?? FakeLockBridge()),
  appLockStoreProvider.overrideWithValue(lockStore ?? FakeLockStore()),
];

/// The phone's unlock, answered by the test.
class FakeLockBridge implements AppLockBridge {
  bool hasScreenLock = true;
  bool answer = true;
  var asked = 0;

  @override
  Future<bool> canLock() async => hasScreenLock;

  @override
  Future<bool> unlock() async {
    asked++;
    return answer;
  }
}

class FakeLockStore implements AppLockStore {
  FakeLockStore([this.on = false]);

  bool on;

  @override
  Future<bool> isOn() async => on;

  @override
  Future<void> setOn(bool value) async => on = value;
}

class FakeGmailSettings implements GmailSettingsStore {
  FakeGmailSettings([this.settings = const GmailSettings()]);

  GmailSettings settings;

  @override
  Future<GmailSettings> load() async => settings;

  @override
  Future<void> save(GmailSettings value) async => settings = value;
}
