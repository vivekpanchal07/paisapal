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
import 'add_people_sheet.dart';

/// Designs 9 and 40. Without [groupId]: make a new group. With it: that group's
/// people and invite code ("Invite and people" on the group page).
class NewGroupScreen extends ConsumerStatefulWidget {
  const NewGroupScreen({super.key, this.groupId});

  final String? groupId;

  @override
  ConsumerState<NewGroupScreen> createState() => _NewGroupScreenState();
}

class _NewGroupScreenState extends ConsumerState<NewGroupScreen> {
  final _name = TextEditingController();
  final _pending = <NewPerson>[];
  String? _code;
  bool _busy = false;
  bool _named = false;

  bool get _editing => widget.groupId != null;

  @override
  void initState() {
    super.initState();
    if (_editing) _makeCode();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _makeCode() async {
    final code = await ref
        .read(sharedRepositoryProvider)
        .createInvite(widget.groupId!);
    if (mounted) setState(() => _code = code);
  }

  Future<void> _addPeople(List<Person> people) async {
    final added = await showAddPeopleSheet(
      context,
      already: [
        for (final p in people)
          NewPerson(
            name: p.name,
            email: p.email,
            uid: p.isGuest ? p.uid : p.id,
          ),
        ..._pending,
      ],
    );
    if (added == null || added.isEmpty || !mounted) return;
    if (!_editing) {
      setState(() => _pending.addAll(added));
      return;
    }
    for (final person in added) {
      await addToGroup(ref, widget.groupId!, person);
    }
  }

  Future<void> _create() async {
    if (_name.text.trim().isEmpty || _busy) return;
    setState(() => _busy = true);
    final user = ref.read(currentUserProvider).value;
    final me = await ref.read(profileRepositoryProvider).load();
    final group = await ref
        .read(sharedRepositoryProvider)
        .createGroup(
          name: _name.text,
          type: GroupType.group,
          myName: me?.name ?? user?.displayName ?? 'Me',
          myUpiId: me?.upiId,
          guests: _pending,
        );
    if (!mounted) return;
    // Its people screen makes the invite code to share.
    context.go('/split/group/${group.id}/people');
  }

  Future<void> _invite(String groupName) async {
    final code = _code;
    if (code == null) return;
    await ref
        .read(launchersProvider)
        .whatsApp(inviteText(groupName: groupName, code: code));
  }

  @override
  Widget build(BuildContext context) {
    final group = _editing
        ? ref.watch(groupProvider(widget.groupId!)).value
        : null;
    if (group != null && !_named) {
      _named = true;
      _name.text = group.name;
    }

    final people = group?.people ?? const <Person>[];
    final uid = ref.watch(currentUserProvider).value?.uid;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          BackHeader(
            title: _editing ? 'People and invite' : 'New group',
            onBack: () => _editing
                ? context.go('/split/group/${widget.groupId}')
                : context.go('/split'),
          ),
          const SizedBox(height: 12),
          LabelledField(
            label: 'Group name',
            controller: _name,
            hint: 'Goa trip',
            textCapitalization: TextCapitalization.sentences,
          ),
          if (_editing)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => ref
                    .read(sharedRepositoryProvider)
                    .renameGroup(widget.groupId!, _name.text),
                child: const Text('Save name'),
              ),
            ),
          const SizedBox(height: 18),
          Text('People', style: baloo(20, 700)),
          const SizedBox(height: 8),
          AppCard(
            child: Column(
              children: [
                if (!_editing) const _PersonRow(name: 'You', first: true),
                for (final (i, p) in people.indexed)
                  _PersonRow(
                    name: p.id == uid ? 'You' : p.name,
                    note: p.isGuest
                        ? _guestLine(guestNote(found: p.uid != null), p.email)
                        : (p.id == uid ? null : 'On PaisaPal'),
                    first: i == 0,
                  ),
                for (final p in _pending)
                  _PersonRow(
                    name: p.name,
                    // Their request goes out when the group is made.
                    note: p.uid != null
                        ? 'On PaisaPal'
                        : _guestLine(guestNote(found: false), p.email),
                  ),
              ],
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => _addPeople(people),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.indigo,
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                textStyle: mukta(16, FontWeight.w600),
              ),
              child: const Text('+ Add people'),
            ),
          ),
          const SizedBox(height: 10),
          AppCard(
            color: AppColors.pal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Invite friends who use PaisaPal',
                  style: mukta(17, FontWeight.w700),
                ),
                const SizedBox(height: 10),
                if (_code case final code?) ...[
                  // Wraps onto two lines under large text.
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    children: [
                      Text('Group code', style: mukta(15, FontWeight.w400)),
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
                    'Works for 7 days. Anyone with the code can join, so share '
                    'it only with the group.',
                    style: mukta(14, FontWeight.w400),
                  ),
                  const SizedBox(height: 10),
                  FilledButton(
                    onPressed: () => _invite(group?.name ?? _name.text),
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
                    child: const Text('Invite on WhatsApp'),
                  ),
                ] else
                  Text(
                    _editing
                        ? 'Making a code…'
                        : 'You get a code to share once the group is made.',
                    style: mukta(15, FontWeight.w400),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          if (_editing)
            PrimaryButton(
              label: 'Done',
              onPressed: () => context.go('/split/group/${widget.groupId}'),
            )
          else ...[
            ListenableBuilder(
              listenable: _name,
              builder: (context, _) => PrimaryButton(
                label: _busy ? 'Making the group…' : 'Create group',
                onPressed: _busy || _name.text.trim().isEmpty ? null : _create,
              ),
            ),
            TextButton(
              onPressed: () => context.go('/split/join'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.indigo,
                minimumSize: const Size(48, 48),
                textStyle: mukta(16, FontWeight.w600),
              ),
              child: const Text('I have a code from a friend'),
            ),
          ],
        ],
      ),
    );
  }
}

String _guestLine(String note, String? email) =>
    '$note · ${email == null ? 'no email' : _hide(email)}';

/// "d•••@gmail.com".
String _hide(String email) {
  final at = email.indexOf('@');
  if (at <= 1) return email;
  return '${email[0]}•••${email.substring(at)}';
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({required this.name, this.note, this.first = false});

  final String name;
  final String? note;
  final bool first;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: const EdgeInsets.symmetric(vertical: 8),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        border: first
            ? null
            : const Border(top: BorderSide(color: AppColors.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(name, style: mukta(17, FontWeight.w700)),
          if (note case final n?)
            Text(
              n,
              style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
            ),
        ],
      ),
    );
  }
}
