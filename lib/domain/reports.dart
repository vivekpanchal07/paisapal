/// Reports (designs 33 and 34): a month by category, and the months before.
/// Only the user's share counts (rule 1). Transfers, card bills, settle-ups
/// and payments set aside never count (rule 4). Refunds take money off.
library;

import '../core/money.dart';
import 'budget_math.dart';
import 'models.dart';

class ReportLine {
  const ReportLine({
    required this.categoryId,
    required this.name,
    required this.spent,
    required this.percent,
  });

  /// Null for spending without a category.
  final String? categoryId;
  final String name;
  final Money spent;

  /// Whole percent of the month, rounded.
  final int percent;
}

class MonthReport {
  const MonthReport({
    required this.month,
    required this.total,
    required this.lines,
    this.previousTotal,
  });

  /// "2026-12".
  final String month;
  final Money total;

  /// Biggest first.
  final List<ReportLine> lines;

  /// The month before, when known, for "₹1,240 less than Nov".
  final Money? previousTotal;
}

class MonthTotal {
  const MonthTotal({required this.month, required this.total});

  final String month;
  final Money total;
}

/// The month's categories, biggest first. Categories that end up at zero or
/// below (a refund larger than the spending) are left out.
List<ReportLine> reportLines(
  Map<String?, int> paiseByCategory,
  Map<String, String> categoryNames,
) {
  final total = paiseByCategory.values
      .where((p) => p > 0)
      .fold(0, (a, b) => a + b);
  final lines = [
    for (final MapEntry(:key, :value) in paiseByCategory.entries)
      if (value > 0)
        ReportLine(
          categoryId: key,
          name: key == null
              ? 'No category'
              : (categoryNames[key] ?? 'Deleted category'),
          spent: Money(value),
          percent: total == 0 ? 0 : (value * 100 / total).round(),
        ),
  ]..sort((a, b) => b.spent.paise.compareTo(a.spent.paise));
  return lines;
}

/// The month total: the sum of every category, refunds included.
Money reportTotal(Map<String?, int> paiseByCategory) {
  final sum = paiseByCategory.values.fold(0, (a, b) => a + b);
  return Money(sum < 0 ? 0 : sum);
}

/// The month after [key]: "2026-12" -> "2027-01".
String nextMonthKey(String key) {
  final year = int.parse(key.substring(0, 4));
  final month = int.parse(key.substring(5, 7));
  return month == 12
      ? '${year + 1}-01'
      : '$year-${(month + 1).toString().padLeft(2, '0')}';
}

/// The [count] month keys ending with [lastMonth], oldest first.
List<String> monthsEndingWith(String lastMonth, int count) {
  final keys = <String>[lastMonth];
  while (keys.length < count) {
    keys.insert(0, previousMonthKey(keys.first));
  }
  return keys;
}

/// Spending per month in the trend, from (when, my share) pairs.
List<MonthTotal> monthTotals(
  List<String> months,
  Iterable<({DateTime at, int paise})> rows,
) {
  final sums = {for (final m in months) m: 0};
  for (final r in rows) {
    final key = monthKey(r.at);
    if (sums.containsKey(key)) sums[key] = sums[key]! + r.paise;
  }
  return [
    for (final m in months)
      MonthTotal(month: m, total: Money(sums[m]! < 0 ? 0 : sums[m]!)),
  ];
}

/// The average of the months that had any spending; zero when none did.
Money averageMonth(List<MonthTotal> months) {
  final used = months.where((m) => !m.total.isZero).toList();
  if (used.isEmpty) return Money.zero;
  final sum = used.fold(0, (a, m) => a + m.total.paise);
  return Money(sum ~/ used.length);
}

/// What the Reports screen reads. The Drift version is in lib/data/.
abstract interface class ReportRepository {
  Stream<MonthReport> watchMonth(String month);

  /// The [count] months ending with [lastMonth], oldest first.
  Stream<List<MonthTotal>> watchTrend(String lastMonth, {int count = 6});

  /// Sorted spending in one category in [month], newest first.
  Stream<List<MoneyTransaction>> watchPayments(
    String month,
    String? categoryId,
  );

  /// Every payment from [from] up to [to] (local days, [to] included),
  /// oldest first, for the Excel file (design 36).
  Future<List<MoneyTransaction>> allBetween(DateTime from, DateTime to);

  /// Account id → name, such as "Bank ••4821". Never full numbers.
  Future<Map<String, String>> accountNames();
}
