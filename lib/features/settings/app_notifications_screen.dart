import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/dates.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/form_parts.dart';
import '../../core/widgets/note_card.dart';
import '../../domain/payment_apps.dart';

/// Payments from other apps' notifications: how to turn it on (design 47),
/// then which apps to read (design 48).
class AppNotificationsScreen extends ConsumerStatefulWidget {
  const AppNotificationsScreen({super.key});

  @override
  ConsumerState<AppNotificationsScreen> createState() =>
      _AppNotificationsScreenState();
}

class _AppNotificationsScreenState
    extends ConsumerState<AppNotificationsScreen> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Back from the phone's settings: check again.
    _lifecycle = AppLifecycleListener(onResume: _check);
    Future.microtask(_check);
  }

  void _check() {
    if (!mounted) return;
    ref
      ..invalidate(notificationAccessProvider)
      ..invalidate(chosenAppsProvider);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _leave() => context.canPop() ? context.pop() : context.go('/home');

  @override
  Widget build(BuildContext context) {
    final access = ref.watch(notificationAccessProvider).value;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          children: [
            BackHeader(title: 'App notifications', onBack: _leave),
            const SizedBox(height: 12),
            if (access == false) _TurnOn(onNotNow: _leave),
            if (access ?? false) const _ChooseApps(),
          ],
        ),
      ),
    );
  }
}

class _TurnOn extends ConsumerWidget {
  const _TurnOn({required this.onNotNow});

  final VoidCallback onNotNow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bridge = ref.read(platformBridgeProvider);
    final blocked = ref.watch(phoneInfoProvider).value?.mayRestrictSms ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Banks may stop sending SMS for small payments. PaisaPal can read '
          'the payment notification from your bank app instead.',
          style: mukta(17, FontWeight.w400),
        ),
        const SizedBox(height: 16),
        const NoteCard(
          'What PaisaPal reads',
          'Android gives access to all notifications, not just some. PaisaPal '
              'looks only at the apps you choose next and skips the rest. It '
              'is only uploaded inside your own encrypted backup, and friends '
              'never see it.',
          color: AppColors.pal,
        ),
        const SizedBox(height: 16),
        Text('How to turn it on', style: baloo(20, 700)),
        const SizedBox(height: 8),
        const AppCard(
          child: Column(
            children: [
              _Step(
                1,
                'Open phone settings',
                'The button below takes you there.',
              ),
              SizedBox(height: 14),
              _Step(
                2,
                'Turn on PaisaPal',
                'Your phone asks you to confirm. Choose Allow.',
              ),
              SizedBox(height: 14),
              _Step(3, 'Come back here', 'Then choose your bank apps.'),
            ],
          ),
        ),
        if (blocked) ...[
          const SizedBox(height: 16),
          NoteCard(
            'Switch is grey or blocked?',
            'Try the switch once. Then open App info, tap the three dots at '
                'the top, choose “Allow restricted settings”, and try again.',
            color: AppColors.soft,
            action: TextButton(
              onPressed: bridge.openAppSettings,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.indigo,
                padding: EdgeInsets.zero,
                minimumSize: const Size(48, 48),
                textStyle: mukta(16, FontWeight.w600),
              ),
              child: const Text('Open App info'),
            ),
          ),
        ],
        const SizedBox(height: 20),
        InkButton(
          label: 'Open phone settings',
          onPressed: bridge.openNotificationAccess,
        ),
        TextButton(
          onPressed: onNotNow,
          style: TextButton.styleFrom(
            foregroundColor: AppColors.indigo,
            minimumSize: const Size(48, 48),
            textStyle: mukta(16, FontWeight.w600),
          ),
          child: const Text('Not now'),
        ),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step(this.number, this.title, this.text);

  final int number;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      CircleAvatar(
        radius: 16,
        backgroundColor: AppColors.marigold,
        foregroundColor: AppColors.ink,
        child: Text('$number', style: mukta(16, FontWeight.w700)),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: mukta(17, FontWeight.w700)),
            Text(
              text,
              style: mukta(15, FontWeight.w400, color: AppColors.mutedText),
            ),
          ],
        ),
      ),
    ],
  );
}

class _ChooseApps extends ConsumerWidget {
  const _ChooseApps();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final muted = mukta(14, FontWeight.w400, color: AppColors.mutedText);
    final last = ref.watch(lastNotificationProvider).value;
    final now = ref.watch(clockProvider)();
    final apps = ref.watch(chosenAppsProvider).value;
    List<PaymentApp> of(PaymentAppKind kind) => [
      ...?apps?.keys.where((a) => a.kind == kind),
    ];
    final banks = of(PaymentAppKind.bank);
    final upi = of(PaymentAppKind.upi);
    final email = of(PaymentAppKind.email);

    Widget list(List<PaymentApp> some) => AppCard(
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            for (final (i, a) in some.indexed) ...[
              if (i > 0) const Divider(height: 1),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                activeColor: AppColors.ink,
                value: apps![a],
                onChanged: (on) =>
                    ref.read(chosenAppsProvider.notifier).set(a, on ?? false),
                secondary: LetterTile(a.name),
                title: Text(a.name, style: mukta(17, FontWeight.w700)),
                subtitle: Text('On this phone', style: muted),
              ),
            ],
          ],
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Access is on', style: mukta(17, FontWeight.w700)),
                    Text(
                      last == null
                          ? 'No payment read yet'
                          : 'Last payment read: ${dayLabel(last, now)}, '
                                '${clockTime(last)}',
                      style: muted,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              TextButton(
                onPressed: ref
                    .read(platformBridgeProvider)
                    .openNotificationAccess,
                style: TextButton.styleFrom(
                  backgroundColor: AppColors.soft,
                  foregroundColor: AppColors.ink,
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(Radius.circular(14)),
                  ),
                  textStyle: mukta(16, FontWeight.w700),
                ),
                child: const Text('Turn off'),
              ),
            ],
          ),
        ),
        if (apps != null && apps.isEmpty) ...[
          const SizedBox(height: 18),
          AppCard(
            child: Text(
              'None of the apps PaisaPal can read is on this phone: '
              '${paymentApps.map((a) => a.name).join(', ')}.',
              style: mukta(16, FontWeight.w400),
            ),
          ),
        ],
        if (banks.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text('Your bank apps', style: baloo(20, 700)),
          const SizedBox(height: 8),
          list(banks),
        ],
        if (upi.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text('UPI apps', style: baloo(20, 700)),
          const SizedBox(height: 8),
          list(upi),
          const SizedBox(height: 8),
          Text(
            'Turn these on only if your bank app does not notify you about a '
            'payment.',
            style: muted,
          ),
        ],
        if (email.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text('Email', style: baloo(20, 700)),
          const SizedBox(height: 8),
          list(email),
          const SizedBox(height: 8),
          Text(
            'For banks that email you about a payment. Only bank payment '
            'alerts are kept; other emails are skipped. No Google permission '
            'needed.',
            style: muted,
          ),
        ],
        const SizedBox(height: 18),
        const NoteCard(
          'Two messages, one payment',
          'If an SMS and a notification show the same amount within 10 '
              'minutes, PaisaPal counts it once. You can undo that on the '
              'payment.',
          color: AppColors.soft,
        ),
        const SizedBox(height: 16),
        Text(
          'Only apps found on this phone are listed. OTPs and chats are '
          'skipped.',
          style: muted,
        ),
      ],
    );
  }
}
