import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/form_parts.dart';

/// Design 34: one category's payments in one month. [categoryId] null is
/// spending without a category.
class ReportCategoryScreen extends ConsumerWidget {
  const ReportCategoryScreen({
    super.key,
    required this.month,
    required this.categoryId,
  });

  final String month;
  final String? categoryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final report = ref.watch(monthReportProvider(month)).value;
    final payments =
        ref
            .watch(
              reportPaymentsProvider((month: month, categoryId: categoryId)),
            )
            .value ??
        const [];
    final line = report?.lines
        .where((l) => l.categoryId == categoryId)
        .firstOrNull;
    final name = line?.name ?? (categoryId == null ? 'No category' : '');
    final total = payments.fold(Money.zero, (s, t) => s + t.myShare);

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          BackHeader(
            title: '$name · ${monthNameOfKey(month)} ${month.substring(0, 4)}',
            onBack: () => context.go('/budgets/reports'),
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              total.format(),
              style: baloo(48, 800).copyWith(height: 1, letterSpacing: -1),
            ),
          ),
          Text(
            '${payments.length} ${payments.length == 1 ? 'payment' : 'payments'}'
            '${line == null ? '' : ' · ${line.percent}% of the month'}',
            style: mukta(17, FontWeight.w400),
          ),
          const SizedBox(height: 16),
          if (payments.isEmpty)
            Text(
              'No payments here.',
              style: mukta(16, FontWeight.w400, color: AppColors.mutedText),
            )
          else
            AppCard(
              child: Column(
                children: [
                  for (final (i, tx) in payments.indexed)
                    InkWell(
                      onTap: () => context.push('/payment/${tx.id}'),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 60),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          border: i == 0
                              ? null
                              : const Border(
                                  top: BorderSide(color: AppColors.line),
                                ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    tx.title,
                                    style: mukta(16, FontWeight.w600),
                                  ),
                                  Text(
                                    [
                                      shortDate(tx.occurredAt),
                                      if (tx.isShared)
                                        'your share of ${tx.amount.format()}',
                                      if (tx.isRefund) 'refund',
                                    ].join(' · '),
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
                              tx.myShare.isNegative
                                  ? '+${tx.myShare.abs().format()}'
                                  : tx.myShare.format(),
                              style: mukta(16, FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          Text(
            'Tap a payment to change its category.',
            style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
          ),
        ],
      ),
    );
  }
}
