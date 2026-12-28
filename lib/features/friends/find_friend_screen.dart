import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/shared_providers.dart';
import '../../app/theme.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/form_parts.dart';
import '../../domain/shared.dart';
import 'archive.dart';
import 'find_friend.dart';

/// Designs 37 and 38: add a friend by their Google email. Found: they get a
/// request. Not found: add them by name, linked to the email.
class FindFriendScreen extends ConsumerStatefulWidget {
  const FindFriendScreen({super.key});

  @override
  ConsumerState<FindFriendScreen> createState() => _FindFriendScreenState();
}

class _FindFriendScreenState extends ConsumerState<FindFriendScreen>
    with FindByEmail {
  bool _adding = false;

  Future<void> _add(NewPerson person) async {
    if (_adding) return;
    setState(() => _adding = true);
    try {
      final group = await _existing(person) ?? await _create(person);
      if (!mounted) return;
      final uid = ref.read(authRepositoryProvider).currentUser?.uid ?? '';
      context.go(groupHome(group, uid));
    } catch (_) {
      if (mounted) {
        setState(() {
          _adding = false;
          findProblem =
              'Could not add them. Check the internet connection and try '
              'again.';
        });
      }
    }
  }

  /// The split we already have, or the one they already asked me to join:
  /// never a second one with the same friend.
  Future<SharedGroup?> _existing(NewPerson person) async {
    final email = person.email?.toLowerCase();
    for (final r in ref.read(openRequestsProvider)) {
      if (r.isDirect && r.fromEmail.toLowerCase() == email) {
        return ref.read(friendRepositoryProvider).accept(r);
      }
    }
    final uid = ref.read(authRepositoryProvider).currentUser?.uid ?? '';
    for (final g in ref.read(groupsProvider).value ?? const <SharedGroup>[]) {
      final other = g.isDirect ? g.otherThan(uid) : null;
      if (other == null) continue;
      final otherUid = other.isGuest ? other.uid : other.id;
      final same =
          (person.uid != null && otherUid == person.uid) ||
          // Also a friend who joined after being added with this email.
          g.guests.values.any((x) => x.email?.toLowerCase() == email);
      if (!same) continue;
      final hidden =
          ref.read(friendsOverviewProvider).value?.isArchived(g.id) ?? false;
      if (hidden) await setArchived(ref, g.id, false);
      return g;
    }
    return null;
  }

  Future<SharedGroup> _create(NewPerson person) async {
    final user = ref.read(currentUserProvider).value;
    final me = await ref.read(profileRepositoryProvider).load();
    return ref
        .read(sharedRepositoryProvider)
        .createGroup(
          name: person.name,
          type: GroupType.direct,
          myName: me?.name ?? user?.displayName ?? 'Me',
          myUpiId: me?.upiId,
          guests: [person],
        );
  }

  @override
  Widget build(BuildContext context) {
    // Kept loaded, so a friend I already have is noticed.
    ref.watch(groupsProvider);
    ref.watch(openRequestsProvider);
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          BackHeader(title: 'Add a friend', onBack: () => context.go('/split')),
          const SizedBox(height: 8),
          Text(
            'Split with one person, without making a group. Only the two of '
            'you see what you add here.',
            style: mukta(17, FontWeight.w400),
          ),
          const SizedBox(height: 16),
          ...findFields(label: 'Their Google email', hint: 'aarav@gmail.com'),
          if (found case final f?) ...[
            const SizedBox(height: 16),
            AppCard(
              color: AppColors.pal,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Found on PaisaPal', style: mukta(15, FontWeight.w400)),
                  const SizedBox(height: 6),
                  Text(f.name, style: baloo(24, 700).copyWith(height: 1.1)),
                  const SizedBox(height: 6),
                  Text(
                    'They get a request in the app. You can add bills now; '
                    '${_first(f.name)} sees them after accepting.',
                    style: mukta(15, FontWeight.w400),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            InkButton(
              label: _adding ? 'Adding…' : 'Add ${_first(f.name)}',
              onPressed: _adding
                  ? null
                  : () => _add(
                      NewPerson(name: f.name, email: f.email, uid: f.uid),
                    ),
            ),
          ],
          if (notFound case final email?) ...[
            const SizedBox(height: 16),
            notFoundCard(),
            const SizedBox(height: 24),
            ListenableBuilder(
              listenable: newName,
              builder: (context, _) {
                final name = newName.text.trim();
                return InkButton(
                  label: _adding
                      ? 'Adding…'
                      : 'Add ${name.isEmpty ? 'them' : name} without an '
                            'account',
                  onPressed: _adding || name.isEmpty
                      ? null
                      : () => _add(NewPerson(name: name, email: email)),
                );
              },
            ),
          ],
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => context.go('/split/add-friend?name='),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.indigo,
              minimumSize: const Size(48, 48),
              textStyle: mukta(16, FontWeight.w600),
            ),
            child: Text(
              notFound != null
                  ? 'No email? Add by name only'
                  : 'Use a friend code instead',
            ),
          ),
        ],
      ),
    );
  }
}

String _first(String name) => name.trim().split(RegExp(r'\s+')).first;
