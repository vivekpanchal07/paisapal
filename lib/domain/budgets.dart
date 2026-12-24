/// Budget models and the repository interface. Pure Dart.
library;

import '../core/money.dart';
import 'budget_math.dart';

/// One limit: the monthly total ([categoryId] null) or one category.
class BudgetLine {
  const BudgetLine({
    required this.budgetId,
    required this.name,
    required this.use,
    this.categoryId,
  });

  final String budgetId;
  final String? categoryId;

  /// The category's name, or "Monthly total".
  final String name;
  final BudgetUse use;
}

/// A category with no limit this month, and what was spent on it.
class UnlimitedCategory {
  const UnlimitedCategory({required this.name, required this.spent});

  final String name;
  final Money spent;
}

class AccountLine {
  const AccountLine({
    required this.accountBudgetId,
    required this.accountId,
    required this.name,
    required this.use,
  });

  final String accountBudgetId;
  final String accountId;
  final String name;
  final AccountUse use;
}

/// Everything the Budgets tab and the Home header show for a month.
class MonthBudget {
  const MonthBudget({
    required this.month,
    required this.spent,
    this.total,
    this.categories = const [],
    this.unlimited = const [],
    this.accounts = const [],
  });

  /// YYYY-MM.
  final String month;

  /// The user's share of sorted spending this month.
  final Money spent;

  /// The monthly total, when one is set.
  final BudgetLine? total;

  /// Category limits, most used first.
  final List<BudgetLine> categories;
  final List<UnlimitedCategory> unlimited;

  /// Accounts with an amount set for the month.
  final List<AccountLine> accounts;

  bool get isEmpty => total == null && categories.isEmpty && accounts.isEmpty;
}

/// What the Edit budget screen starts with.
class BudgetDraft {
  const BudgetDraft({
    required this.month,
    required this.total,
    required this.categories,
    required this.accounts,
  });

  final String month;
  final Money? total;

  /// Every active category, in display order, with its limit or null.
  final List<({String id, String name, Money? limit})> categories;

  /// Every active account, with its amount and keep-aside (null when unset).
  final List<({String id, String name, Money? amount, Money keepAside})>
  accounts;
}

/// A budget alert to send. Each fires once per budget per month.
sealed class DueAlert {
  const DueAlert();
}

final class BudgetAlertDue extends DueAlert {
  const BudgetAlertDue({
    required this.budgetId,
    required this.name,
    required this.threshold,
    required this.use,
    required this.isTotal,
  });

  final String budgetId;
  final String name;

  /// 80 or 100.
  final int threshold;
  final BudgetUse use;
  final bool isTotal;
}

final class AccountAlertDue extends DueAlert {
  const AccountAlertDue({
    required this.accountBudgetId,
    required this.name,
    required this.use,
  });

  final String accountBudgetId;
  final String name;
  final AccountUse use;
}

abstract interface class BudgetRepository {
  /// When [month] has no budgets yet, copies the most recent earlier month's.
  Future<void> ensureMonth(String month);

  /// The month that contains [now], kept up to date as payments change.
  Stream<MonthBudget> watchMonth(DateTime now);

  Future<BudgetDraft> draft(String month);

  /// Saves the whole month as the Edit budget screen shows it. A null limit
  /// or amount removes it.
  Future<void> saveMonth({
    required String month,
    required Money? total,
    required Map<String, Money?> categoryLimits,
    required Map<String, ({Money? amount, Money keepAside})> accounts,
  });

  /// Alerts newly due for the month that contains [now], already recorded as
  /// sent, so each is returned only once, even across engines.
  Future<List<DueAlert>> takeDueAlerts(DateTime now);
}
