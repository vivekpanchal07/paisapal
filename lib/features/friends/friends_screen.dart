import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/shared_providers.dart';
import '../../app/theme.dart';
import '../../core/money.dart';
import '../../core/widgets/buttons.dart';
import '../../domain/shared_repositories.dart';
import 'friend_screen.dart';
import 'sign_in_screen.dart';

/// The Split tab: design 5, friends and groups. Signed out, it is the
/// sign-in screen (design 7).
class FriendsScreen extends ConsumerWidget {
  const FriendsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    return switch (user) {
      AsyncData(value: null) => const SignInScreen(),
      AsyncData() => const _Friends(),
      AsyncError() => const SignInScreen(),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }
}

class _Friends extends ConsumerWidget {
  const _Friends();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = ref.watch(friendsOverviewProvider);
    // One-to-one splits show as friends, not groups. Archived ones are left
    // out (design 27).
    final groups = [
      for (final s in overview.value?.groups ?? const <GroupSummary>[])
        if (!s.group.isDirect) s,
    ];
    final friends = overview.value?.friends ?? const <FriendBalance>[];
    final archivedCount = overview.value?.archived.length ?? 0;

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _Header(overview: overview.value),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _Requests(),
              // Design 21: easy to find for anyone sent a code.
              const _CodeBar(),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(child: Text('Friends', style: baloo(20, 700))),
                  _Link(
                    label: 'Add friend',
                    onTap: () => context.go('/split/add-friend'),
                  ),
                ],
              ),
              if (friends.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'No friends yet. Add one to split one-to-one, without a '
                    'group.',
                    style: mukta(
                      16,
                      FontWeight.w400,
                      color: AppColors.mutedText,
                    ),
                  ),
                )
              else
                AppCard(
                  child: Column(
                    children: [
                      for (final (i, f) in friends.indexed)
                        _FriendRow(friend: f, first: i == 0),
                    ],
                  ),
                ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(child: Text('Groups', style: baloo(20, 700))),
                  _Link(
                    label: 'New group',
                    onTap: () => context.go('/split/new-group'),
                  ),
                ],
              ),
              if (groups.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'No groups yet. Make one for a trip, a flat or lunch with '
                    'friends, and invite them with a code.',
                    style: mukta(
                      16,
                      FontWeight.w400,
                      color: AppColors.mutedText,
                    ),
                  ),
                ),
              for (final s in groups) _GroupRow(summary: s),
              if (archivedCount > 0) ...[
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: _Link(
                    label: 'Archived ($archivedCount)',
                    onTap: () => context.go('/split/archived'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.overview});

  final FriendsOverview? overview;

  @override
  Widget build(BuildContext context) {
    final o = overview;
    final overall = o?.overall ?? Money.zero;
    final owe = overall.isNegative;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.pal,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                owe ? 'Overall, you owe' : 'Overall, you get back',
                style: mukta(17, FontWeight.w600),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  overall.abs().format(),
                  style: baloo(64, 800).copyWith(height: 1, letterSpacing: -2),
                ),
              ),
              Text(
                '${(o?.comingIn ?? Money.zero).format()} coming in, '
                '${(o?.toPay ?? Money.zero).format()} to pay',
                style: mukta(16, FontWeight.w400),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Design 39: people who added me, waiting for Accept or Not now.
class _Requests extends ConsumerStatefulWidget {
  const _Requests();

  @override
  ConsumerState<_Requests> createState() => _RequestsState();
}

class _RequestsState extends ConsumerState<_Requests> {
  /// The group whose request is being answered.
  String? _busy;

  Future<void> _answer(FriendRequest r, {required bool accept}) async {
    setState(() => _busy = r.groupId);
    try {
      final friends = ref.read(friendRepositoryProvider);
      await (accept ? friends.accept(r) : friends.dismiss(r));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('That did not work. Try again in a moment.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final r in ref.watch(openRequestsProvider)) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  r.isDirect
                      ? '${r.fromName} added you as a friend'
                      : '${r.fromName} added you to ${r.groupName}',
                  style: mukta(17, FontWeight.w700),
                ),
                Text(
                  '${r.fromEmail}'
                  '${switch (r.bills) {
                    0 => '.',
                    1 => ' · 1 bill waiting.',
                    final n => ' · $n bills waiting.',
                  }}'
                  ' Accept only if you know them.',
                  style: mukta(15, FontWeight.w400, color: AppColors.mutedText),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _RequestButton(
                        label: 'Not now',
                        background: AppColors.soft,
                        foreground: AppColors.ink,
                        onPressed: _busy != null
                            ? null
                            : () => _answer(r, accept: false),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _RequestButton(
                        label: 'Accept',
                        background: AppColors.ink,
                        foreground: AppColors.card,
                        onPressed: _busy != null
                            ? null
                            : () => _answer(r, accept: true),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
        ],
      ],
    );
  }
}

