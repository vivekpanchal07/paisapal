import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/shared_providers.dart';
import '../../app/theme.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/form_parts.dart';
import '../../domain/shared.dart';
import '../../platform/launchers.dart';

/// Design 18. Without [groupId]: add a friend to split with one-to-one (a
/// direct group with them as a guest). With it: that friend's details and
/// friend code ("Code and details" on the friend page). Adding by email is
/// FindFriendScreen; this is for a name only, or a code.
class AddFriendScreen extends ConsumerStatefulWidget {
  const AddFriendScreen({super.key, this.groupId, this.name});

  final String? groupId;

  /// A name to start with ("Split just with Aarav").
  final String? name;

  @override
  ConsumerState<AddFriendScreen> createState() => _AddFriendScreenState();
}

class _AddFriendScreenState extends ConsumerState<AddFriendScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  String? _groupId;
  String? _code;
  bool _busy = false;
  bool _filled = false;
  bool _asked = false;

  @override
  void initState() {
    super.initState();
    _groupId = widget.groupId;
    _name.text = widget.name ?? '';
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  /// A friend code, only while the friend has not joined.
  Future<void> _makeCode(SharedGroup g) async {
    if (_asked || g.memberIds.length > 1) return;
    _asked = true;
    try {
      final code = await ref.read(sharedRepositoryProvider).createInvite(g.id);
      if (mounted) setState(() => _code = code);
    } catch (_) {
      // Already joined, or offline: no code to show.
    }
  }

  Future<void> _add() async {
    final name = _name.text.trim();
    if (name.isEmpty || _busy) return;
    setState(() => _busy = true);
    final user = ref.read(currentUserProvider).value;
    final me = await ref.read(profileRepositoryProvider).load();
    final email = _email.text.trim();
    final group = await ref
        .read(sharedRepositoryProvider)
        .createGroup(
          name: name,
          type: GroupType.direct,
          myName: me?.name ?? user?.displayName ?? 'Me',
          myUpiId: me?.upiId,
          guests: [NewPerson(name: name, email: email.isEmpty ? null : email)],
        );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _groupId = group.id;
    });
    await _makeCode(group);
  }

  Future<void> _save(SharedGroup g) async {
    final guestId = g.directGuestId;
    final name = _name.text.trim();
    if (guestId != null && name.isNotEmpty) {
      final email = _email.text.trim();
      // A request sent to a wrong email is taken back.
      final before = g.people.where((p) => p.id == guestId).firstOrNull;
      if (before?.email != null &&
          before!.email!.toLowerCase() != email.toLowerCase()) {
        await ref
            .read(friendRepositoryProvider)
            .withdrawRequest(g.id, before)
            .catchError((Object _) {});
      }
      await ref
          .read(sharedRepositoryProvider)
          .editGuest(
            g.id,
            guestId,
            name: name,
            email: email.isEmpty ? null : email,
          );
    }
    if (mounted) _done(g);
  }

  void _done(SharedGroup g) {
    // From sign-in itself: the user stream may not have loaded yet.
    final uid = ref.read(authRepositoryProvider).currentUser?.uid ?? '';
    context.go(groupHome(g, uid));
  }

  @override
  Widget build(BuildContext context) {
    final groupId = _groupId;
    final group = groupId == null
        ? null
        : ref.watch(groupProvider(groupId)).value;
    final editing = widget.groupId != null;
    final joined = group != null && group.memberIds.length > 1;

    if (group != null) {
      if (!_filled && editing) {
        _filled = true;
        final guest = group.guests[group.directGuestId];
        _name.text = guest?.name ?? group.name;
        _email.text = guest?.email ?? '';
      }
      if (!joined && _code == null) _makeCode(group);
    }

    final shownName = _name.text.trim().isEmpty ? 'them' : _name.text.trim();

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          BackHeader(
            title: editing ? 'Code and details' : 'Add a friend',
            onBack: () =>
                group != null && editing ? _done(group) : context.go('/split'),
          ),
          const SizedBox(height: 8),
          if (joined) ...[
            Text(
              '${group.titleFor(ref.watch(currentUserProvider).value?.uid ?? '')} '
              'is on PaisaPal and has joined. Their name comes from their own '
              'details.',
              style: mukta(17, FontWeight.w400),
            ),
            const SizedBox(height: 24),
            PrimaryButton(label: 'Done', onPressed: () => _done(group)),
          ] else ...[
            Text(
              'Split with one person, without making a group. Only the two of '
              'you see what you add here.',
              style: mukta(17, FontWeight.w400),
            ),
            const SizedBox(height: 18),
            LabelledField(
              label: 'Name',
              controller: _name,
              hint: 'Aarav',
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 18),
            LabelledField(
              label: 'Their email',
              optional: true,
              controller: _email,
              hint: 'aarav@gmail.com',
              keyboardType: TextInputType.emailAddress,
            ),
            const SizedBox(height: 18),
            AppCard(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Icon(Icons.link, color: AppColors.indigo, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ListenableBuilder(
                      listenable: _name,
                      builder: (context, _) => Text(
                        'Not on PaisaPal? You can still split with $shownName '
                        'by name. When $shownName signs in with this Google '
                        'email, they get your request and your bills with '
                        'them carry over.',
                        style: mukta(16, FontWeight.w400),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            AppCard(
              color: AppColors.pal,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Already on PaisaPal?',
                    style: mukta(17, FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  if (_code case final code?) ...[
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      children: [
                        Text('Friend code', style: mukta(15, FontWeight.w400)),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: SelectableText(
                            code,
                            style: baloo(30, 800).copyWith(letterSpacing: 3),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Works for 7 days and for one person only. Send it to '
                      '$shownName, who opens Split, taps "I have a code from '
                      'a friend" and types it.',
                      style: mukta(14, FontWeight.w400),
                    ),
                    const SizedBox(height: 10),
                    FilledButton(
                      onPressed: () => ref
                          .read(launchersProvider)
                          .whatsApp(friendCodeText(code: code)),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.card,
                        foregroundColor: AppColors.ink,
                        minimumSize: const Size(48, 52),
                        elevation: 0,
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.all(Radius.circular(16)),
                        ),
                        textStyle: mukta(17, FontWeight.w700),
                      ),
                      child: const Text('Send code on WhatsApp'),
                    ),
                  ] else
                    Text(
                      group == null
                          ? 'You get a code to share once you add them.'
                          : 'Making a code…',
                      style: mukta(15, FontWeight.w400),
                    ),
                  // Design 22: when the friend made the code instead.
                  const SizedBox(height: 12),
                  const Divider(height: 1, color: Color(0xFF8F89D9)),
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      ListenableBuilder(
                        listenable: _name,
                        builder: (context, _) => Text(
                          'Got a code from $shownName instead?',
                          style: mukta(16, FontWeight.w600),
                        ),
                      ),
                      FilledButton(
                        onPressed: () => context.go('/split/join'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.ink,
                          foregroundColor: AppColors.card,
                          minimumSize: const Size(48, 44),
                          elevation: 0,
                          shape: const RoundedRectangleBorder(
                            borderRadius: BorderRadius.all(Radius.circular(14)),
                          ),
                          textStyle: mukta(16, FontWeight.w700),
                        ),
                        child: const Text(
                          'Enter their code',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            if (group == null)
              ListenableBuilder(
                listenable: _name,
                builder: (context, _) => InkButton(
                  label: _busy
                      ? 'Adding…'
                      : _name.text.trim().isEmpty
                      ? 'Add friend'
                      : 'Add ${_name.text.trim()}',
                  onPressed: _busy || _name.text.trim().isEmpty ? null : _add,
                ),
              )
            else
              InkButton(
                label: editing ? 'Save' : 'Done',
                onPressed: () => editing ? _save(group) : _done(group),
              ),
          ],
        ],
      ),
    );
  }
}
