import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/form_parts.dart';
import '../../platform/platform_bridge.dart';
import '../../sms/share_sample.dart';
import '../../sms/sms_parser.dart';
import 'sort_screen.dart' show ignoreLabel;

/// Step 7 test, only in a build made with NOTIFICATION_TEST: which apps notify
/// about payments, and what they say. Nothing is added to Sort. Not a designed
/// screen; it goes away once notifications are read for real.
class NotificationTestScreen extends ConsumerStatefulWidget {
  const NotificationTestScreen({super.key});

  @override
  ConsumerState<NotificationTestScreen> createState() =>
      _NotificationTestScreenState();
}

class _NotificationTestScreenState
    extends ConsumerState<NotificationTestScreen> {
  late final AppLifecycleListener _lifecycle;
  bool _allowed = false;
  List<SeenNotification>? _seen;

  PlatformBridge get _bridge => ref.read(platformBridgeProvider);

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _load);
    _start();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    await _bridge.startNotificationTest();
    if (mounted) await _load();
  }

  Future<void> _load() async {
    final allowed = await _bridge.notificationAccess();
    final seen = await _bridge.testNotifications();
    if (!mounted) return;
    setState(() {
      _allowed = allowed;
      _seen = seen;
    });
  }

  Future<void> _clear() async {
    await _bridge.clearTestNotifications();
    if (mounted) await _load();
  }

  Future<void> _copy() async {
    final text = [
      for (final n in _seen!)
        '${n.appName} (${n.appId})\n${hideNumbers(n.title)}\n'
            '${hideNumbers(n.text)}',
    ].join('\n\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Copied with numbers hidden. Names are still in it, so change them '
          'before sharing.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final seen = _seen;
    final now = ref.watch(clockProvider)();
    final muted = mukta(15, FontWeight.w400, color: AppColors.mutedText);

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          BackHeader(
            title: 'Notification test',
            onBack: () => context.go('/sort/test'),
          ),
          const SizedBox(height: 8),
          Text(
            'Shows what your bank, UPI and email apps say about payments. '
            'Chats, SMS and codes are skipped. It stays on this phone for a '
            'week, and nothing is added to Sort.',
            style: mukta(16, FontWeight.w400),
          ),
          const SizedBox(height: 16),
          if (seen != null && !_allowed) ...[
            AppCard(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Text(
                  'Turn on Notification access for PaisaPal. If it is greyed '
                  "out, open the phone's Settings › Apps › PaisaPal, tap the "
                  'three dots and choose Allow restricted settings.',
                  style: mukta(16, FontWeight.w400),
                ),
              ),
            ),
            const SizedBox(height: 12),
            PrimaryButton(
              label: 'Open Notification access',
              onPressed: _bridge.openNotificationAccess,
            ),
            const SizedBox(height: 16),
          ],
          if (seen != null && seen.isEmpty)
            Text(
              _allowed
                  ? 'Listening. Make a small payment, then come back here.'
                  : 'Nothing seen yet.',
              style: muted,
            ),
          if (seen != null && seen.isNotEmpty) ...[
            Row(
              children: [
                Expanded(
                  child: QuietButton(label: 'Copy all', onPressed: _copy),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: QuietButton(label: 'Clear', onPressed: _clear),
                ),
              ],
            ),
            for (final n in seen) ...[
              const SizedBox(height: 12),
              AppCard(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${n.appName}, ${dayLabel(n.at, now)} '
                        '${n.at.hour}:${n.at.minute.toString().padLeft(2, '0')}',
                        style: muted,
                      ),
                      if (n.title.isNotEmpty)
                        Text(n.title, style: mukta(16, FontWeight.w700)),
                      Text(n.text, style: mukta(16, FontWeight.w400)),
                      const SizedBox(height: 6),
                      Text(
                        _found(parseSms('${n.title}. ${n.text}')),
                        style: mukta(15, FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  static String _found(ParsedSms p) => p.isTransaction
      ? [
          'PaisaPal reads: '
              '${p.kind == SmsKind.debit ? 'paid' : 'received'} '
              '${Money(p.amountPaise!).format()}',
          p.merchant ?? 'no name',
          if (p.lastDigits != null) 'account ${p.lastDigits}',
          if (p.referenceNo != null) 'ref ${p.referenceNo}',
        ].join(', ')
      : 'PaisaPal would skip it: ${ignoreLabel(p.ignoreReason!)}';
}
