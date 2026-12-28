import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/form_parts.dart';
import '../../domain/models.dart';
import 'account_sheet.dart';

/// Design 42: add, rename and archive accounts. Opened from Settings.
class AccountsScreen extends ConsumerWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(accountsProvider).value ?? const <Account>[];
    final active = [
      for (final a in all)
        if (!a.archived) a,
    ];
    final archived = [
      for (final a in all)
        if (a.archived) a,
    ];

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          children: [
            BackHeader(title: 'Accounts', onBack: () => context.pop()),
            const SizedBox(height: 8),
            Text(
              'Banks and cards also appear by themselves from your bank SMS.',
              style: mukta(17, FontWeight.w400),
            ),
            const SizedBox(height: 16),
            AppCard(
              child: Column(
                children: [
                  for (final (i, a) in active.indexed)
                    _Row(
                      name: a.name,
                      note: accountKind(a),
                      first: i == 0,
                      action: 'Edit',
                      onTap: () => showAccountSheet(context, account: a),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => showAccountSheet(context),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.ink,
                minimumSize: const Size(48, 52),
                side: const BorderSide(color: Color(0xFF8F89D9), width: 2),
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(Radius.circular(16)),
                ),
                textStyle: mukta(17, FontWeight.w700),
              ),
              child: const Text('+ Add account'),
            ),
            if (archived.isNotEmpty) ...[
              const SizedBox(height: 24),
              Text('Archived', style: baloo(20, 700)),
              const SizedBox(height: 4),
              for (final a in archived)
                _Row(
                  name: a.name,
                  note: 'Not offered for new payments. Old payments keep it.',
                  first: false,
                  action: 'Bring back',
                  onTap: () => ref
                      .read(accountRepositoryProvider)
                      .setArchived(a.id, false),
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
    required this.note,
    required this.first,
    required this.action,
    required this.onTap,
  });

  final String name;
  final String note;
  final bool first;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 62),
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
