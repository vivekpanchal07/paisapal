import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/shared_providers.dart';
import '../../app/theme.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/widgets/buttons.dart';
import '../../domain/shared.dart';
import '../../platform/launchers.dart';
import 'archive.dart';

/// Design 12: one group, who owes whom (simplified), and its expenses.
class GroupScreen extends ConsumerWidget {
  const GroupScreen({super.key, required this.groupId});

  final String groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(groupSummaryProvider(groupId));
    final expenses =
        ref.watch(groupExpensesProvider(groupId)).value ?? const [];
    final settlements =
        ref.watch(groupSettlementsProvider(groupId)).value ?? const [];

    return switch (summary) {
      AsyncData(:final value) => _content(
        context,
        ref,
        value,
        expenses,
        settlements,
      ),
      AsyncError() => const Center(child: Text('Could not open the group.')),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }

  Widget _content(
    BuildContext context,
    WidgetRef ref,
    GroupSummary s,
    List<SharedExpense> expenses,
    List<Settlement> settlements,
  ) {
    final g = s.group;
    final me = myIdsIn(g, s.myId);
    final spent = expenses
        .where((e) => !e.deleted)
        .fold(Money.zero, (sum, e) => sum + e.amount);
    final b = s.myBalance;

    // Expenses and settle-ups together, newest first.
    final items = <({DateTime date, Widget row})>[
      for (final e in expenses.where((e) => !e.deleted))
        (date: e.date, row: _ExpenseRow(expense: e, group: g, me: me)),
      for (final x in settlements.where((x) => !x.deleted))
        (date: x.date, row: _SettlementRow(settlement: x, group: g, me: me)),
    ]..sort((a, z) => z.date.compareTo(a.date));

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        DecoratedBox(
          decoration: const BoxDecoration(
            color: AppColors.pal,
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
          ),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 24, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Back',
                        onPressed: () => context.go('/split'),
                        icon: const Icon(Icons.chevron_left, size: 32),
                        color: AppColors.ink,
                      ),
                      const Spacer(),
                      // Shrinks under large text instead of running off.
                      Flexible(
                        child: TextButton(
                          onPressed: () =>
                              context.go('/split/group/$groupId/people'),
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.ink,
                            minimumSize: const Size(48, 48),
                            textStyle: mukta(16, FontWeight.w600),
                          ),
                          child: const Text(
                            'Invite and people',
                            textAlign: TextAlign.end,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${g.name} · '
                          '${b.isNegative
                              ? 'you owe'
                              : b.isZero
                              ? 'all even'
                              : 'you get back'}',
                          style: mukta(17, FontWeight.w600),
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            b.abs().format(),
                            style: baloo(
                              64,
                              800,
                            ).copyWith(height: 1, letterSpacing: -2),
                          ),
                        ),
                        Text(
                          '${g.people.length} people · ${s.expenseCount} '
                          'expenses · ${spent.format()} spent together',
                          style: mukta(16, FontWeight.w400),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('To settle up', style: baloo(20, 700)),
              Text(
                'The fewest payments that make everyone even.',
                style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
              ),
              const SizedBox(height: 8),
              if (s.transfers.isEmpty)
                Text(
                  'Everyone is even.',
                  style: mukta(16, FontWeight.w400, color: AppColors.mutedText),
                )
              else
                AppCard(
                  child: Column(
                    children: [
                      for (final (i, t) in s.transfers.indexed)
                        _TransferRow(
                          transfer: t,
                          group: g,
                          me: me,
                          first: i == 0,
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 20),
              Text('Expenses', style: baloo(20, 700)),
              const SizedBox(height: 8),
              if (items.isEmpty)
                Text(
                  'No expenses yet.',
                  style: mukta(16, FontWeight.w400, color: AppColors.mutedText),
                ),
              for (final item in items) item.row,
              const SizedBox(height: 24),
              PrimaryButton(
                label: 'Add expense',
                onPressed: () => context.go('/split/group/$groupId/add'),
              ),
              const SizedBox(height: 4),
              ArchiveButton(
                groupId: groupId,
                name: g.name,
                what: 'group',
                even: b.isZero,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TransferRow extends ConsumerWidget {
  const _TransferRow({
    required this.transfer,
    required this.group,
    required this.me,
    required this.first,
  });

  final Transfer transfer;
  final SharedGroup group;
  final Set<String> me;
  final bool first;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final toMe = me.contains(transfer.to);
    final fromMe = me.contains(transfer.from);
    final amount = transfer.amount.format();
    final other = toMe ? transfer.from : transfer.to;
    final guest = Person.isGuestId(other);

    final String name;
    final String note;
    final Color color;
    if (toMe) {
      name = group.nameOf(transfer.from);
      note = 'pays you $amount';
      color = AppColors.indigo;
    } else if (fromMe) {
      name = group.nameOf(transfer.to);
      note = 'you pay $amount';
      color = AppColors.rust;
    } else {
      name = group.nameOf(transfer.from);
      note = 'pays ${group.nameOf(transfer.to)} $amount';
      color = AppColors.mutedText;
    }

    final settle = '/split/group/${group.id}/settle/$other';
    final Widget? action = toMe
        ? guest
              ? _SmallButton(label: 'Record', onTap: () => context.go(settle))
              : _SmallButton(
                  label: 'Remind',
                  onTap: () async {
                    // Wait for the profile: the reminder carries my UPI id.
                    final me = await ref.read(profileProvider.future);
                    await ref
                        .read(launchersProvider)
                        .whatsApp(
                          reminderText(
                            friendName: name,
                            amount: transfer.amount,
                            groupName: group.name,
                            myUpiId: me?.upiId,
                          ),
                        );
                  },
                )
        : fromMe
        ? _SmallButton(
            label: 'Pay',
            color: AppColors.marigold,
            onTap: () => context.go(settle),
          )
        : null;

    return Container(
      constraints: const BoxConstraints(minHeight: 72),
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
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text.rich(
                  TextSpan(
                    text: name,
                    style: mukta(17, FontWeight.w700),
                    children: [
                      if (guest)
                        TextSpan(
                          text: '  not on PaisaPal',
                          style: mukta(
                            14,
                            FontWeight.w400,
                            color: AppColors.mutedText,
                          ),
                        ),
                    ],
                  ),
                ),
                Text(note, style: mukta(15, FontWeight.w600, color: color)),
              ],
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

class _SmallButton extends StatelessWidget {
  const _SmallButton({
    required this.label,
    required this.onTap,
    this.color = AppColors.soft,
  });

  final String label;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 108, minHeight: 44),
      child: FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          backgroundColor: color,
          foregroundColor: AppColors.ink,
          elevation: 0,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(14)),
          ),
          textStyle: mukta(16, FontWeight.w700),
        ),
        child: Text(label),
      ),
    );
  }
}

