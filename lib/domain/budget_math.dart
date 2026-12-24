/// Budget arithmetic from docs/features.md. Pure Dart, local time.
library;

import '../core/money.dart';

/// "2026-12" for any moment in December 2026 (local time).
String monthKey(DateTime when) {
  final d = when.toLocal();
  return '${d.year}-${d.month.toString().padLeft(2, '0')}';
}

/// The month before [key]: "2026-12" -> "2026-11", "2027-01" -> "2026-12".
String previousMonthKey(String key) {
  final year = int.parse(key.substring(0, 4));
  final month = int.parse(key.substring(5, 7));
  return month == 1
      ? '${year - 1}-12'
      : '$year-${(month - 1).toString().padLeft(2, '0')}';
}

/// Days left in the month, today included: 9 on 23 December, 1 on the 31st.
int daysLeftIncludingToday(DateTime now) {
  final d = now.toLocal();
  final daysInMonth = DateTime(d.year, d.month + 1, 0).day;
  return daysInMonth - d.day + 1;
}

/// (monthly budget − spent) ÷ days left including today, rounded down to a
/// whole rupee, never below zero.
Money safeToSpendToday({
  required Money limit,
  required Money spent,
  required DateTime now,
}) {
  final left = limit.paise - spent.paise;
  if (left <= 0) return Money.zero;
  final perDay = left ~/ daysLeftIncludingToday(now);
  return Money(perDay - perDay % 100);
}

enum BudgetState {
  /// Under 80%.
  normal,

  /// 80% or more, not yet all of it.
  nearLimit,

  /// All of it, or more.
  full,
}

/// Where a budget stands, as the Budgets screen shows it.
class BudgetUse {
  const BudgetUse({required this.limit, required this.spent});

  final Money limit;
  final Money spent;

  Money get left => limit - spent;

  /// 0 to 1, for the bar. A refund can push spending below zero; the bar
  /// then shows empty.
  double get fraction {
    if (limit.paise <= 0) return spent.paise > 0 ? 1 : 0;
    return (spent.paise / limit.paise).clamp(0.0, 1.0);
  }

  BudgetState get state {
    if (spent >= limit) return BudgetState.full;
    // Whole numbers compared, so exactly 80% counts as 80%.
    if (spent.paise * 100 >= limit.paise * 80) return BudgetState.nearLimit;
    return BudgetState.normal;
  }

  /// The alert thresholds reached: 80, 100, both or none.
  Set<int> get thresholdsReached => switch (state) {
    BudgetState.full => {80, 100},
    BudgetState.nearLimit => {80},
    BudgetState.normal => const {},
  };

  /// "₹1,750 left", "Over 80%, ₹1,520 left", "Used up" or "₹300 over".
  String get label => switch (state) {
    BudgetState.normal => '${left.format()} left',
    BudgetState.nearLimit => 'Over 80%, ${left.format()} left',
    BudgetState.full => spent == limit ? 'Used up' : '${(-left).format()} over',
  };
}

/// One account's month: what may be spent from it and what stays aside.
class AccountUse {
  const AccountUse({
    required this.amount,
    required this.keepAside,
    required this.used,
  });

  /// The amount for the month, kept-aside part included.
  final Money amount;
  final Money keepAside;

  /// Everything that left the account this month.
  final Money used;

  /// What may be spent before touching the kept-aside money.
  Money get spendable {
    final s = amount - keepAside;
    return s.isNegative ? Money.zero : s;
  }

  /// Free to spend now, never below zero.
  Money get free {
    final f = spendable - used;
    return f.isNegative ? Money.zero : f;
  }

  /// True once nothing but the kept-aside money is left (or less).
  bool get onlyKeptAsideLeft => used >= spendable;

  /// Bar parts, each 0 to 1 of [amount]: used, then kept aside.
  double get usedFraction =>
      amount.paise <= 0 ? 0 : (used.paise / amount.paise).clamp(0.0, 1.0);
  double get keepAsideFraction =>
      amount.paise <= 0 ? 0 : (keepAside.paise / amount.paise).clamp(0.0, 1.0);

  /// "₹6,200 free", "Only the kept-aside ₹2,000 is left" or "₹500 over".
  String get label {
    if (!onlyKeptAsideLeft) return '${free.format()} free';
    if (used > amount) return '${(used - amount).format()} over';
    final keptLeft = amount - used;
    return keepAside.isZero
        ? 'Used up'
        : 'Only the kept-aside ${keptLeft.format()} is left';
  }
}
