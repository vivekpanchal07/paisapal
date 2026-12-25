import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/shared_providers.dart';
import '../../app/theme.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/form_parts.dart';
import '../../domain/shared.dart';
import '../../platform/launchers.dart';
import 'archive.dart';

/// Design 19: one friend, what we stand at across every group, and what we
/// split just between the two of us.
class FriendScreen extends ConsumerWidget {
  const FriendScreen({super.key, required this.friendKey});

  final String friendKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = ref.watch(friendsOverviewProvider);
    return switch (overview) {
      AsyncData(:final value) => () {
        final f = value.friends.where((x) => x.key == friendKey).firstOrNull;
        if (f == null) {
          return SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              children: [
                BackHeader(title: 'Friend', onBack: () => context.go('/split')),
                const SizedBox(height: 12),
                Text(
                  'You are even with this friend, and you have no one-to-one '
                  'split with them.',
                  style: mukta(17, FontWeight.w400),
                ),
              ],
            ),
          );
        }
        return _FriendPage(friend: f);
      }(),
      AsyncError() => const Center(child: Text('Could not open this friend.')),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }
}

class _FriendPage extends ConsumerWidget {
  const _FriendPage({required this.friend});

  final FriendBalance friend;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = friend;
    final b = f.balance;
    final directId = f.directGroupId;
    final settle = '/split/group/${f.groupId}/settle/${f.personId}';
    final places = f.parts.length;

    final Widget? actions = b.isZero
        ? null
        : b.isNegative
        ? _WhiteButton(label: 'Pay', onTap: () => context.go(settle))
        : f.isGuest
        ? _WhiteButton(label: 'Record payment', onTap: () => context.go(settle))
        : Row(
            children: [
              Expanded(
                child: _WhiteButton(
                  label: 'Remind',
                  onTap: () => remindFriend(context, ref, f),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _WhiteButton(
                  label: 'Record payment',
                  onTap: () => context.go(settle),
                ),
              ),
            ],
          );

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
                      if (directId != null)
                        Flexible(
                          child: TextButton(
                            onPressed: () =>
                                context.go('/split/add-friend?group=$directId'),
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.ink,
                              minimumSize: const Size(48, 48),
                              textStyle: mukta(16, FontWeight.w600),
                            ),
                            child: const Text(
                              'Code and details',
                              textAlign: TextAlign.end,
                            ),
                          ),
                        ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '${f.name} · '
                          '${b.isNegative
                              ? 'you owe'
                              : b.isZero
                              ? 'all even'
                              : 'owes you'}',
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
                          places <= 1
                              ? 'Everything between you two'
                              : 'Everything between you two, across '
                                    '$places places',
                          style: mukta(16, FontWeight.w400),
                        ),
                        if (actions != null) ...[
                          const SizedBox(height: 14),
                          actions,
                        ],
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
              Text('Where it comes from', style: baloo(20, 700)),
              if (directId != null)
                Text(
                  'Each place keeps its own record. Settling here settles the '
                  'direct part.',
                  style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
                ),
              const SizedBox(height: 8),
              AppCard(
                child: Column(
                  children: [
                    for (final (i, p) in f.parts.indexed)
                      _PartRow(part: p, first: i == 0),
                  ],
                ),
              ),
              if (directId != null) ...[
                const SizedBox(height: 20),
                Text('Just you two', style: baloo(20, 700)),
                const SizedBox(height: 8),
                _DirectHistory(groupId: directId, friendName: f.name),
              ],
              const SizedBox(height: 24),
              PrimaryButton(
                label: directId != null
                    ? 'Add expense with ${f.name}'
                    : 'Split just with ${f.name}',
                onPressed: () => _addExpense(context, ref),
              ),
              if (directId != null) ...[
                const SizedBox(height: 4),
                ArchiveButton(
                  groupId: directId,
                  name: f.name,
                  what: 'friend',
                  even:
                      f.parts
                          .where((p) => p.isDirect)
                          .firstOrNull
                          ?.amount
                          .isZero ??
                      true,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

extension on _FriendPage {
  /// A new one-to-one bill. An archived one-to-one split with this friend is
  /// brought back instead of making a second one.
  Future<void> _addExpense(BuildContext context, WidgetRef ref) async {
    final f = friend;
    var directId = f.directGroupId;
    if (directId == null) {
      final archived =
          ref.read(friendsOverviewProvider).value?.archived ?? const [];
      directId = archived
          .where(
            (s) =>
                s.group.isDirect &&
                s.group.otherThan(s.myId) != null &&
                friendKey(s.group, s.group.otherThan(s.myId)!.id) == f.key,
          )
          .firstOrNull
          ?.group
          .id;
      if (directId != null) await setArchived(ref, directId, false);
    }
    if (!context.mounted) return;
    context.go(
      directId != null
          ? '/split/group/$directId/add'
          : '/split/add-friend?name=${Uri.encodeQueryComponent(f.name)}',
    );
  }
}

/// Opens WhatsApp with a reminder to [friend], carrying my UPI id.
Future<void> remindFriend(
  BuildContext context,
  WidgetRef ref,
  FriendBalance friend,
) async {
  final only = friend.parts.length == 1 ? friend.parts.first : null;
  final me = await ref.read(profileProvider.future);
  final opened = await ref
      .read(launchersProvider)
      .whatsApp(
        reminderText(
          friendName: friend.name,
          amount: friend.balance,
          groupName: only == null || only.isDirect
              ? 'what we split'
              : only.groupName,
          myUpiId: me?.upiId,
        ),
      );
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('WhatsApp did not open.')));
  }
}

