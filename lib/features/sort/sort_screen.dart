import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/providers.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/widgets/buttons.dart';
import '../../domain/categories.dart';
import '../../domain/models.dart';
import '../../domain/repositories.dart';
import '../../sms/sms_parser.dart';

/// SMS test area, now on the database. The real Sort screen comes in step 3.
class SortScreen extends ConsumerStatefulWidget {
  const SortScreen({super.key});

  @override
  ConsumerState<SortScreen> createState() => _SortScreenState();
}

class _SortScreenState extends ConsumerState<SortScreen> {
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
    final text = Theme.of(context).textTheme;
    final inbox = ref.watch(smsInboxProvider);
    final debuggable = ref.watch(phoneInfoProvider).value?.debuggable ?? false;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
        children: [
          Text('Sort', style: text.headlineLarge),
          Text(
            'SMS test. The real Sort screen comes in step 3.',
            style: text.bodyLarge?.copyWith(color: AppColors.mutedText),
          ),
          const SizedBox(height: 16),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Test a message', style: text.titleMedium),
                const SizedBox(height: 8),
                TextField(
                  controller: _message,
                  minLines: 3,
                  maxLines: 8,
                  decoration: const InputDecoration(
                    hintText: 'Paste a bank SMS here',
                    filled: true,
                    fillColor: AppColors.ground,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(16)),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '"Read it" saves nothing. "Notify" saves it on this phone '
                  'like a real SMS.',
                  style: text.bodySmall,
                ),
                if (_preview case final preview?) ...[
                  const SizedBox(height: 12),
                  _ParsePreview(preview),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: QuietButton(label: 'Read it', onPressed: _read),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: PrimaryButton(label: 'Notify', onPressed: _notify),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (debuggable) ...[
            const SizedBox(height: 12),
            const _PhoneSendersSwitch(),
          ],
          const SizedBox(height: 24),
          Text('Received', style: text.titleLarge),
          const SizedBox(height: 4),
          ...switch (inbox) {
            AsyncData(value: final list) when list.isEmpty => [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'Nothing yet. Bank messages show up here when they arrive, '
                  'even while the app is closed.',
                  style: text.bodyLarge?.copyWith(color: AppColors.mutedText),
                ),
              ),
            ],
            AsyncData(value: final list) => [
              for (final item in list) _InboxRow(item),
            ],
            AsyncError() => [
              Text('Could not read the list.', style: text.bodyLarge),
            ],
            _ => [const Center(child: CircularProgressIndicator())],
          },
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => context.push('/setup'),
              child: const Text('Permissions and phone settings'),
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
    final text = Theme.of(context).textTheme;
    if (!parsed.isTransaction) {
      return Text(
        'Ignored: ${ignoreLabel(parsed.ignoreReason!)}',
        style: text.bodyLarge,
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
    return Text(lines.join('\n'), style: text.bodyLarge);
  }
}

class _InboxRow extends StatelessWidget {
  const _InboxRow(this.item);

  final SmsInboxItem item;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final time = '${shortDate(item.receivedAt)}, ${clockTime(item.receivedAt)}';
    final tx = item.transaction;

    final String title;
    final String status;
    if (tx == null) {
      title = item.parseStatus == SmsParseStatus.failed
          ? 'Could not read'
          : 'Ignored: not a payment';
      status = '';
    } else {
      final amount = tx.amount.format();
      final who = tx.merchant;
      title = tx.type == TransactionType.expense
          ? (who.isEmpty ? '$amount paid' : '$amount at $who')
          : (who.isEmpty ? '$amount received' : '$amount from $who');
      status = switch (tx) {
        MoneyTransaction(status: TransactionStatus.pending) => 'Waiting',
        MoneyTransaction(status: TransactionStatus.ignored) => 'Set aside',
        MoneyTransaction(type: TransactionType.transfer) => tx.note,
        MoneyTransaction(isRefund: true) => 'Refund',
        _ => tx.categoryName ?? 'Money in',
      };
    }

    final row = Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.titleSmall),
                Text(time, style: text.bodySmall),
              ],
            ),
          ),
          if (status.isNotEmpty)
            Text(
              status,
              style: text.labelLarge?.copyWith(
                color: status == 'Waiting'
                    ? AppColors.mutedText
                    : AppColors.indigo,
              ),
            ),
        ],
      ),
    );

    // Waiting payments open "Which category?".
    if (tx == null || tx.status != TransactionStatus.pending) return row;
    return InkWell(onTap: () => context.go('/sort/${tx.id}'), child: row);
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
    return AppCard(
      child: SwitchListTile(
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
      ),
    );
  }
}

String ignoreLabel(IgnoreReason reason) => switch (reason) {
  IgnoreReason.otp => 'OTP',
  IgnoreReason.paymentRequest => 'payment request',
  IgnoreReason.upcoming => 'upcoming or due',
  IgnoreReason.failed => 'failed',
  IgnoreReason.promotion => 'promotion',
  IgnoreReason.notTransaction => 'not a payment',
};

String channelLabel(PayChannel channel) => switch (channel) {
  PayChannel.upi => 'UPI',
  PayChannel.card => 'Card',
  PayChannel.atm => 'ATM',
  PayChannel.netBanking => 'Net banking',
};
