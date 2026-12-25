/// The backup file: the whole database, gzipped and encrypted with
/// AES-256-GCM on the phone. Pure Dart, no Flutter imports.
///
/// Layout: "PPB1" · mode (0 = account key, 1 = password) · salt (16 bytes,
/// password only) · nonce (12) · cipher text · MAC (16).
library;

import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

const _magic = [0x50, 0x50, 0x42, 0x31]; // "PPB1"
const _modeKey = 0;
const _modePassword = 1;
const _saltLength = 16;
const _nonceLength = 12;
const _macLength = 16;

/// Password files: slow enough to resist guessing, quick enough on a phone.
const _passwordRounds = 120000;

final _aes = AesGcm.with256bits();

class BackupFormatException implements Exception {
  const BackupFormatException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// A new random 256-bit key, base64, kept in the user's account.
String newBackupKey([Random? random]) {
  final r = random ?? Random.secure();
  return base64Encode(List.generate(32, (_) => r.nextInt(256)));
}

Future<Uint8List> sealWithKey(Uint8List database, String base64Key) => _seal(
  database,
  SecretKey(base64Decode(base64Key)),
  mode: _modeKey,
  salt: const [],
);

Future<Uint8List> sealWithPassword(
  Uint8List database,
  String password, [
  Random? random,
]) async {
  final r = random ?? Random.secure();
  final salt = List.generate(_saltLength, (_) => r.nextInt(256));
  return _seal(
    database,
    await _keyFromPassword(password, salt),
    mode: _modePassword,
    salt: salt,
  );
}

/// True when the file needs a password rather than the account key.
bool needsPassword(Uint8List file) {
  _checkHeader(file);
  return file[4] == _modePassword;
}

Future<Uint8List> openWithKey(Uint8List file, String base64Key) {
  _checkHeader(file);
  if (file[4] != _modeKey) {
    throw const BackupFormatException('This backup needs its password.');
  }
  return _open(file, 5, SecretKey(base64Decode(base64Key)));
}

Future<Uint8List> openWithPassword(Uint8List file, String password) async {
  _checkHeader(file);
  if (file[4] != _modePassword) {
    throw const BackupFormatException('This backup is opened by signing in.');
  }
  final salt = file.sublist(5, 5 + _saltLength);
  return _open(file, 5 + _saltLength, await _keyFromPassword(password, salt));
}

Future<SecretKey> _keyFromPassword(String password, List<int> salt) => Pbkdf2(
  macAlgorithm: Hmac.sha256(),
  iterations: _passwordRounds,
  bits: 256,
).deriveKeyFromPassword(password: password, nonce: salt);

Future<Uint8List> _seal(
  Uint8List database,
  SecretKey key, {
  required int mode,
  required List<int> salt,
}) async {
  final box = await _aes.encrypt(
    gzip.encode(database),
    secretKey: key,
    nonce: _aes.newNonce(),
  );
  return Uint8List.fromList([
    ..._magic,
    mode,
    ...salt,
    ...box.nonce,
    ...box.cipherText,
    ...box.mac.bytes,
  ]);
}

Future<Uint8List> _open(Uint8List file, int at, SecretKey key) async {
  if (file.length < at + _nonceLength + _macLength) {
    throw const BackupFormatException('The backup file is cut short.');
  }
  final nonce = file.sublist(at, at + _nonceLength);
  final cipher = file.sublist(at + _nonceLength, file.length - _macLength);
  final mac = Mac(file.sublist(file.length - _macLength));
  try {
    final clear = await _aes.decrypt(
      SecretBox(cipher, nonce: nonce, mac: mac),
      secretKey: key,
    );
    return Uint8List.fromList(gzip.decode(clear));
  } on SecretBoxAuthenticationError {
    throw const BackupFormatException(
      'Could not open the backup: wrong password or key, or the file is '
      'damaged.',
    );
  }
}

void _checkHeader(Uint8List file) {
  if (file.length < 5 ||
      file[0] != _magic[0] ||
      file[1] != _magic[1] ||
      file[2] != _magic[2] ||
      file[3] != _magic[3]) {
    throw const BackupFormatException('This is not a PaisaPal backup file.');
  }
}
