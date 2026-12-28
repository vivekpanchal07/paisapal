import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/gmail_providers.dart';
import '../../app/providers.dart';
import '../../app/shared_providers.dart';
import '../../app/theme.dart';
import '../../core/dates.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/form_parts.dart';
import '../../core/widgets/note_card.dart';
import '../../domain/shared_repositories.dart';
import '../../sms/bank_email.dart';

/// Payments from bank emails: turn on (design 51), then status (design 52).
class GmailScreen extends ConsumerWidget {
  const GmailScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void leave() => context.canPop() ? context.pop() : context.go('/home');
    final state = ref.watch(gmailProvider).value;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          children: [
            BackHeader(title: 'Gmail', onBack: leave),
            const SizedBox(height: 12),
            if (state != null)
              if (state.settings.on)
                _Status(state: state)
              else
                _TurnOn(onNotNow: leave),
          ],
        ),
      ),
    );
  }
}

TextStyle get _muted => mukta(14, FontWeight.w400, color: AppColors.mutedText);

class _TurnOn extends ConsumerStatefulWidget {
  const _TurnOn({required this.onNotNow});

  final VoidCallback onNotNow;

  @override
  ConsumerState<_TurnOn> createState() => _TurnOnState();
}

class _TurnOnState extends ConsumerState<_TurnOn> {
  bool _busy = false;

  Future<void> _allow() async {
    setState(() => _busy = true);
    String? problem;
    try {
      if (!await ref.read(gmailProvider.notifier).turnOn()) {
        problem = 'Gmail stays off.';
      }
    } on SignInCancelled {
      problem = 'Gmail stays off.';
    } catch (_) {
      problem = 'Could not turn it on. Check the internet connection.';
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (problem != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(problem)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = ref.watch(currentUserProvider).value?.email;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Banks also email you about payments. PaisaPal can find those '
          'emails and add the payments to Sort.',
          style: mukta(17, FontWeight.w400),
        ),
        const SizedBox(height: 16),
        const NoteCard(
          'What PaisaPal reads',
          'Google gives access to read all your mail. PaisaPal asks only for '
              'mail from the bank addresses below. It is read on this phone. '
              'Only the payment is kept, not the email. PaisaPal cannot send '
              'or delete mail.',
          color: AppColors.pal,
        ),
        const SizedBox(height: 16),
        Text('Bank addresses', style: baloo(20, 700)),
        const SizedBox(height: 8),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, s) in bankSenders.indexed) ...[
                if (i > 0) const Divider(height: 17),
                Text(s.name, style: mukta(17, FontWeight.w700)),
                Text(s.address, style: _muted),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        const NoteCard(
          'Google will show a warning',
          'It says Google hasn’t verified this app, because PaisaPal is a '
              'private app. To go on, tap Advanced, then “Go to PaisaPal”.',
          color: AppColors.soft,
        ),
        const SizedBox(height: 16),
        Text(
          email == null
              ? 'You choose your Google account first.'
              : 'Account: $email',
          style: _muted,
        ),
        const SizedBox(height: 20),
        InkButton(
          label: _busy ? 'Working…' : 'Allow Gmail',
          onPressed: _busy ? null : _allow,
        ),
        TextButton(
          onPressed: _busy ? null : widget.onNotNow,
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

class _Status extends ConsumerWidget {
  const _Status({required this.state});

  final GmailState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gmail = ref.read(gmailProvider.notifier);
    final email = ref.watch(currentUserProvider).value?.email;
    final now = ref.watch(clockProvider)();
    final settings = state.settings;
    final last = settings.checkedTo;

    Future<void> check() async {
      final found = await gmail.check(ask: true);
      if (!context.mounted || ref.read(gmailProvider).value?.problem != null) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(switch (found) {
            0 => 'No new payments.',
            1 => '1 new payment in Sort.',
            _ => '$found new payments in Sort.',
          }),
        ),
      );
    }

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
                    Text('Gmail is on', style: mukta(17, FontWeight.w700)),
                    if (email != null) Text(email, style: _muted),
                    if (state.problem case final p?)
                      Text(
                        p,
                        style: mukta(
                          14,
                          FontWeight.w600,
                          color: AppColors.rust,
                        ),
                      )
                    else if (last != null)
                      Text(
                        'Last checked: ${dayLabel(last, now)}, '
                        '${clockTime(last)}',
                        style: _muted,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              TextButton(
                onPressed: state.checking ? null : gmail.turnOff,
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
        const SizedBox(height: 16),
        QuietButton(
          label: state.checking ? 'Checking…' : 'Check now',
          onPressed: state.checking ? null : check,
        ),
        const SizedBox(height: 18),
        Text('Read mail from', style: baloo(20, 700)),
        const SizedBox(height: 8),
        AppCard(
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              children: [
                for (final (i, s) in bankSenders.indexed) ...[
                  if (i > 0) const Divider(height: 1),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    activeColor: AppColors.ink,
                    value: !settings.off.contains(s.address),
                    onChanged: state.checking
                        ? null
                        : (on) => gmail.setSender(s.address, on ?? false),
                    secondary: LetterTile(s.name),
                    title: Text(s.name, style: mukta(17, FontWeight.w700)),
                    subtitle: Text(s.address, style: _muted),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        const NoteCard(
          'When it checks',
          'Each time you open PaisaPal. Emails from before you turned this on '
              'are not added. A payment that also came by SMS or an app counts '
              'once.',
          color: AppColors.soft,
        ),
      ],
    );
  }
}