class _ExpenseRow extends StatelessWidget {
  const _ExpenseRow({
    required this.expense,
    required this.group,
    required this.me,
  });

  final SharedExpense expense;
  final SharedGroup group;
  final Set<String> me;

  @override
  Widget build(BuildContext context) {
    final mine = me.fold(
      Money.zero,
      (s, id) => s + (expense.shares[id] ?? Money.zero),
    );
    final payer = me.contains(expense.paidBy)
        ? 'You'
        : group.nameOf(expense.paidBy);
    // Tap to change or delete the bill.
    return InkWell(
      onTap: () => context.go('/split/group/${group.id}/edit/${expense.id}'),
      child: _Line(
        title: expense.title.isEmpty ? 'Expense' : expense.title,
        subtitle:
            '$payer paid ${expense.amount.format()} · your share '
            '${mine.format()} · ${shortDate(expense.date)}',
        amount: mine.format(),
      ),
    );
  }
}

class _SettlementRow extends StatelessWidget {
  const _SettlementRow({
    required this.settlement,
    required this.group,
    required this.me,
  });

  final Settlement settlement;
  final SharedGroup group;
  final Set<String> me;

  @override
  Widget build(BuildContext context) {
    String who(String id) => me.contains(id) ? 'You' : group.nameOf(id);
    return _Line(
      title: '${who(settlement.from)} paid ${who(settlement.to)}',
      subtitle:
          'Settle-up, ${settlement.method == SettleMethod.upi ? 'UPI' : 'cash'}'
          ' · ${shortDate(settlement.date)}',
      amount: settlement.amount.format(),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({
    required this.title,
    required this.subtitle,
    required this.amount,
  });

  final String title;
  final String subtitle;
  final String amount;

  @override
  Widget build(BuildContext context) {
    return Container(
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
