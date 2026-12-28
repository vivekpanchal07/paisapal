import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paisapal/data/database.dart';
import 'package:paisapal/domain/models.dart';

/// Opening a database (or a restored backup) made by an older version.
void main() {
  /// A version 2 file: today's tables with the old sms_messages.
  Future<AppDatabase> fromVersion2({bool cutShort = false}) async {
    final fresh = AppDatabase(NativeDatabase.memory());
    final tables = await fresh
        .customSelect(
          "SELECT name, sql FROM sqlite_master WHERE type = 'table' "
          "AND name NOT LIKE 'sqlite_%'",
        )
        .get();
    await fresh.close();

    return AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(
          setup: (raw) {
            for (final t in tables) {
              if (t.read<String>('name') != 'sms_messages') {
                raw.execute(t.read<String>('sql'));
              }
            }
            raw.execute(
              'CREATE TABLE sms_messages (id TEXT NOT NULL, '
              'sender TEXT NOT NULL, body TEXT NOT NULL, '
              'received_at INTEGER NOT NULL, parse_status TEXT NOT NULL, '
              'content_hash TEXT NOT NULL UNIQUE, PRIMARY KEY (id))',
            );
            raw.execute(
              "INSERT INTO sms_messages VALUES ('m1', 'VM-BANK', "
              "'Rs.450 debited', 1766484000, 'parsed', 'h1')",
            );
            if (cutShort) {
              raw.execute(
                'ALTER TABLE sms_messages ADD COLUMN "source" TEXT NOT NULL '
                "DEFAULT 'sms'",
              );
            }
            raw.execute('PRAGMA user_version = 2');
          },
        ),
        closeStreamsSynchronously: true,
      ),
    );
  }

  for (final cutShort in [false, true]) {
    test('version 2 to 3 keeps messages and marks them as SMS'
        '${cutShort ? ', after an upgrade that was cut short' : ''}', () async {
      final db = await fromVersion2(cutShort: cutShort);
      addTearDown(db.close);

      final row = await db.select(db.smsMessages).getSingle();
      expect(row.id, 'm1');
      expect(row.body, 'Rs.450 debited');
      expect(row.source, MessageSource.sms);
      expect(row.app, isNull);
      expect(row.mergedInto, isNull);

      final version = await db.customSelect('PRAGMA user_version').getSingle();
      expect(version.read<int>('user_version'), 3);
    });
  }
}
