import '../domain/repositories.dart';
import 'platform_bridge.dart';

/// Finds bank SMS that arrived while the phone kept PaisaPal from running,
/// and saves them the same way as a received one.
///
/// It reads from the last check up to now and remembers the new time. The
/// first check only sets the time, so old messages are not added.
class SmsCatchUp {
  SmsCatchUp({
    required this.canRead,
    required this.lastCheck,
    required this.setLastCheck,
    required this.read,
    required this.transactions,
    required this.notify,
    this.clock = DateTime.now,
  });

  final Future<bool> Function() canRead;
  final Future<DateTime?> Function() lastCheck;
  final Future<void> Function(DateTime at) setLastCheck;
  final Future<List<InboxSms>> Function(DateTime from, DateTime until) read;
  final TransactionRepository transactions;

  /// Tells the user how many payments were found.
  final Future<void> Function(int count) notify;
  final DateTime Function() clock;

  /// The newest messages are left to the SMS receiver, which may still be
  /// saving them.
  static const _leaveToReceiver = Duration(seconds: 20);

  /// Looks a little further back, for a message stored late. One already
  /// saved is recognised.
  static const _overlap = Duration(minutes: 10);

  bool _running = false;

  /// Returns how many missed payments were added.
  Future<int> run() async {
    if (_running) return 0;
    _running = true;
    try {
      return await _check();
    } catch (_) {
      // Tried again the next time the app opens. Nothing is printed, because
      // an error could include message text.
      return 0;
    } finally {
      _running = false;
    }
  }

  Future<int> _check() async {
    if (!await canRead()) return 0;
    final until = clock().toUtc().subtract(_leaveToReceiver);
    final last = await lastCheck();
    // The first check, or the phone's clock was moved back.
    if (last == null || last.isAfter(until)) {
      await setLastCheck(until);
      return 0;
    }

    var found = 0;
    DateTime? failedAt;
    for (final sms in await read(last.subtract(_overlap), until)) {
      try {
        final result = await transactions.saveSms(
          sender: sms.sender,
          body: sms.body,
          sentAt: sms.sentAt,
          receivedAt: sms.receivedAt,
          fromInbox: true,
        );
        if (result is SmsPending) found++;
      } catch (_) {
        failedAt ??= sms.receivedAt;
      }
    }
    // A message that could not be saved is read again next time.
    await setLastCheck(failedAt ?? until);
    if (found > 0) await notify(found);
    return found;
  }
}
