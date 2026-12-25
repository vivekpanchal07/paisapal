import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/shared_providers.dart';
import '../../app/theme.dart';
import '../../core/widgets/buttons.dart';

/// Archives or unarchives [groupId] for me only (docs/database.md).
Future<void> setArchived(WidgetRef ref, String groupId, bool archived) async {
  await ref
      .read(profileRepositoryProvider)
      .setArchived(groupId, archived ? DateTime.now().toUtc() : null);
  ref.invalidate(profileProvider);
}

/// Design 26: "Archive this group" under Add expense, asking first. Only
/// when I am even there, so nothing owed is hidden.
class ArchiveButton extends ConsumerWidget {
  const ArchiveButton({
    super.key,
    required this.groupId,
    required this.name,
    required this.what,
    required this.even,
  });

  final String groupId;
  final String name;

  /// "group" or "friend".
  final String what;
  final bool even;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return TextButton(
      onPressed: even ? () => _ask(context, ref) : null,
      style: TextButton.styleFrom(
        foregroundColor: AppColors.indigo,
        disabledForegroundColor: AppColors.mutedText,
        minimumSize: const Size(48, 48),
        textStyle: mukta(16, FontWeight.w600),
      ),
      child: Text(
        even ? 'Archive this $what' : 'Settle up first to archive',
        textAlign: TextAlign.center,
      ),
    );
  }

  Future<void> _ask(BuildContext context, WidgetRef ref) async {
    final yes = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Archive $name?', style: baloo(22, 700)),
              const SizedBox(height: 6),
              Text(
                what == 'group'
                    ? 'It moves out of your list, only for you. Others in the '
                          'group still see it. If anyone adds a new bill, it '
                          'comes back by itself.'
                    : 'Your one-to-one split moves out of your list, only for '
                          'you. If either of you adds a new bill, it comes '
                          'back by itself.',
                style: mukta(16, FontWeight.w400, color: AppColors.mutedText),
              ),
              const SizedBox(height: 14),
              InkButton(
                label: 'Archive',
                onPressed: () => Navigator.pop(context, true),
              ),
              const SizedBox(height: 10),
              QuietButton(
                label: 'Keep it',
                onPressed: () => Navigator.pop(context, false),
              ),
            ],
          ),
        ),
      ),
    );
    if (yes != true) return;
    await setArchived(ref, groupId, true);
    if (context.mounted) context.go('/split');
  }
}
