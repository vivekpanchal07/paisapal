import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:paisapal/app/providers.dart';
import 'package:paisapal/data/database.dart';
import 'package:paisapal/platform/platform_bridge.dart';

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

/// Everything a widget test needs instead of the phone.
List<Override> testOverrides({
  required AppDatabase db,
  String start = '/home',
  PhoneInfo phone = fakePhone,
  Future<void> Function(String transactionId)? onCancelNotification,
}) => [
  initialLocationProvider.overrideWithValue(start),
  databaseProvider.overrideWithValue(db),
  otherWritersProvider.overrideWithValue(null),
  budgetAlertsProvider.overrideWithValue(null),
  clockProvider.overrideWithValue(() => fakeNow),
  phoneInfoProvider.overrideWith((ref) async => phone),
  cancelNotificationProvider.overrideWithValue(
    onCancelNotification ?? (_) async {},
  ),
];
