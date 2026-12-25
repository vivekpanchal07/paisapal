import 'package:flutter_test/flutter_test.dart';
import 'package:paisapal/core/money.dart';
import 'package:paisapal/domain/reports.dart';

void main() {
  test('categories biggest first, with whole percents', () {
    final lines = reportLines(
      {'food': 648000, 'shop': 530000, 'fun': 60000, null: 10000},
      {'food': 'Food', 'shop': 'Shopping', 'fun': 'Fun'},
    );
    expect(lines.map((l) => l.name), [
      'Food',
      'Shopping',
      'Fun',
      'No category',
    ]);
    expect(lines.map((l) => l.percent), [52, 42, 5, 1]);
    expect(lines.first.spent, Money(648000));
  });

  test('a refund larger than the spending leaves the category out', () {
    final byCategory = {'food': 10000, 'shop': -20000};
    final lines = reportLines(byCategory, {'food': 'Food', 'shop': 'Shopping'});
    expect(lines.single.name, 'Food');
    expect(lines.single.percent, 100);
    // The total never goes below zero.
    expect(reportTotal(byCategory), Money.zero);
    expect(reportTotal({'food': 10000, 'shop': -2500}), Money(7500));
  });

  test('nothing spent: no lines', () {
    expect(reportLines({}, {}), isEmpty);
    expect(reportTotal({}), Money.zero);
  });

  test('month keys across a new year', () {
    expect(nextMonthKey('2026-12'), '2027-01');
    expect(nextMonthKey('2026-03'), '2026-04');
    expect(monthsEndingWith('2027-02', 6), [
      '2026-09',
      '2026-10',
      '2026-11',
      '2026-12',
      '2027-01',
      '2027-02',
    ]);
  });

  test('month totals and the average of months with spending', () {
    final months = monthsEndingWith('2026-12', 3);
    final totals = monthTotals(months, [
      (at: DateTime(2026, 10, 5, 12), paise: 1000000),
      (at: DateTime(2026, 12, 1, 9), paise: 2000000),
      (at: DateTime(2026, 12, 31, 22), paise: 500000),
      // Outside the months asked for.
      (at: DateTime(2026, 8, 1), paise: 99999999),
    ]);
    expect(totals.map((t) => t.total.paise), [1000000, 0, 2500000]);
    // November had nothing, so the average is over October and December.
    expect(averageMonth(totals), Money(1750000));
    expect(averageMonth(monthTotals(months, const [])), Money.zero);
  });
}
