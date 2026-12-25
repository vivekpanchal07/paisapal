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
import '../../domain/budget_math.dart';
import '../../domain/reports.dart';

/// Design 33: one month by category, and the last six months.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  String? _month;

  @override
  Widget build(BuildContext context) {
    final thisMonth = monthKey(ref.watch(clockProvider)());
    final month = _month ?? thisMonth;
    final report = ref.watch(monthReportProvider(month)).value;
    final trend = ref.watch(trendProvider(month)).value ?? const [];
    final atLast = month == thisMonth;
    final year = month.substring(0, 4);

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          BackHeader(title: 'Reports', onBack: () => context.go('/budgets')),
          const SizedBox(height: 12),
          Row(
            children: [
              _ArrowButton(
                tooltip: 'Previous month',
                icon: Icons.chevron_left,
                onPressed: () =>
                    setState(() => _month = previousMonthKey(month)),
              ),
              Expanded(
                child: Text(
                  '${monthNameOfKey(month)} $year',
                  textAlign: TextAlign.center,
                  style: mukta(18, FontWeight.w700),
                ),
              ),
              _ArrowButton(
                tooltip: 'Next month',
                icon: Icons.chevron_right,
                onPressed: atLast
                    ? null
                    : () => setState(() => _month = nextMonthKey(month)),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _TotalCard(report: report),
          const SizedBox(height: 20),
          Text('By category', style: baloo(20, 700)),
          Text(
            'Tap one to see its payments.',
            style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
          ),
          const SizedBox(height: 8),
          if (report == null)
            const Center(child: CircularProgressIndicator())
          else if (report.lines.isEmpty)
            Text(
              'Nothing spent this month.',
              style: mukta(16, FontWeight.w400, color: AppColors.mutedText),
            )
          else
            AppCard(
              child: Column(
                children: [
                  for (final (i, line) in report.lines.indexed)
                    _CategoryBar(
                      line: line,
                      biggest: report.lines.first.spent,
                      first: i == 0,
                      onTap: () => context.go(
                        '/budgets/reports/$month/${line.categoryId ?? 'none'}',
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 20),
          Text('Last 6 months', style: baloo(20, 700)),
          Text(
            'Average ${averageMonth(trend).format()} a month.',
            style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
          ),
          const SizedBox(height: 8),
          _Trend(months: trend, selected: month),
          const SizedBox(height: 16),
          Text(
            'Only your share counts. Transfers, card bills and settle-ups are '
            'left out, and refunds take money off.',
            style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
          ),
        ],
      ),
    );
  }
}

class _TotalCard extends StatelessWidget {
  const _TotalCard({required this.report});

  final MonthReport? report;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final String compare;
    if (r == null || r.previousTotal == null || r.previousTotal!.isZero) {
      compare = 'Nothing to compare with the month before.';
    } else {
      final diff = r.total - r.previousTotal!;
      final before = monthNameOfKey(previousMonthKey(r.month)).substring(0, 3);
      compare = diff.isZero
          ? 'The same as $before'
          : diff.isNegative
          ? '${diff.abs().format()} less than $before'
          : '${diff.format()} more than $before';
    }
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.all(Radius.circular(24)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'You spent',
              style: mukta(16, FontWeight.w400, color: AppColors.mutedOnInk),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                (r?.total ?? Money.zero).format(),
                style: baloo(
                  48,
                  800,
                  color: AppColors.marigold,
                ).copyWith(height: 1, letterSpacing: -1),
              ),
            ),
            Text(
              compare,
              style: mukta(16, FontWeight.w400, color: AppColors.mutedOnInk),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryBar extends StatelessWidget {
  const _CategoryBar({
    required this.line,
    required this.biggest,
    required this.first,
    required this.onTap,
  });

  final ReportLine line;
  final Money biggest;
  final bool first;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fraction = biggest.isZero ? 0.0 : line.spent.paise / biggest.paise;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          border: first
              ? null
              : const Border(top: BorderSide(color: AppColors.line)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(line.name, style: mukta(16, FontWeight.w700)),
                ),
                Text(line.spent.format(), style: mukta(16, FontWeight.w700)),
                const SizedBox(width: 6),
                Text(
                  '${line.percent}%',
                  style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: const BorderRadius.all(Radius.circular(4)),
              child: LinearProgressIndicator(
                value: fraction.clamp(0, 1),
                minHeight: 8,
                color: AppColors.indigo,
                backgroundColor: AppColors.soft,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Six bars, the chosen month in Marigold.
class _Trend extends StatelessWidget {
  const _Trend({required this.months, required this.selected});

  final List<MonthTotal> months;
  final String selected;

  @override
  Widget build(BuildContext context) {
    final most = months.fold(
      0,
      (m, t) => t.total.paise > m ? t.total.paise : m,
    );
    return AppCard(
      child: SizedBox(
        height: 160,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final t in months)
              Expanded(
                child: Semantics(
                  label: '${monthNameOfKey(t.month)}: ${t.total.format()}',
                  excludeSemantics: true,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _short(t.total),
                          style: mukta(11, FontWeight.w700),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        width: 30,
                        height: most == 0
                            ? 2
                            : (t.total.paise / most * 100).clamp(2, 100),
                        decoration: BoxDecoration(
                          color: t.month == selected
                              ? AppColors.marigold
                              : AppColors.pal,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(8),
                            bottom: Radius.circular(3),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        monthNameOfKey(t.month).substring(0, 3),
                        style: mukta(
                          13,
                          FontWeight.w600,
                          color: AppColors.mutedText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// "₹21.4k", or the plain amount below a thousand.
String _short(Money m) {
  final rupees = m.paise ~/ 100;
  if (rupees < 1000) return m.format();
  final k = rupees / 1000;
  return '₹${k.toStringAsFixed(k >= 100 ? 0 : 1)}k';
}

class _ArrowButton extends StatelessWidget {
  const _ArrowButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: 28),
      style: IconButton.styleFrom(
        backgroundColor: AppColors.card,
        foregroundColor: AppColors.ink,
        disabledBackgroundColor: AppColors.card.withValues(alpha: 0.4),
        disabledForegroundColor: AppColors.ink.withValues(alpha: 0.4),
        fixedSize: const Size(48, 48),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(14)),
        ),
      ),
    );
  }
}
