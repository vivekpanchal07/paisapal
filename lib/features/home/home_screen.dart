import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/providers.dart';
import '../../app/shared_providers.dart';
import '../../app/theme.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/widgets/buttons.dart';
import '../../domain/budget_math.dart';
import '../../domain/models.dart';

/// design/screens/1-home.png. With a monthly budget the header shows
/// "Safe to spend today"; without one, what was spent this month and a link
/// to set a budget. The "You get back / You owe" card waits for step 5.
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
          _Header(
            now: now,
            spent: ref.watch(spentThisMonthProvider).value,
            total: ref.watch(monthBudgetProvider).value?.total?.use,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (pending.isNotEmpty) ...[
                  _ToSortCard(pending: pending),
                  const SizedBox(height: 16),
                ],
                if (ref.watch(friendsOverviewProvider).value case final o?
                    when o.groups.isNotEmpty) ...[
                  _FriendsCard(overview: o),
                  const SizedBox(height: 16),
                ],
                _RecentHeading(onAdd: () => context.push('/add-payment')),
                ...switch (recent) {
                  AsyncData(value: final list) when list.isEmpty => [
                    const _Empty(),
                  ],
                  AsyncData(value: final list) => [
                    for (final tx in list.take(_recentShown))
                      _RecentRow(tx: tx, now: now),
                    const SizedBox(height: 10),
                    // Design 44.
                    QuietButton(
                      label: 'See all payments',
                      onPressed: () => context.push('/payments'),
                    ),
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

/// The rest are behind "See all payments".
const _recentShown = 5;

class _Header extends StatelessWidget {
  const _Header({required this.now, required this.spent, this.total});

  final DateTime now;
  final Money? spent;

  /// The monthly total, when one is set.
  final BudgetUse? total;

  @override
  Widget build(BuildContext context) {
    final total = this.total;
    final muted = mukta(17, FontWeight.w500, color: AppColors.mutedOnInk);
    final small = mukta(15, FontWeight.w400, color: AppColors.card);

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
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
                  // Design 16: the only change to Home's header.
                  Transform.translate(
                    offset: const Offset(10, 0),
                    child: IconButton(
                      tooltip: 'Settings',
                      onPressed: () => context.push('/settings'),
                      icon: const Icon(Icons.settings_outlined),
                      color: AppColors.mutedOnInk,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                total == null ? 'Spent this month' : 'Safe to spend today',
                style: muted,
              ),
              // Large amounts shrink to fit rather than clip.
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  (total == null
                          ? (spent ?? Money.zero)
                          : safeToSpendToday(
                              limit: total.limit,
                              spent: total.spent,
                              now: now,
                            ))
                      .format(),
                  style: baloo(
                    76,
                    800,
                    color: AppColors.marigold,
                  ).copyWith(height: 1, letterSpacing: -2),
                ),
              ),
              if (total == null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => context.go('/budgets/edit'),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.pal,
                      minimumSize: const Size(48, 48),
                      padding: EdgeInsets.zero,
                      textStyle: mukta(16, FontWeight.w600),
                    ),
                    child: const Text('Set a monthly budget'),
                  ),
                )
              else ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: total.fraction,
                    minHeight: 12,
                    color: AppColors.marigold,
                    backgroundColor: AppColors.lineOnInk,
                    semanticsLabel: 'Monthly budget used',
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 12,
                  children: [
                    Text(
                      '${total.spent.format()} of ${total.limit.format()} spent',
                      style: small,
                    ),
                    Text(
                      total.spent > total.limit
                          ? '${(total.spent - total.limit).format()} over'
                          : '${total.left.format()} left',
                      style: small,
                    ),
                  ],
                ),
              ],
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

/// Design 1: "You get back / You owe", which opens the Split tab.
class _FriendsCard extends StatelessWidget {
  const _FriendsCard({required this.overview});

  final FriendsOverview overview;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(20));
    Widget part(String label, Money amount, Color color) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: mukta(15, FontWeight.w400)),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            amount.format(),
            style: baloo(24, 700, color: color).copyWith(height: 1.2),
          ),
        ),
      ],
    );
    return Material(
      color: AppColors.card,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: () => context.go('/split'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: part(
                  'You get back',
                  overview.comingIn,
                  AppColors.indigo,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: part('You owe', overview.toPay, AppColors.rust)),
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
            child: const Text('Add payment'),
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

    // Tap to change it (designs 29 and 30).
    return InkWell(
      onTap: () => context.push('/payment/${tx.id}'),
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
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
            Text(amount, style: mukta(17, FontWeight.w700)),
          ],
        ),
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
        'Nothing yet. Sorted payments and ones you add show up here.',
        style: mukta(16, FontWeight.w400, color: AppColors.mutedText),
      ),
    );
  }
}
