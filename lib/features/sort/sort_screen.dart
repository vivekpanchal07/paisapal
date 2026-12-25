import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/dates.dart';
import '../../core/widgets/buttons.dart';
import '../../domain/models.dart';
import '../../sms/sms_parser.dart';

/// Design 24: the Sort tab. Payments waiting for a category first, then the
/// ones sorted lately. "Test a message" sits behind the top-right button.
class SortScreen extends ConsumerWidget {
  const SortScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref.watch(pendingProvider);
    final inbox = ref.watch(smsInboxProvider).value ?? const [];
    final now = ref.watch(clockProvider)();
    final waiting = pending.value ?? const <MoneyTransaction>[];
    final sorted = [
      for (final item in inbox)
        if (item.transaction case final tx?
            when tx.status != TransactionStatus.pending)
          item,
    ].take(10).toList();

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Sort', style: baloo(32, 800).copyWith(height: 1)),
              ),
              TextButton.icon(
                onPressed: () => context.go('/sort/test'),
                icon: const Icon(
                  Icons.chat_bubble_outline,
                  size: 18,
                  color: AppColors.indigo,
                ),
                label: const Text('Test a message'),
                style: TextButton.styleFrom(
                  backgroundColor: AppColors.card,
                  foregroundColor: AppColors.ink,
                  minimumSize: const Size(48, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(Radius.circular(14)),
                  ),
                  textStyle: mukta(16, FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(child: Text('To sort', style: baloo(20, 700))),
              if (waiting.isNotEmpty)
                Text(
                  '${waiting.length} waiting',
                  style: mukta(16, FontWeight.w600, color: AppColors.mutedText),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (pending is AsyncLoading && waiting.isEmpty)
            const Center(child: CircularProgressIndicator())
          else if (waiting.isEmpty)
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('All sorted', style: mukta(17, FontWeight.w700)),
                  Text(
                    'Nothing waiting. Bank messages show up here when they '
                    'arrive, even while the app is closed.',
                    style: mukta(
                      15,
                      FontWeight.w400,
                      color: AppColors.mutedText,
                    ),
                  ),
                ],
              ),
            )
          else ...[
            AppCard(
              child: Column(
                children: [
                  for (final (i, tx) in waiting.indexed)
                    _WaitingRow(tx: tx, now: now, first: i == 0),
                ],
              ),
            ),
            const SizedBox(height: 10),
            InkButton(
              label: 'Start sorting',
              onPressed: () => context.go('/sort/${waiting.first.id}'),
            ),
          ],
          if (sorted.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text('Recently sorted', style: baloo(20, 700)),
            const SizedBox(height: 4),
            for (final item in sorted) _SortedRow(item: item, now: now),
          ],
        ],
      ),
    );
  }
}

class _WaitingRow extends StatelessWidget {
  const _WaitingRow({required this.tx, required this.now, required this.first});

  final MoneyTransaction tx;
  final DateTime now;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final fromFriend = tx.source == TransactionSource.split;
    final income = tx.type == TransactionType.income;
    final name = tx.merchant.isNotEmpty
        ? tx.merchant
        : income
        ? 'Money in'
        : 'Payment';
    final amount = fromFriend
        ? tx.myShare.format()
        : '${income ? '+' : ''}${tx.amount.format()}';
    return InkWell(
      onTap: () => context.go('/sort/${tx.id}'),
      child: Container(
        constraints: const BoxConstraints(minHeight: 68),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          border: first
              ? null
              : const Border(top: BorderSide(color: AppColors.line)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: mukta(17, FontWeight.w700)),
                  Text(
                    [
                      '${dayLabel(tx.occurredAt, now)}, '
                          '${clockTime(tx.occurredAt)}',
                      if (fromFriend) 'your share',
                    ].join(' · '),
                    style: mukta(
                      14,
                      FontWeight.w400,
                      color: AppColors.mutedText,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(amount, style: baloo(20, 800)),
            const Icon(Icons.chevron_right, color: AppColors.mutedText),
          ],
        ),
      ),
    );
  }
}

class _SortedRow extends StatelessWidget {
  const _SortedRow({required this.item, required this.now});

  final SmsInboxItem item;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final tx = item.transaction!;
    final who = tx.merchant;
    final title = tx.type == TransactionType.expense
        ? (who.isEmpty ? 'Payment' : who)
        : (who.isEmpty ? 'Money in' : who);
    final status = switch (tx) {
      MoneyTransaction(status: TransactionStatus.ignored) => 'Set aside',
      MoneyTransaction(type: TransactionType.transfer) => tx.note,
      MoneyTransaction(isRefund: true) => 'Refund',
      _ => tx.categoryName ?? 'Money in',
    };
    return InkWell(
      onTap: () => context.push('/payment/${tx.id}'),
      child: Container(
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
                  Text(title, style: mukta(16, FontWeight.w600)),
                  Text(
                    '$status · ${dayLabel(item.receivedAt, now)}',
                    style: mukta(
                      14,
                      FontWeight.w400,
                      color: AppColors.mutedText,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              '${tx.type == TransactionType.income ? '+' : ''}'
              '${tx.amount.format()}',
              style: mukta(16, FontWeight.w700),
            ),
          ],
        ),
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
