import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../domain/models.dart';

/// design/screens/1-home.png. Until budgets (step 4) the header shows what
/// was spent this month instead of "Safe to spend today", and the
/// "You get back / You owe" card waits for step 5.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    final pending = ref.watch(pendingProvider).value ?? const [];
    final recent = ref.watch(recentProvider);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          _Header(now: now, spent: ref.watch(spentThisMonthProvider).value),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (pending.isNotEmpty) ...[
                  _ToSortCard(pending: pending),
                  const SizedBox(height: 16),
                ],
                _RecentHeading(onAdd: () => context.push('/add-cash')),
                ...switch (recent) {
                  AsyncData(value: final list) when list.isEmpty => [
                    const _Empty(),
                  ],
                  AsyncData(value: final list) => [
                    for (final tx in list) _RecentRow(tx: tx, now: now),
                  ],
                  _ => const <Widget>[],
                },
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.now, required this.spent});

  final DateTime now;
  final Money? spent;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'PaisaPal',
                    style: baloo(20, 700, color: AppColors.card),
                  ),
                  const Spacer(),
                  Flexible(
                    child: Text(
                      headerDate(now),
                      textAlign: TextAlign.end,
                      style: mukta(
                        15,
                        FontWeight.w400,
                        color: AppColors.mutedOnInk,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                'Spent this month',
                style: mukta(17, FontWeight.w500, color: AppColors.mutedOnInk),
              ),
              // Large amounts shrink to fit rather than clip.
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  (spent ?? Money.zero).format(),
                  style: baloo(
                    76,
                    800,
                    color: AppColors.marigold,
                  ).copyWith(height: 1, letterSpacing: -2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToSortCard extends StatelessWidget {
  const _ToSortCard({required this.pending});

  final List<MoneyTransaction> pending;

  @override
  Widget build(BuildContext context) {
    final newest = pending.first;
    final count = pending.length;
    final where = newest.merchant.isEmpty ? '' : ' at ${newest.merchant}';
    const radius = BorderRadius.all(Radius.circular(20));

    return Material(
      color: AppColors.marigold,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: () => context.go('/sort/${newest.id}'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      count == 1
                          ? '1 message to sort'
                          : '$count messages to sort',
                      style: mukta(18, FontWeight.w700),
                    ),
                    Text(
                      'Newest: ${newest.amount.format()}$where',
                      style: mukta(15, FontWeight.w400),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.ink, size: 28),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecentHeading extends StatelessWidget {
  const _RecentHeading({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Expanded(child: Text('Recent', style: baloo(20, 700))),
          TextButton(
            onPressed: onAdd,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.indigo,
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              textStyle: mukta(16, FontWeight.w600),
            ),
            child: const Text('Add cash expense'),
          ),
        ],
      ),
    );
  }
}

class _RecentRow extends StatelessWidget {
  const _RecentRow({required this.tx, required this.now});

  final MoneyTransaction tx;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final isIncome = tx.type == TransactionType.income;
    final isTransfer = tx.type == TransactionType.transfer;
    final day = dayLabel(tx.occurredAt, now);

    // Transfers and card bills show their amount but say they are not
    // spending (rule 4). Refunds show the part that came back to the user.
    final String subtitle;
    final String amount;
    if (isTransfer) {
      subtitle = 'Not spending, $day';
      amount = tx.amount.format();
    } else if (tx.isRefund) {
      subtitle = '${tx.categoryName ?? 'Refund'}, refund, $day';
      amount = '+${(-tx.myShare).format()}';
    } else if (isIncome) {
      subtitle = 'Money in, $day';
      amount = '+${tx.amount.format()}';
    } else {
      final what = tx.categoryName ?? 'No category';
      subtitle = tx.isShared
          ? '$what, your share of ${tx.amount.format()}'
          : '$what, $day';
      amount = tx.myShare.format();
    }

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tx.title, style: mukta(16, FontWeight.w600)),
                Text(
                  subtitle,
                  style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(amount, style: mukta(17, FontWeight.w700)),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: Text(
        'Nothing yet. Sorted payments and cash expenses show up here.',
        style: mukta(16, FontWeight.w400, color: AppColors.mutedText),
      ),
    );
  }
}
