import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/shared_providers.dart';
import '../../app/theme.dart';
import '../../core/dates.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/form_parts.dart';
import 'archive.dart';

/// Design 27: what I archived, with Unarchive.
class ArchivedScreen extends ConsumerWidget {
  const ArchivedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final archived =
        ref.watch(friendsOverviewProvider).value?.archived ?? const [];
    final when = ref.watch(profileProvider).value?.archived ?? const {};
    final friends = [
      for (final s in archived)
        if (s.group.isDirect) s,
    ];
    final groups = [
      for (final s in archived)
        if (!s.group.isDirect) s,
    ];

    Widget section(String title, List<GroupSummary> list) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: baloo(20, 700)),
        const SizedBox(height: 8),
        AppCard(
          child: Column(
            children: [
              for (final (i, s) in list.indexed)
                _Row(
                  name: s.group.titleFor(s.myId),
                  note: [
                    if (!s.group.isDirect) '${s.group.people.length} people',
                    'all even',
                    if (when[s.group.id] case final at?)
                      'archived ${shortDate(at)}',
                  ].join(' · '),
                  first: i == 0,
                  onUnarchive: () => setArchived(ref, s.group.id, false),
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),
      ],
    );

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          BackHeader(title: 'Archived', onBack: () => context.go('/split')),
          const SizedBox(height: 8),
          Text(
            'Hidden from your Split tab. Their history is kept, and they come '
            'back by themselves if someone adds a new bill.',
            style: mukta(17, FontWeight.w400),
          ),
          const SizedBox(height: 20),
          if (friends.isNotEmpty) section('Friends', friends),
          if (groups.isNotEmpty) section('Groups', groups),
          if (archived.isEmpty)
            Text(
              'Nothing archived.',
              style: mukta(16, FontWeight.w400, color: AppColors.mutedText),
            ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.name,
    required this.note,
    required this.first,
    required this.onUnarchive,
  });

  final String name;
  final String note;
  final bool first;
  final VoidCallback onUnarchive;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 68),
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
                Text(name, style: mukta(17, FontWeight.w700)),
                Text(
                  note,
                  style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          FilledButton(
            onPressed: onUnarchive,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.soft,
              foregroundColor: AppColors.ink,
              minimumSize: const Size(48, 44),
              elevation: 0,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(14)),
              ),
              textStyle: mukta(16, FontWeight.w700),
            ),
            child: const Text('Unarchive'),
          ),
        ],
      ),
    );
  }
}
