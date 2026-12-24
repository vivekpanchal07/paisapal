import 'package:flutter_test/flutter_test.dart';
import 'package:paisapal/core/money.dart';
import 'package:paisapal/domain/budget_math.dart';

void main() {
  group('months and days', () {
    test('month key', () {
      expect(monthKey(DateTime(2026, 12, 23)), '2026-12');
      expect(monthKey(DateTime(2027, 1, 1)), '2027-01');
    });

    test('previous month crosses the year', () {
      expect(previousMonthKey('2027-01'), '2026-12');
      expect(previousMonthKey('2026-12'), '2026-11');
    });

    test('days left include today', () {
      expect(daysLeftIncludingToday(DateTime(2026, 12, 23, 9)), 9);
      expect(daysLeftIncludingToday(DateTime(2026, 12, 31, 23)), 1);
      expect(daysLeftIncludingToday(DateTime(2026, 12, 1)), 31);
      expect(daysLeftIncludingToday(DateTime(2028, 2, 1)), 29);
      expect(daysLeftIncludingToday(DateTime(2027, 2, 1)), 28);
    });
  });

  group('safe to spend today', () {
    Money safe(int limit, int spent, DateTime now) => safeToSpendToday(
      limit: Money.rupees(limit),
      spent: Money.rupees(spent),
      now: now,
    );

    test('the design example: ₹8,640 left over 9 days is ₹960', () {
      expect(safe(30000, 21360, DateTime(2026, 12, 23)), Money.rupees(960));
    });

    test('rounds down to a whole rupee', () {
      // ₹1,000 over 3 days is ₹333.33, shown as ₹333.
      expect(safe(1000, 0, DateTime(2026, 12, 29)), Money.rupees(333));
      expect(
        safeToSpendToday(
          limit: const Money(100050),
          spent: Money.zero,
          now: DateTime(2026, 12, 31),
        ),
        Money.rupees(1000),
      );
    });

    test('the last day gets everything left', () {
      expect(safe(30000, 29000, DateTime(2026, 12, 31)), Money.rupees(1000));
    });

    test('never below zero', () {
      expect(safe(30000, 30000, DateTime(2026, 12, 23)), Money.zero);
      expect(safe(30000, 31000, DateTime(2026, 12, 23)), Money.zero);
    });
  });

  group('budget use', () {
    BudgetUse use(int limit, int spent) =>
        BudgetUse(limit: Money(limit), spent: Money(spent));

    test('states at exactly 80% and 100%', () {
      expect(use(10000, 7999).state, BudgetState.normal);
      expect(use(10000, 8000).state, BudgetState.nearLimit);
      expect(use(10000, 9999).state, BudgetState.nearLimit);
      expect(use(10000, 10000).state, BudgetState.full);
      expect(use(10000, 10001).state, BudgetState.full);
    });

    test('labels, as in the design', () {
      expect(use(600000, 425000).label, '₹1,750 left');
      expect(use(800000, 648000).label, 'Over 80%, ₹1,520 left');
      expect(use(500000, 530000).label, '₹300 over');
      expect(use(500000, 500000).label, 'Used up');
    });

    test('thresholds reached', () {
      expect(use(10000, 5000).thresholdsReached, isEmpty);
      expect(use(10000, 8500).thresholdsReached, {80});
      expect(use(10000, 12000).thresholdsReached, {80, 100});
    });

    test('bar fraction stays between 0 and 1', () {
      expect(use(10000, 5000).fraction, 0.5);
      expect(use(10000, 15000).fraction, 1);
      expect(use(10000, -500).fraction, 0);
    });
  });

  group('account use', () {
    AccountUse acc(int amount, int keep, int used) => AccountUse(
      amount: Money.rupees(amount),
      keepAside: Money.rupees(keep),
      used: Money.rupees(used),
    );

    test('free = amount − kept aside − used', () {
      final a = acc(10000, 2000, 1800);
      expect(a.spendable, Money.rupees(8000));
      expect(a.free, Money.rupees(6200));
      expect(a.label, '₹6,200 free');
      expect(a.onlyKeptAsideLeft, isFalse);
    });

    test('only the kept-aside money left', () {
      final a = acc(4000, 1000, 3000);
      expect(a.free, Money.zero);
      expect(a.onlyKeptAsideLeft, isTrue);
      expect(a.label, 'Only the kept-aside ₹1,000 is left');
    });

    test('dipping into the kept-aside money', () {
      expect(acc(4000, 1000, 3500).label, 'Only the kept-aside ₹500 is left');
    });

    test('more than the whole amount', () {
      expect(acc(4000, 1000, 4500).label, '₹500 over');
    });

    test('nothing kept aside', () {
      expect(acc(4000, 0, 4000).label, 'Used up');
    });

    test('bar parts', () {
      final a = acc(10000, 2000, 1800);
      expect(a.usedFraction, closeTo(0.18, 1e-9));
      expect(a.keepAsideFraction, closeTo(0.2, 1e-9));
    });
  });
}
