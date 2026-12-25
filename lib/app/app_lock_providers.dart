import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../platform/app_lock.dart';

final appLockBridgeProvider = Provider<AppLockBridge>((ref) => AppLockBridge());
final appLockStoreProvider = Provider<AppLockStore>(
  (ref) => const AppLockStore(),
);

/// Time away after which the app asks again (the user chose 1 minute).
const lockAfter = Duration(minutes: 1);

class AppLockState {
  const AppLockState({
    required this.enabled,
    required this.locked,
    required this.loaded,
  });

  final bool enabled;
  final bool locked;

  /// False until the setting has been read. Nothing is shown before then.
  final bool loaded;

  bool get covered => !loaded || locked;
}

enum LockChange { done, noScreenLock, cancelled }

/// Locks on start and after [lockAfter] away, when the user turned it on.
class AppLockNotifier extends Notifier<AppLockState> {
  DateTime? _hiddenAt;
  bool _asking = false;

  @override
  AppLockState build() {
    final listener = AppLifecycleListener(onHide: _onHide, onShow: _onShow);
    ref.onDispose(listener.dispose);
    _load();
    return const AppLockState(enabled: false, locked: false, loaded: false);
  }

  Future<void> _load() async {
    var on = false;
    try {
      on = await ref.read(appLockStoreProvider).isOn();
    } catch (_) {
      // Unreadable: treat as off, as before the lock existed.
    }
    state = AppLockState(enabled: on, locked: on, loaded: true);
    if (on) await unlock();
  }

  void _onHide() {
    // The phone's own PIN screen hides the app too; that is not leaving.
    if (!_asking) _hiddenAt = DateTime.now();
  }

  void _onShow() {
    final hidden = _hiddenAt;
    _hiddenAt = null;
    if (!state.enabled || state.locked || hidden == null) return;
    if (DateTime.now().difference(hidden) >= lockAfter) {
      state = AppLockState(enabled: true, locked: true, loaded: true);
      unlock();
    }
  }

  /// Asks the phone. Stays locked if the user backs out; they can tap
  /// Unlock again.
  Future<void> unlock() async {
    if (_asking) return;
    _asking = true;
    try {
      if (await ref.read(appLockBridgeProvider).unlock()) {
        state = AppLockState(
          enabled: state.enabled,
          locked: false,
          loaded: true,
        );
      }
    } finally {
      _asking = false;
    }
  }

  /// The Settings switch. Turning it on checks the phone can lock and that
  /// the owner can unlock, so no one locks themselves out.
  Future<LockChange> setEnabled(bool on) async {
    final bridge = ref.read(appLockBridgeProvider);
    if (on) {
      if (!await bridge.canLock()) return LockChange.noScreenLock;
      _asking = true;
      final ok = await bridge.unlock().whenComplete(() => _asking = false);
      if (!ok) return LockChange.cancelled;
    }
    await ref.read(appLockStoreProvider).setOn(on);
    state = AppLockState(enabled: on, locked: false, loaded: true);
    return LockChange.done;
  }
}

final appLockProvider = NotifierProvider<AppLockNotifier, AppLockState>(
  AppLockNotifier.new,
);
