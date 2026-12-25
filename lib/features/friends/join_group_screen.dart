import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/shared_providers.dart';
import '../../app/theme.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/form_parts.dart';
import '../../domain/shared.dart';
import '../../domain/shared_repositories.dart';

/// Design 11: join with a friend's code, then "Is this you?" when the group
/// has someone added with my email.
class JoinGroupScreen extends ConsumerStatefulWidget {
  const JoinGroupScreen({super.key});

  @override
  ConsumerState<JoinGroupScreen> createState() => _JoinGroupScreenState();
}

class _JoinGroupScreenState extends ConsumerState<JoinGroupScreen> {
  final _code = TextEditingController();
  InvitePreview? _invite;
  SharedGroup? _joined;
  List<Person> _matches = const [];
  bool _busy = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _code.addListener(_onCode);
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _onCode() async {
    final code = _code.text.trim().toUpperCase();
    if (code.length != 6) {
      if (_invite != null || _message != null) {
        setState(() {
          _invite = null;
          _message = null;
        });
      }
      return;
    }
    final invite = await ref.read(sharedRepositoryProvider).lookUpInvite(code);
    if (!mounted || _code.text.trim().toUpperCase() != code) return;
    setState(() {
      _invite = invite;
      _message = invite == null
          ? 'No group or friend has this code, or it has run out. Ask for a '
                'new one.'
          : null;
    });
  }

  Future<void> _join() async {
    final invite = _invite;
    if (invite == null || _busy) return;
    setState(() => _busy = true);
    try {
      final groups = ref.read(groupsProvider).value ?? const [];
      final group = groups.any((g) => g.id == invite.groupId)
          ? groups.firstWhere((g) => g.id == invite.groupId)
          : await ref.read(sharedRepositoryProvider).join(invite);
      final user = ref.read(authRepositoryProvider).currentUser;
      // A friend code already made me the friend. Otherwise only a verified
      // email can take over someone added by name.
      final matches = !group.isDirect && user != null && user.emailVerified
          ? group.guestsMatching(user.email)
          : const <Person>[];
      if (!mounted) return;
      if (matches.isEmpty) {
        context.go(groupHome(group, user?.uid ?? ''));
        return;
      }
      setState(() {
        _joined = group;
        _matches = matches;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'Could not join. Try again in a moment.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _claim(Person guest) async {
    final group = _joined!;
    setState(() => _busy = true);
    await ref.read(sharedRepositoryProvider).claimGuest(group.id, guest.id);
    if (mounted) context.go('/split/group/${group.id}');
  }

  @override
  Widget build(BuildContext context) {
    final email = ref.watch(currentUserProvider).value?.email ?? '';
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          BackHeader(title: 'Join a group', onBack: () => context.go('/split')),
          const SizedBox(height: 12),
          if (_joined == null) ...[
            LabelledField(
              label: 'Code from your friend',
              controller: _code,
              big: true,
              textCapitalization: TextCapitalization.characters,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
                LengthLimitingTextInputFormatter(6),
              ],
              help: 'The 6-letter code in the WhatsApp message.',
            ),
            if (_message case final m?) ...[
              const SizedBox(height: 8),
              Text(m, style: mukta(15, FontWeight.w600, color: AppColors.rust)),
            ],
            if (_invite case final invite?) ...[
              const SizedBox(height: 18),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      invite.isDirect ? invite.createdByName : invite.groupName,
                      style: baloo(22, 700),
                    ),
                    Text(
                      invite.isDirect
                          ? 'wants to split bills with you, just the two of you'
                          : 'Made by ${invite.createdByName}',
                      style: mukta(
                        16,
                        FontWeight.w400,
                        color: AppColors.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              PrimaryButton(
                label: _busy
                    ? 'Joining…'
                    : invite.isDirect
                    ? 'Split with ${invite.createdByName}'
                    : 'Join ${invite.groupName}',
                onPressed: _busy ? null : _join,
              ),
            ],
          ] else
            for (final guest in _matches) ...[
              AppCard(
                color: AppColors.pal,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Is this you?', style: mukta(18, FontWeight.w700)),
                    const SizedBox(height: 6),
                    Text.rich(
                      TextSpan(
                        style: mukta(16, FontWeight.w400),
                        children: [
                          const TextSpan(text: 'Someone added '),
                          TextSpan(
                            text: guest.name,
                            style: mukta(16, FontWeight.w700),
                          ),
                          TextSpan(
                            text:
                                ' to ${_joined!.name} with your email, '
                                '$email.',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      "If it is you, ${guest.name}'s shares and payments "
                      'become yours, and you can sort them into your own '
                      'categories.',
                      style: mukta(14, FontWeight.w400),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: InkButton(
                            label: "Yes, I'm ${guest.name}",
                            onPressed: _busy ? null : () => _claim(guest),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _WhiteButton(
                            label: 'No, join as me',
                            onPressed: () =>
                                context.go('/split/group/${_joined!.id}'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
        ],
      ),
    );
  }
}

class _WhiteButton extends StatelessWidget {
  const _WhiteButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.card,
        foregroundColor: AppColors.ink,
        minimumSize: const Size(48, 56),
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
        textStyle: mukta(16, FontWeight.w700),
      ),
      child: Text(label, textAlign: TextAlign.center),
    );
  }
}
