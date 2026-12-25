import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:paisapal/data/backup/backup_format.dart';

void main() {
  final database = Uint8List.fromList(
    List.generate(5000, (i) => (i * 7) % 251),
  );

  test('the account key round-trips', () async {
    final key = newBackupKey(Random(1));
    final file = await sealWithKey(database, key);
    expect(needsPassword(file), isFalse);
    expect(await openWithKey(file, key), database);
  });

  test('a password round-trips', () async {
    final file = await sealWithPassword(database, 'chai and samosa', Random(2));
    expect(needsPassword(file), isTrue);
    expect(await openWithPassword(file, 'chai and samosa'), database);
  });

  test('the file does not contain the data in the clear', () async {
    final file = await sealWithKey(database, newBackupKey(Random(3)));
    final text = String.fromCharCodes(file);
    expect(
      text.contains(String.fromCharCodes(database.sublist(0, 64))),
      isFalse,
    );
  });

  test('a wrong key or password is refused', () async {
    final file = await sealWithKey(database, newBackupKey(Random(4)));
    expect(
      () => openWithKey(file, newBackupKey(Random(5))),
      throwsA(isA<BackupFormatException>()),
    );
    final locked = await sealWithPassword(database, 'right', Random(6));
    expect(
      () => openWithPassword(locked, 'wrong'),
      throwsA(isA<BackupFormatException>()),
    );
  });

  test('a changed byte is refused', () async {
    final key = newBackupKey(Random(7));
    final file = await sealWithKey(database, key);
    file[file.length ~/ 2] ^= 0xFF;
    expect(() => openWithKey(file, key), throwsA(isA<BackupFormatException>()));
  });

  test('other files are refused', () {
    expect(
      () => needsPassword(Uint8List.fromList([1, 2, 3, 4, 5, 6])),
      throwsA(isA<BackupFormatException>()),
    );
  });

  test('each kind needs its own way in', () async {
    final key = newBackupKey(Random(8));
    final byKey = await sealWithKey(database, key);
    final byPassword = await sealWithPassword(database, 'pw', Random(9));
    expect(
      () => openWithPassword(byKey, 'pw'),
      throwsA(isA<BackupFormatException>()),
    );
    expect(
      () => openWithKey(byPassword, key),
      throwsA(isA<BackupFormatException>()),
    );
  });
}
