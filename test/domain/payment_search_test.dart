import 'package:flutter_test/flutter_test.dart';
import 'package:paisapal/core/dates.dart';
import 'package:paisapal/core/money.dart';
import 'package:paisapal/domain/models.dart';
import 'package:paisapal/domain/payment_search.dart';

void main() {
  const names = {'bank': 'Bank ••4821', 'wallet': 'Paytm wallet'};
  MoneyTransaction tx(
    String id,
    DateTime at, {
    TransactionType type = TransactionType.expense,
    int paise = 10000,
    int? share,
    String merchant = '',
    String note = '',
    String? category,
    String? account,
    String? to,
  }) => MoneyTransaction(
    id: id,
    type: type,
    status: TransactionStatus.sorted,
    amount: Money(paise),
    myShare: Money(share ?? (type == TransactionType.expense ? paise : 0)),
    merchant: merchant,
    note: note,
    // Stored in UTC.
    occurredAt: at.toUtc(),
    source: TransactionSource.manual,
    categoryId: category,
    accountId: account,
    toAccountId: to,
  );

  final dinner = tx(
    'dinner',
    DateTime(2026, 12, 23, 0, 5),
    paise: 240000,
    share: 60000,
    merchant: 'Spice Court',
    note: 'Birthday',
    category: 'food',
    account: 'bank',
  );
  final moved = tx(
    'moved',
    DateTime(2026, 12, 22, 23, 55),
    type: TransactionType.transfer,
    note: 'Transfer',
    account: 'bank',
    to: 'wallet',
  );
  final salary = tx(
    'salary',
    DateTime(2026, 12, 1),
    type: TransactionType.income,
    merchant: 'Salary',
    account: 'bank',
  );
  final refund = tx(
    'refund',
    DateTime(2026, 11, 30, 23, 59),
    share: -5000,
    merchant: 'Flipkart',
    category: 'shopping',
  );
  final all = [dinner, moved, salary, refund];

  List<String> ids(PaymentFilter f) => [
    for (final t in findPayments(all, f, names)) t.id,
  ];

  test('an empty filter shows everything', () {
    expect(ids(const PaymentFilter()), ['dinner', 'moved', 'salary', 'refund']);
    expect(const PaymentFilter(text: '  ').isEmpty, isTrue);
  });

  test('text looks in the shop, the note and where a transfer went', () {
    expect(ids(const PaymentFilter(text: ' spice ')), ['dinner']);
    expect(ids(const PaymentFilter(text: 'BIRTH')), ['dinner']);
    expect(ids(const PaymentFilter(text: 'paytm')), ['moved']);
    expect(ids(const PaymentFilter(text: 'zzz')), isEmpty);
  });

  test('dates are whole local days, both ends included', () {
    final d = DateTime(2026, 12, 23);
    expect(ids(PaymentFilter(from: d, to: d)), ['dinner']);
    expect(
      ids(PaymentFilter(from: DateTime(2026, 12), to: DateTime(2026, 12, 22))),
      ['moved', 'salary'],
    );
  });

  test('category and account; a transfer is in both its accounts', () {
    expect(ids(const PaymentFilter(categoryId: 'food')), ['dinner']);
    expect(ids(const PaymentFilter(accountId: 'wallet')), ['moved']);
    expect(ids(const PaymentFilter(accountId: 'bank', text: 'sal')), [
      'salary',
    ]);
  });

  test('spending is my share, less refunds, never transfers or money in', () {
    expect(spendingOf(all), Money(60000 - 5000));
  });

  test('grouped by local day', () {
    final days = byDay(all);
    expect(days.map((d) => d.day), [
      DateTime(2026, 12, 23),
      DateTime(2026, 12, 22),
      DateTime(2026, 12, 1),
      DateTime(2026, 11, 30),
    ]);
  });

  test('titles, day headings and range labels', () {
    final now = DateTime(2026, 12, 23, 10);
    expect(paymentTitle(moved, names), 'Transfer to Paytm wallet');
    expect(paymentTitle(moved, const {}), 'Transfer');
    expect(dayHeading(now, now), 'Today, 23 December');
    expect(dayHeading(DateTime(2026, 12, 22), now), 'Yesterday');
    expect(dayHeading(DateTime(2025, 12, 20), now), '20 December 2025');

    String range(DateTime a, DateTime b) => rangeLabel(a, b, now);
    expect(
      range(DateTime(2026, 12, 19), DateTime(2026, 12, 23)),
      '19–23 December',
    );
    expect(range(DateTime(2026, 12), DateTime(2026, 12, 31)), 'December');
    expect(range(DateTime(2025, 2), DateTime(2025, 2, 28)), 'February 2025');
    expect(range(DateTime(2026), DateTime(2026, 12, 31)), '2026');
    expect(
      range(DateTime(2026, 11, 28), DateTime(2026, 12, 3)),
      '28 Nov – 3 Dec',
    );
    expect(
      range(DateTime(2025, 12, 28), DateTime(2026, 1, 3)),
      '28 Dec 2025 – 3 Jan 2026',
    );
    expect(range(DateTime(2026, 12, 5), DateTime(2026, 12, 5)), '5 December');
  });
}
