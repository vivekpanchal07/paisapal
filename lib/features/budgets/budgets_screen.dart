import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/colors.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/dates.dart';
import '../../core/widgets/buttons.dart';
import '../../domain/budget_math.dart';
import '../../domain/budgets.dart';

/// design/screens/4-budgets.png, plus the Accounts section agreed for step 4.
class BudgetsScreen extends ConsumerWidget {
  const BudgetsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final budget = ref.watch(monthBudgetProvider);
    final now = ref.watch(clockProvider)();
    final month = budget.value?.month ?? monthKey(now);

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${monthNameOfKey(month)} budget',
                  style: baloo(28, 700).copyWith(height: 1.1),
                ),
              ),
              // Design 32.
              TextButton.icon(
                onPressed: () => context.go('/budgets/reports'),
                icon: const Icon(
                  Icons.bar_chart_rounded,
                  size: 20,
                  color: AppColors.indigo,
                ),
                label: const Text('Reports'),
                style: TextButton.styleFrom(
                  backgroundColor: AppColors.card,
                  foregroundColor: AppColors.ink,
                  minimumSize: const Size(48, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(Radius.circular(14)),
                  ),
                  textStyle: mukta(16, FontWeight.w600),
                ),
              ),
              const SizedBox(width: 4),
              TextButton(
                onPressed: () => context.go('/budgets/edit'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.indigo,
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  textStyle: mukta(16, FontWeight.w600),
                ),
                child: const Text('Edit'),
              ),
            ],
          ),
          const SizedBox(height: 18),
          ...switch (budget) {
            AsyncValue(value: final b?) when b.isEmpty => [const _Empty()],
            AsyncValue(value: final b?) => _content(b, now),
            AsyncError() => [
              Text(
                'Could not read the budget.',
                style: mukta(16, FontWeight.w400),
              ),
            ],
            _ => [const Center(child: CircularProgressIndicator())],
          },
        ],
      ),
    );
  }

  List<Widget> _content(MonthBudget b, DateTime now) {
    final days = daysLeftIncludingToday(now);
    return [
      if (b.total case final total?) ...[
        _TotalCard(use: total.use, days: days),
        const SizedBox(height: 18),
      ],
      for (final line in b.categories) ...[
        _CategoryRow(line: line),
        const SizedBox(height: 17),
      ],
      for (final (i, c) in b.unlimited.indexed)
        _UnlimitedRow(item: c, first: i == 0),
      if (b.accounts.isNotEmpty) ...[
        const SizedBox(height: 24),
        Text('Accounts', style: baloo(22, 700)),
        Text(
          'Everything that left the account counts here: full bill amounts, '
          'transfers and card bills, sorted or not.',
          style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
        ),
        for (final a in b.accounts) ...[
          const SizedBox(height: 12),
          _AccountCard(line: a),
        ],
      ],
    ];
  }
}

class _TotalCard extends StatelessWidget {
  const _TotalCard({required this.use, required this.days});

  final BudgetUse use;
  final int days;

  @override
  Widget build(BuildContext context) {
    final over = use.spent > use.limit;
    final daysText = switch (days) {
      1 => 'Last day',
      _ => '$days days\nto go',
    };
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.marigold,
        borderRadius: BorderRadius.all(Radius.circular(24)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      (over ? use.spent - use.limit : use.left).format(),
                      style: baloo(
                        48,
                        800,
                      ).copyWith(height: 1, letterSpacing: -1),
                    ),
                  ),
                  Text(
                    over
                        ? 'over ${use.limit.format()}'
                        : 'left of ${use.limit.format()}',
                    style: mukta(16, FontWeight.w400),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              daysText,
              textAlign: TextAlign.right,
              style: mukta(16, FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

/// A bar with words: over in Rust, over 80% in Shared, otherwise Indigo.
class _CategoryRow extends StatelessWidget {
  const _CategoryRow({required this.line});

  final BudgetLine line;

  @override
  Widget build(BuildContext context) {
    final use = line.use;
    final (barColor, labelColor) = switch (use.state) {
      BudgetState.full => (AppColors.rust, AppColors.rust),
      BudgetState.nearLimit => (AppColors.shared, AppColors.rust),
      BudgetState.normal => (AppColors.indigo, AppColors.ink),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(child: Text(line.name, style: mukta(17, FontWeight.w700))),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                use.label,
                textAlign: TextAlign.right,
                style: mukta(15, FontWeight.w600, color: labelColor),
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 5, bottom: 4),
          child: _Bar(parts: [(use.fraction, barColor)]),
        ),
        Text(
          '${use.spent.format()} of ${use.limit.format()}',
          style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
        ),
      ],
    );
  }
}

class _UnlimitedRow extends StatelessWidget {
  const _UnlimitedRow({required this.item, required this.first});

  final UnlimitedCategory item;
  final bool first;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: first
            ? const Border(top: BorderSide(color: AppColors.line))
            : null,
      ),
      child: Row(
        children: [
          Text(item.name, style: mukta(17, FontWeight.w700)),
          const SizedBox(width: 12),
          // Wraps under large text rather than running off the screen.
          Expanded(
            child: Text(
              '${item.spent.format()} spent, no limit',
              textAlign: TextAlign.right,
              style: mukta(15, FontWeight.w400, color: AppColors.mutedText),
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.line});

  final AccountLine line;

  @override
  Widget build(BuildContext context) {
    final use = line.use;
    final low = use.onlyKeptAsideLeft;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(line.name, style: mukta(17, FontWeight.w700)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  use.label,
                  textAlign: TextAlign.right,
                  style: mukta(
                    15,
                    FontWeight.w600,
                    color: low ? AppColors.rust : AppColors.ink,
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 5, bottom: 4),
            child: _Bar(
              parts: [
                (use.usedFraction, low ? AppColors.rust : AppColors.indigo),
              ],
              end: (use.keepAsideFraction, AppColors.pal),
            ),
          ),
          Text(
            '${use.used.format()} used of ${use.spendable.format()}'
            '${use.keepAside.isZero ? '' : ' · ${use.keepAside.format()} kept aside'}',
            style: mukta(14, FontWeight.w400, color: AppColors.mutedText),
          ),
        ],
      ),
    );
  }
}

/// A 10 dp rounded bar on Line. [parts] fill from the left; [end] from the
/// right (the kept-aside part).
class _Bar extends StatelessWidget {
  const _Bar({required this.parts, this.end});

  final List<(double, Color)> parts;
  final (double, Color)? end;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(5),
      child: SizedBox(
        height: 10,
        child: LayoutBuilder(
          builder: (context, c) {
            final width = c.maxWidth;
            return Stack(
              children: [
                const Positioned.fill(child: ColoredBox(color: AppColors.line)),
                if (end case (final f, final color))
                  Positioned(
                    right: 0,
                    top: 0,
                    bottom: 0,
                    width: width * f,
                    child: ColoredBox(color: color),
                  ),
                for (final (f, color) in parts)
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: width * f,
                    child: ColoredBox(color: color),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'No budget yet. Set a monthly total, and limits for the categories '
          'you want to watch. Home then shows what is safe to spend each day.',
          style: mukta(16, FontWeight.w400, color: AppColors.mutedText),
        ),
        const SizedBox(height: 16),
        PrimaryButton(
          label: 'Set budget',
          onPressed: () => context.go('/budgets/edit'),
        ),
      ],
    );
  }
}
