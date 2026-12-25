import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/form_parts.dart';
import '../../domain/models.dart';
import 'category_sheet.dart';

final _allCategoriesProvider = StreamProvider<List<Category>>(
  (ref) => ref.watch(categoryRepositoryProvider).watchAll(),
);

/// Design 31: add, rename and archive categories. Opened from Settings.
class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(_allCategoriesProvider).value ?? const <Category>[];
    final active = [
      for (final c in all)
        if (!c.archived) c,
    ];
    final archived = [
      for (final c in all)
        if (c.archived) c,
    ];

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          children: [
            BackHeader(title: 'Categories', onBack: () => context.pop()),
            const SizedBox(height: 8),
            Text(
              'These show when you sort a payment. Set their limits in '
              'Budgets › Edit.',
              style: mukta(17, FontWeight.w400),
            ),
            const SizedBox(height: 16),
            AppCard(
              child: Column(
                children: [
                  for (final (i, c) in active.indexed)
                    _Row(
                      name: c.name,
                      first: i == 0,
                      action: 'Edit',
                      onTap: () => showCategorySheet(context, category: c),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => showCategorySheet(context),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.ink,
                minimumSize: const Size(48, 52),
                side: const BorderSide(color: Color(0xFF8F89D9), width: 2),
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(Radius.circular(16)),
                ),
                textStyle: mukta(17, FontWeight.w700),
              ),
              child: const Text('+ New category'),
            ),
            if (archived.isNotEmpty) ...[
              const SizedBox(height: 24),
              Text('Archived', style: baloo(20, 700)),
              const SizedBox(height: 4),
              for (final c in archived)
                _Row(
                  name: c.name,
                  note: 'Not shown when sorting. Old payments keep it.',
                  first: false,
                  action: 'Bring back',
                  onTap: () => ref
                      .read(categoryRepositoryProvider)
                      .setArchived(c.id, false),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.name,
    required this.first,
    required this.action,
    required this.onTap,
    this.note,
  });

  final String name;
  final String? note;
  final bool first;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: const EdgeInsets.symmetric(vertical: 6),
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
                if (note case final n?)
                  Text(
                    n,
                    style: mukta(
                      14,
                      FontWeight.w400,
                      color: AppColors.mutedText,
                    ),
                  ),
              ],
            ),
          ),
          TextButton(
            onPressed: onTap,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.indigo,
              minimumSize: const Size(48, 44),
              textStyle: mukta(16, FontWeight.w600),
            ),
            child: Text(action),
          ),
        ],
      ),
    );
  }
}