class _PartRow extends ConsumerWidget {
  const _PartRow({required this.part, required this.first});

  final FriendPart part;
  final bool first;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = part.amount;
    final count = part.isDirect
        ? ref.watch(groupSummaryProvider(part.groupId)).value?.expenseCount ?? 0
        : 0;
    final row = Container(
      constraints: const BoxConstraints(minHeight: 64),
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
                Text(
                  part.isDirect ? 'Just you two' : part.groupName,
                  style: mukta(17, FontWeight.w700),
                ),
                Text(
                  part.isDirect
                      ? '$count ${count == 1 ? 'expense' : 'expenses'}'
                      : 'group of ${part.people}',
                  style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            a.isZero
                ? 'even'
                : a.isNegative
                ? 'you pay ${a.abs().format()}'
                : 'gets you ${a.format()}',
            style: mukta(
              16,
              FontWeight.w700,
              color: a.isZero
                  ? AppColors.mutedText
                  : a.isNegative
                  ? AppColors.rust
                  : AppColors.indigo,
            ),
          ),
        ],
      ),
    );
    if (part.isDirect) return row;
    return InkWell(
      onTap: () => context.go('/split/group/${part.groupId}'),
      child: row,
    );
  }
}

/// Expenses and settle-ups of the one-to-one split, newest first.
class _DirectHistory extends ConsumerWidget {
  const _DirectHistory({required this.groupId, required this.friendName});

  final String groupId;
  final String friendName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(groupSummaryProvider(groupId)).value;
    final expenses =
        ref.watch(groupExpensesProvider(groupId)).value ?? const [];
    final settlements =
        ref.watch(groupSettlementsProvider(groupId)).value ?? const [];
    if (summary == null) return const SizedBox.shrink();
    final me = myIdsIn(summary.group, summary.myId);

    final rows = <({DateTime date, Widget row})>[
      for (final e in expenses.where((e) => !e.deleted))
        () {
          final iPaid = me.contains(e.paidBy);
          final mine = me.fold(
            Money.zero,
            (s, id) => s + (e.shares[id] ?? Money.zero),
          );
          final theirs = e.amount - mine;
          return (
            date: e.date,
            // Tap to change or delete the bill.
            row: InkWell(
              onTap: () => context.go('/split/group/$groupId/edit/${e.id}'),
              child: _HistoryLine(
                title: e.title.isEmpty ? 'Expense' : e.title,
                subtitle: iPaid
                    ? 'You paid ${e.amount.format()} · $friendName\'s share '
                          '${theirs.format()} · ${shortDate(e.date)}'
                    : '$friendName paid ${e.amount.format()} · your share '
                          '${mine.format()} · ${shortDate(e.date)}',
                amount: iPaid ? '+${theirs.format()}' : '−${mine.format()}',
                color: iPaid ? AppColors.indigo : AppColors.rust,
              ),
            ),
          );
        }(),
      for (final x in settlements.where((x) => !x.deleted))
        (
          date: x.date,
          row: _HistoryLine(
            title: me.contains(x.from)
                ? 'You paid $friendName'
                : '$friendName paid you',
            subtitle:
                'Settle-up, ${x.method == SettleMethod.upi ? 'UPI' : 'cash'}'
                ' · ${shortDate(x.date)}',
            amount: x.amount.format(),
            color: AppColors.ink,
          ),
        ),
    ]..sort((a, z) => z.date.compareTo(a.date));

    if (rows.isEmpty) {
      return Text(
        'Nothing split just between you two yet.',
        style: mukta(16, FontWeight.w400, color: AppColors.mutedText),
      );
    }
    return Column(children: [for (final r in rows) r.row]);
  }
}

class _HistoryLine extends StatelessWidget {
  const _HistoryLine({
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.color,
  });

  final String title;
  final String subtitle;
  final String amount;
  final Color color;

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
          Text(amount, style: mukta(17, FontWeight.w700, color: color)),
        ],
      ),
    );
  }
}

class _WhiteButton extends StatelessWidget {
  const _WhiteButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onTap,
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.card,
        foregroundColor: AppColors.ink,
        minimumSize: const Size(48, 48),
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(14)),
        ),
        textStyle: mukta(16, FontWeight.w700),
      ),
      child: Text(label, textAlign: TextAlign.center),
    );
  }
}
