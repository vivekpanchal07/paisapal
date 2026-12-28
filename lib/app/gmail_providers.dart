import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/gmail/gmail_repository.dart';
import '../data/gmail/gmail_settings_file.dart';
import '../domain/bank_mail.dart';
import '../domain/models.dart';
import '../domain/repositories.dart';
import '../platform/notifications.dart';
import '../sms/bank_email.dart';
import 'providers.dart';
import 'shared_providers.dart';

final bankMailRepositoryProvider = Provider<BankMailRepository>(
  (ref) => GmailRepository(ref.watch(authRepositoryProvider)),
);

final gmailSettingsStoreProvider = Provider<GmailSettingsStore>(
  (ref) => const GmailSettingsFile(),
);

/// Tells the user how many payments were found. Tests replace it.
final gmailFoundProvider = Provider<Future<void> Function(int)>(
  (ref) => SortNotifications.showMissed,
);

class GmailState {
  const GmailState(this.settings, {this.checking = false, this.problem});

  final GmailSettings settings;
  final bool checking;

  /// Why the last check did not work, in words for the user.
  final String? problem;
}

/// Payments from Gmail (designs 50 to 52).
final gmailProvider = AsyncNotifierProvider<GmailNotifier, GmailState>(
  GmailNotifier.new,
);

class GmailNotifier extends AsyncNotifier<GmailState> {
  /// Looks a little further back, for mail that Gmail listed late. One
  /// already saved is recognised.
  static const _overlap = Duration(hours: 1);

  DateTime _now() => ref.read(clockProvider)().toUtc();

  @override
  Future<GmailState> build() async =>
      GmailState(await ref.watch(gmailSettingsStoreProvider).load());

  Future<void> _set(GmailSettings settings, {String? problem}) async {
    await ref.read(gmailSettingsStoreProvider).save(settings);
    state = AsyncData(GmailState(settings, problem: problem));
  }

  /// Signs in first when needed. False when the user backed out.
  Future<bool> turnOn() async {
    if (ref.read(authRepositoryProvider).currentUser == null) {
      await ref.read(authRepositoryProvider).signInWithGoogle();
    }
    if (!await ref.read(bankMailRepositoryProvider).askAccess()) return false;
    final now = _now();
    final settings = (await future).settings;
    await _set(
      GmailSettings(
        on: true,
        startedAt: now,
        checkedTo: now,
        off: settings.off,
      ),
    );
    return true;
  }

  Future<void> turnOff() async =>
      _set((await future).settings.copyWith(on: false));

  Future<void> setSender(String address, bool on) async {
    final settings = (await future).settings;
    await _set(
      settings.copyWith(
        off: on
            ? ({...settings.off}..remove(address))
            : {...settings.off, address},
      ),
    );
  }

  /// Reads new bank mail and saves its payments. Returns how many are new.
  /// Only with [ask] may Google show a question.
  Future<int> check({bool ask = false}) async {
    final before = await future;
    final settings = before.settings;
    final from = settings.checkedTo;
    if (!settings.on || from == null || before.checking) return 0;
    state = AsyncData(GmailState(settings, checking: true));

    final until = _now();
    var found = 0;
    String? problem;
    try {
      final started = settings.startedAt ?? from;
      final back = from.subtract(_overlap);
      final mails = await ref
          .read(bankMailRepositoryProvider)
          .payments(
            [
              for (final s in bankSenders)
                if (!settings.off.contains(s.address)) s.address,
            ],
            back.isBefore(started) ? started : back,
            ask: ask,
          );
      final transactions = ref.read(transactionRepositoryProvider);
      for (final mail in mails) {
        final result = await transactions.saveSms(
          sender: mail.sender,
          body: mail.line,
          sentAt: mail.arrivedAt,
          receivedAt: mail.paidAt ?? mail.arrivedAt,
          source: MessageSource.email,
        );
        if (result is SmsPending) found++;
      }
    } on BankMailException catch (e) {
      problem = e.message;
    } catch (_) {
      // Not shown or logged as it is: it could hold text of a mail.
      problem = 'Could not read Gmail. Try again later.';
    }

    // The user may have changed a switch meanwhile.
    final now = state.value?.settings ?? settings;
    await _set(
      problem == null ? now.copyWith(checkedTo: until) : now,
      problem: problem,
    );
    if (found > 0) await ref.read(gmailFoundProvider)(found);
    return found;
  }
}

/// Checks when the app opens and each time it comes back to the front.
/// Watched by the app root. Tests replace it with nothing.
final gmailCatchUpProvider = Provider<void>((ref) {
  Future<void> check() async {
    try {
      await ref.read(gmailProvider.notifier).check();
    } catch (_) {
      // Next time.
    }
  }

  final lifecycle = AppLifecycleListener(onResume: check);
  ref.onDispose(lifecycle.dispose);
  Future.microtask(check);
});
