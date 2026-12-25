import 'dart:io';

import 'package:local_auth/local_auth.dart';
import 'package:path_provider/path_provider.dart';

/// Fingerprint, face or the phone's own PIN, through the phone (design 35).
/// PaisaPal never sees or stores the PIN.
class AppLockBridge {
  AppLockBridge([LocalAuthentication? auth])
    : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  /// False when the phone has no screen lock at all.
  Future<bool> canLock() async {
    try {
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  /// Shows the phone's own unlock. True when it worked.
  Future<bool> unlock() async {
    try {
      return await _auth.authenticate(
        localizedReason: 'Unlock PaisaPal',
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }
}

/// Whether the lock is on, kept on this phone only. A file, so it is read
/// before anything is shown.
class AppLockStore {
  const AppLockStore();

  Future<File> _file() async =>
      File('${(await getApplicationSupportDirectory()).path}/app_lock.txt');

  Future<bool> isOn() async {
    final f = await _file();
    return await f.exists() && (await f.readAsString()).trim() == 'on';
  }

  Future<void> setOn(bool on) async {
    final f = await _file();
    if (on) {
      await f.writeAsString('on', flush: true);
    } else if (await f.exists()) {
      await f.delete();
    }
  }
}