class _RequestButton extends StatelessWidget {
  const _RequestButton({
    required this.label,
    required this.background,
    required this.foreground,
    required this.onPressed,
  });

  final String label;
  final Color background;
  final Color foreground;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      backgroundColor: background,
      foregroundColor: foreground,
      minimumSize: const Size(48, 48),
      elevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
      ),
      textStyle: mukta(16, FontWeight.w700),
    ),
    child: Text(label),
  );
}

class _FriendRow extends ConsumerWidget {
  const _FriendRow({required this.friend, required this.first});

  final FriendBalance friend;
  final bool first;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = friend.balance;
    final owesMe = b.paise > 0;
    final amount = b.abs().format();
    final settle = '/split/group/${friend.groupId}/settle/${friend.personId}';

    final (String label, Color bg, VoidCallback onTap)? action = b.isZero
        ? null
        : owesMe
        ? friend.isGuest
              // Someone not on PaisaPal: record what they give you.
              ? ('Record', AppColors.soft, () => context.go(settle))
              : (
                  'Remind',
                  AppColors.soft,
                  () => remindFriend(context, ref, friend),
                )
        : ('Pay by UPI', AppColors.marigold, () => context.go(settle));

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
            child: InkWell(
              onTap: () => context.go('/split/friend/${friend.key}'),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(friend.name, style: mukta(17, FontWeight.w700)),
                    Text(
                      b.isZero
                          ? friend.isGuest
                                ? '${guestNote(found: friend.uid != null)} · even'
                                : 'all even'
                          : owesMe
                          ? 'owes you $amount'
                          : 'you owe $amount',
                      style: mukta(
                        15,
                        FontWeight.w600,
                        color: b.isZero
                            ? AppColors.mutedText
                            : owesMe
                            ? AppColors.indigo
                            : AppColors.rust,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (action case (final label, final bg, final onTap)) ...[
            const SizedBox(width: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 108, minHeight: 44),
              child: FilledButton(
                onPressed: onTap,
                style: FilledButton.styleFrom(
                  backgroundColor: bg,
                  foregroundColor: AppColors.ink,
                  elevation: 0,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(Radius.circular(14)),
                  ),
                  textStyle: mukta(16, FontWeight.w700),
                ),
                child: Text(label),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _GroupRow extends StatelessWidget {
  const _GroupRow({required this.summary});

  final GroupSummary summary;

  @override
  Widget build(BuildContext context) {
    final b = summary.myBalance;
    final people = summary.group.people.length;
    return InkWell(
      onTap: () => context.go('/split/group/${summary.group.id}'),
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.line)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(summary.group.name, style: mukta(17, FontWeight.w600)),
                  Text(
                    '$people ${people == 1 ? 'person' : 'people'}, '
                    '${summary.expenseCount} '
                    '${summary.expenseCount == 1 ? 'expense' : 'expenses'}',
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
              b.isZero
                  ? 'even'
                  : b.isNegative
                  ? 'pay ${b.abs().format()}'
                  : 'get ${b.format()}',
              style: mukta(
                16,
                FontWeight.w700,
                color: b.isZero
                    ? AppColors.mutedText
                    : b.isNegative
                    ? AppColors.rust
                    : AppColors.indigo,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Got a code from a friend?  Enter code": a white bar to the code box.
class _CodeBar extends StatelessWidget {
  const _CodeBar();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      borderRadius: const BorderRadius.all(Radius.circular(18)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.go('/split/join'),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                const Icon(
                  Icons.keyboard_outlined,
                  color: AppColors.indigo,
                  size: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Got a code from a friend?',
                    style: mukta(17, FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Enter code',
                  style: mukta(16, FontWeight.w700, color: AppColors.indigo),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Link extends StatelessWidget {
  const _Link({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: AppColors.indigo,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        textStyle: mukta(16, FontWeight.w600),
      ),
      child: Text(label),
    );
  }
}
