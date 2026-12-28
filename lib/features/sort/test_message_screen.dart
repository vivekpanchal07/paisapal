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
import '../../domain/categories.dart';
import '../../domain/repositories.dart';
import '../../sms/sms_parser.dart';
import 'sort_screen.dart' show channelLabel, ignoreLabel;

/// Design 25: paste a bank SMS to see what PaisaPal reads, or to save it
/// like a real one. Opened from the Sort tab's top-right button.
class TestMessageScreen extends ConsumerStatefulWidget {
  const TestMessageScreen({super.key});

  @override
  ConsumerState<TestMessageScreen> createState() => _TestMessageScreenState();
}

class _TestMessageScreenState extends ConsumerState<TestMessageScreen> {
  final _message = TextEditingController();
  ParsedSms? _preview;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  void _read() => setState(() => _preview = parseSms(_message.text));

  Future<void> _notify() async {
    final result = await ref.read(testMessageProvider)(_message.text);
    if (!mounted) return;
    setState(() => _preview = parseSms(_message.text));
    final note = switch (result) {
      SmsPending() => null,
      SmsDuplicate() =>
        'Already saved: an earlier message has the same reference number, '
            'so this is the same payment. No second notification.',
      SmsNotTransaction() => 'Not a payment, so no notification.',
    };
    if (note != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(note)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final debuggable = ref.watch(phoneInfoProvider).value?.debuggable ?? false;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          BackHeader(
            title: 'Test a message',
            onBack: () => context.go('/sort'),
          ),
          const SizedBox(height: 8),
          Text(
            'Paste a bank SMS to see what PaisaPal reads from it. Nothing is '
            'saved unless you tap Notify.',
            style: mukta(17, FontWeight.w400),
          ),
          const SizedBox(height: 16),
          Text('Message', style: mukta(16, FontWeight.w600)),
          const SizedBox(height: 6),
          TextField(
            controller: _message,
            minLines: 3,
            maxLines: 8,
            style: mukta(16, FontWeight.w400),
            decoration: InputDecoration(
              hintText: 'Paste a bank SMS here',
              hintStyle: mukta(16, FontWeight.w400, color: AppColors.mutedText),
              filled: true,
              fillColor: AppColors.card,
              border: const OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(14)),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: QuietButton(label: 'Read it', onPressed: _read),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: PrimaryButton(label: 'Notify', onPressed: _notify),
              ),
            ],
          ),
          if (_preview case final preview?) ...[
            const SizedBox(height: 16),
            AppCard(child: _ParsePreview(preview)),
          ],
          const SizedBox(height: 24),
          AppCard(
            child: Column(
              children: [
                if (debuggable) ...[
                  const _PhoneSendersSwitch(),
                  const Divider(height: 1),
                ],
                if (ref.watch(notificationTestProvider)) ...[
                  Material(
                    type: MaterialType.transparency,
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Notification test',
                        style: mukta(16, FontWeight.w400),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right,
                        color: AppColors.mutedText,
                      ),
                      onTap: () => context.go('/sort/test/notifications'),
                    ),
                  ),
                  const Divider(height: 1),
                ],
                InkWell(
                  onTap: () => context.push('/setup'),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 56),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Permissions and phone settings',
                            style: mukta(16, FontWeight.w400),
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right,
                          color: AppColors.mutedText,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ParsePreview extends StatelessWidget {
  const _ParsePreview(this.parsed);

  final ParsedSms parsed;

  @override
  Widget build(BuildContext context) {
    if (!parsed.isTransaction) {
      return Text(
        'Ignored: ${ignoreLabel(parsed.ignoreReason!)}',
        style: mukta(16, FontWeight.w600),
      );
    }
    final suggested = parsed.kind == SmsKind.debit
        ? guessCategory(parsed.merchant)
        : null;
    final date = parsed.date;
    final lines = [
      '${parsed.kind == SmsKind.debit ? 'Paid' : 'Received'} '
          '${Money(parsed.amountPaise!).format()}',
      'Merchant: ${parsed.merchant ?? 'not found'}',
      if (parsed.channel != null) 'Via: ${channelLabel(parsed.channel!)}',
      if (parsed.lastDigits != null) 'Account ending: ${parsed.lastDigits}',
      if (parsed.referenceNo != null) 'Reference: ${parsed.referenceNo}',
      if (date != null) 'Date: ${shortDate(date)}',
      if (suggested != null) 'Suggested: $suggested',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('What PaisaPal found', style: mukta(17, FontWeight.w700)),
        const SizedBox(height: 4),
        Text(lines.join('\n'), style: mukta(16, FontWeight.w400)),
      ],
    );
  }
}

class _PhoneSendersSwitch extends ConsumerStatefulWidget {
  const _PhoneSendersSwitch();

  @override
  ConsumerState<_PhoneSendersSwitch> createState() =>
      _PhoneSendersSwitchState();
}

class _PhoneSendersSwitchState extends ConsumerState<_PhoneSendersSwitch> {
  bool? _on;

  @override
  void initState() {
    super.initState();
    ref
        .read(platformBridgeProvider)
        .acceptPhoneSenders()
        .then((v) => mounted ? setState(() => _on = v) : null);
  }

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Read SMS from phone numbers'),
      subtitle: const Text(
        'Debug builds only. Lets a friend text you a made-up bank message.',
      ),
      value: _on ?? false,
      onChanged: _on == null
          ? null
          : (value) async {
              await ref
                  .read(platformBridgeProvider)
                  .setAcceptPhoneSenders(value);
              setState(() => _on = value);
            },
    );
  }
}
