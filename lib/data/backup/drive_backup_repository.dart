import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../../domain/backup.dart';
import '../../domain/shared_repositories.dart';
import '../database.dart';
import 'backup_format.dart';

/// Encrypted backup in the user's own Google Drive, in the app's private
/// folder (appDataFolder). Nothing goes to Firebase except the key, which is
/// kept in the user's private profile (option A).
class DriveBackupRepository implements BackupRepository {
  DriveBackupRepository(
    this._db,
    this._auth,
    this._profile, {
    required String deviceName,
    http.Client? client,
  }) : _device = deviceName,
       _http = client ?? http.Client();

  final AppDatabase _db;
  final AuthRepository _auth;
  final ProfileRepository _profile;
  final String _device;
  final http.Client _http;

  static const scope = 'https://www.googleapis.com/auth/drive.appdata';
  static const _fileName = 'paisapal-backup.bin';
  static const _api = 'https://www.googleapis.com/drive/v3/files';
  static const _upload = 'https://www.googleapis.com/upload/drive/v3/files';

  Future<Map<String, String>> _headers({bool ask = false}) async {
    final h = await _auth.googleAuthHeaders([scope], prompt: ask);
    if (h == null) {
      throw const BackupFormatException(
        'Sign in with Google and allow Drive access to back up.',
      );
    }
    return h;
  }

  /// The key, made and saved to the user's private profile the first time.
  Future<String> _key() async {
    final existing = (await _profile.load())?.backupKey;
    if (existing != null) return existing;
    final key = newBackupKey();
    await _profile.saveBackupKey(key);
    return key;
  }

  /// A consistent copy of the database file, even while it is open.
  Future<Uint8List> _snapshot() async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/paisapal-snapshot.sqlite');
    if (await file.exists()) await file.delete();
    await _db.customStatement('VACUUM INTO ?', [file.path]);
    final bytes = await file.readAsBytes();
    await file.delete();
    return bytes;
  }

  @override
  Future<int> paymentsHere() async {
    final row = await _db
        .customSelect(
          'SELECT COUNT(*) AS n FROM transactions',
          readsFrom: {_db.transactions},
        )
        .getSingle();
    return row.read<int>('n');
  }

  Future<Map<String, dynamic>?> _findFile(Map<String, String> headers) async {
    final uri = Uri.parse(_api).replace(
      queryParameters: {
        'spaces': 'appDataFolder',
        'q': "name = '$_fileName' and trashed = false",
        'fields': 'files(id,modifiedTime,appProperties)',
        'orderBy': 'modifiedTime desc',
      },
    );
    final r = await _http.get(uri, headers: headers);
    _check(r);
    final files = (jsonDecode(r.body)['files'] as List?) ?? const [];
    return files.isEmpty ? null : files.first as Map<String, dynamic>;
  }

  BackupInfo _info(Map<String, dynamic> file) {
    final p = (file['appProperties'] as Map?) ?? const {};
    return BackupInfo(
      madeAt:
          DateTime.tryParse('${p['madeAt'] ?? file['modifiedTime']}')
              ?.toUtc() ??
          DateTime.now().toUtc(),
      device: '${p['device'] ?? 'a phone'}',
      payments: int.tryParse('${p['payments'] ?? 0}') ?? 0,
    );
  }

  @override
  Future<BackupInfo?> latestOnDrive({bool askAccess = false}) async {
    if (_auth.currentUser == null) return null;
    final h = await _auth.googleAuthHeaders([scope], prompt: askAccess);
    if (h == null) return null;
    final file = await _findFile(h);
    return file == null ? null : _info(file);
  }

  @override
  Future<BackupInfo> backUpNow({bool askAccess = true}) async {
    final headers = await _headers(ask: askAccess);
    final sealed = await sealWithKey(await _snapshot(), await _key());
    final info = BackupInfo(
      madeAt: DateTime.now().toUtc(),
      device: _device,
      payments: await paymentsHere(),
    );
    final existing = await _findFile(headers);
    final metadata = {
      if (existing == null) 'name': _fileName,
      if (existing == null) 'parents': ['appDataFolder'],
      'appProperties': {
        'madeAt': info.madeAt.toIso8601String(),
        'device': info.device,
        'payments': '${info.payments}',
      },
    };

    // One multipart request: the metadata, then the encrypted bytes.
    const boundary = 'paisapal-backup-boundary';
    final body = BytesBuilder()
      ..add(
        utf8.encode(
          '--$boundary\r\n'
          'Content-Type: application/json; charset=UTF-8\r\n\r\n'
          '${jsonEncode(metadata)}\r\n'
          '--$boundary\r\n'
          'Content-Type: application/octet-stream\r\n\r\n',
        ),
      )
      ..add(sealed)
      ..add(utf8.encode('\r\n--$boundary--'));
    final uri = Uri.parse(
      existing == null
          ? '$_upload?uploadType=multipart'
          : '$_upload/${existing['id']}?uploadType=multipart',
    );
    final request = http.Request(existing == null ? 'POST' : 'PATCH', uri)
      ..headers.addAll(headers)
      ..headers['Content-Type'] = 'multipart/related; boundary=$boundary'
      ..bodyBytes = body.toBytes();
    final r = await http.Response.fromStream(await _http.send(request));
    _check(r);
    await _saveLastBackup(info.madeAt);
    return info;
  }

  @override
  Future<Uint8List> downloadFromDrive() async {
    final headers = await _headers(ask: true);
    final file = await _findFile(headers);
    if (file == null) {
      throw const BackupFormatException('There is no backup in Drive.');
    }
    final r = await _http.get(
      Uri.parse('$_api/${file['id']}?alt=media'),
      headers: headers,
    );
    _check(r);
    return openWithKey(r.bodyBytes, await _key());
  }

  @override
  Future<Uint8List> exportFile(String password) async =>
      sealWithPassword(await _snapshot(), password);

  @override
  Future<Uint8List> openFile(Uint8List file, String password) =>
      openWithPassword(file, password);

  // ---- When the last backup was --------------------------------------------

  Future<File> _stateFile() async =>
      File('${(await getApplicationSupportDirectory()).path}/last_backup.txt');

  Future<void> _saveLastBackup(DateTime at) async =>
      (await _stateFile()).writeAsString(at.toIso8601String());

  @override
  Future<DateTime?> lastBackupAt() async {
    final f = await _stateFile();
    if (!await f.exists()) return null;
    return DateTime.tryParse((await f.readAsString()).trim());
  }

  static void _check(http.Response r) {
    if (r.statusCode >= 200 && r.statusCode < 300) return;
    throw BackupFormatException(driveErrorMessage(r.statusCode, r.body));
  }
}

