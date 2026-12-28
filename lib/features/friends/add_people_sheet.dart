import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/shared_providers.dart';
import '../../app/theme.dart';
import '../../core/widgets/buttons.dart';
import '../../domain/shared.dart';
import 'find_friend.dart';

/// Design 40: pick friends, or find someone new by email. Gives the people to
/// add, or null when closed. [already] are in the group and not offered.
Future<List<NewPerson>?> showAddPeopleSheet(
  BuildContext context, {
  required List<NewPerson> already,
}) => showModalBottomSheet<List<NewPerson>>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: AppColors.card,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
  ),
  builder: (context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: _AddPeopleSheet(already: already),
  ),
);

bool _same(NewPerson a, NewPerson b) =>
    (a.uid != null && a.uid == b.uid) ||
    (a.email != null && a.email!.toLowerCase() == b.email?.toLowerCase());

class _AddPeopleSheet extends ConsumerStatefulWidget {
  const _AddPeopleSheet({required this.already});

  final List<NewPerson> already;

  @override
  ConsumerState<_AddPeopleSheet> createState() => _AddPeopleSheetState();
}

class _AddPeopleSheetState extends ConsumerState<_AddPeopleSheet>
    with FindByEmail {
  /// Keys of the ticked friends.
  final _ticked = <String>{};

  /// Found by email or added by name in this sheet, all ticked at first.
  final _new = <NewPerson>[];
  final _unticked = <NewPerson>{};

  @override
  Future<void> find() async {
    await super.find();
    final f = found;
    if (!mounted || f == null) return;
    final person = NewPerson(name: f.name, email: f.email, uid: f.uid);
    setState(() {
      found = null;
      if (widget.already.any((p) => _same(p, person))) {
        findProblem = '${f.name} is already in the group.';
        return;
      }
      final friend = _friends()
          .where((x) => _same(x.person, person))
          .firstOrNull;
      if (friend != null) {
        _ticked.add(friend.key);
      } else if (!_new.any((p) => _same(p, person))) {
        _new.add(person);
      }
      email.clear();
    });
  }

  List<({String key, NewPerson person})> _friends() {
    final list = ref.read(friendsOverviewProvider).value?.friends;
    return [
      for (final f in list ?? const <FriendBalance>[])
        if (NewPerson(name: f.name, email: f.email, uid: f.uid)
            case final person)
          if (!widget.already.any((p) => _same(p, person)))
            (key: f.key, person: person),
    ];
  }

  Future<void> _byName() async {
    final person = await context.push<NewPerson>('/split/add-person');
    if (person != null && mounted) setState(() => _new.add(person));
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(friendsOverviewProvider);
    final friends = _friends();
    return ListenableBuilder(
      listenable: newName,
      builder: (context, _) {
        final typed = newName.text.trim();
        final chosen = [
          for (final f in friends)
            if (_ticked.contains(f.key)) f.person,
          for (final p in _new)
            if (!_unticked.contains(p)) p,
          if (notFound != null && typed.isNotEmpty)
            NewPerson(name: typed, email: notFound),
        ];
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Add people', style: baloo(22, 700)),
              const SizedBox(height: 12),
              if (friends.isNotEmpty || _new.isNotEmpty) ...[
                Text('Your friends', style: mukta(16, FontWeight.w600)),
                for (final (i, f) in friends.indexed)
                  _Row(
                    person: f.person,
                    first: i == 0,
                    ticked: _ticked.contains(f.key),
                    onTick: (on) => setState(
                      () => on ? _ticked.add(f.key) : _ticked.remove(f.key),
                    ),
                  ),
                for (final (i, p) in _new.indexed)
                  _Row(
                    person: p,
                    first: friends.isEmpty && i == 0,
                    ticked: !_unticked.contains(p),
                    onTick: (on) => setState(
                      () => on ? _unticked.remove(p) : _unticked.add(p),
                    ),
                  ),
                const Divider(height: 1, color: AppColors.line),
                const SizedBox(height: 12),
              ],
              ...findFields(
                label: 'Someone new: their Google email',
                hint: 'meera@gmail.com',
              ),
              if (notFound != null) ...[
                const SizedBox(height: 12),
                notFoundCard(),
              ],
              const SizedBox(height: 4),
              TextButton(
                onPressed: _byName,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.indigo,
                  minimumSize: const Size(48, 48),
                  textStyle: mukta(16, FontWeight.w600),
                ),
                child: const Text('No email? Add by name only'),
              ),
              const SizedBox(height: 4),
              InkButton(
                label: switch (chosen.length) {
                  0 => 'Add people',
                  1 => 'Add 1 person',
                  final n => 'Add $n people',
                },
                onPressed: chosen.isEmpty
                    ? null
                    : () => Navigator.of(context).pop(chosen),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.person,
    required this.first,
    required this.ticked,
    required this.onTick,
  });

  final NewPerson person;
  final bool first;
  final bool ticked;
  final ValueChanged<bool> onTick;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: first
          ? null
          : const Border(top: BorderSide(color: AppColors.line)),
    ),
    // Its own surface, so the tap ripple shows on the white sheet.
    child: Material(
      type: MaterialType.transparency,
      child: CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        value: ticked,
        activeColor: AppColors.ink,
        onChanged: (on) => onTick(on ?? false),
        title: Text(person.name, style: mukta(17, FontWeight.w700)),
        subtitle: Text(
          person.uid != null ? 'On PaisaPal' : guestNote(found: false),
          style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
        ),
      ),
    ),
  );
}