/// What to tell the user when Drive refuses, from Google's error reason.
/// Only the reason is read; nothing of the body is logged.
String driveErrorMessage(int status, String body) {
  var reason = '';
  try {
    final error = (jsonDecode(body) as Map)['error'] as Map;
    final errors = error['errors'] as List?;
    reason = errors != null && errors.isNotEmpty
        ? '${(errors.first as Map)['reason']}'
        : '${error['status']}';
    // Newer errors name the cause in details[].reason.
    for (final d in (error['details'] as List?) ?? const []) {
      if (d is Map && d['reason'] != null) reason = '${d['reason']}';
    }
  } catch (_) {
    // Not JSON: fall back to the status code.
  }
  return switch (reason) {
    'accessNotConfigured' || 'SERVICE_DISABLED' =>
      'Google Drive is switched off for PaisaPal. Turn on the Google Drive '
          'API in the Google Cloud console, wait a few minutes, then try again.',
    'insufficientPermissions' ||
    'ACCESS_TOKEN_SCOPE_INSUFFICIENT' ||
    'PERMISSION_DENIED' =>
      'PaisaPal was not allowed to use Google Drive. Tap Back up now and allow '
          'Drive access.',
    'storageQuotaExceeded' => 'Your Google Drive is full.',
    'userRateLimitExceeded' ||
    'rateLimitExceeded' => 'Google Drive is busy. Try again in a minute.',
    _ when status == 401 =>
      'Your Google sign-in has run out. Sign out and in again, then retry.',
    _ => 'Google Drive said no ($status${reason.isEmpty ? '' : ', $reason'}).',
  };
}

/// Puts a restored database in place of the current one. The caller closes
/// the open database first and opens it again after.
Future<void> replaceDatabaseFile(Uint8List restored) async {
  final dir = await getApplicationDocumentsDirectory();
  final path = '${dir.path}/paisapal.sqlite';
  for (final extra in ['-wal', '-shm', '-journal']) {
    final f = File('$path$extra');
    if (await f.exists()) await f.delete();
  }
  await File(path).writeAsBytes(restored, flush: true);
}
