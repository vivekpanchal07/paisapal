import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paisapal/core/money.dart';
import 'package:paisapal/data/database.dart';
import 'package:paisapal/data/drift_repositories.dart';
import 'package:paisapal/data/export/excel_export.dart';
import 'package:paisapal/domain/models.dart';
import 'package:paisapal/domain/repositories.dart';

import '../fakes.dart';
import '../cash.dart';

void main() {
  late AppDatabase db;
  late DriftTransactionRepository tx;
  late DriftReportRepository reports;

  setUp(() {
    db = memoryDatabase();
    tx = DriftTransactionRepository(db, clock: () => fakeNow);
    reports = DriftReportRepository(db);
  });
  tearDown(() => db.close());

  Future<String> cat(String name) async => (await DriftCategoryRepository(
    db,
  ).active()).firstWhere((c) => c.name == name).id;

  Future<String> sms(String body, {int minute = 0}) async {
    final at = fakeNow.add(Duration(minutes: minute));
    final r = await tx.saveSms(
      sender: 'VM-BANK',
      body: body,
      sentAt: at,
      receivedAt: at,
    ) as SmsPending;
    return r.transaction.id;
  }

  /// Splits my own ₹2,400 SMS payment four ways: ₹600 is mine.
  Future<void> splitDinner() async {
    final id = await sms(
      'Rs 2,400.00 debited from A/c XX4821 to SPICE COURT via UPI. Ref 111.',
    );
    await tx.linkSplit(
      id,
      groupId: 'goa',
      expenseId: 'e1',
      myShare: Money(60000),
      categoryId: await cat('Food'),
    );
  }

  test('a month counts only my share, and no transfers', () async {
    await splitDinner();
    await addCashExpense(
      db,
      amount: Money(12000),
      categoryId: await cat('Travel'),
      whatFor: 'Auto',
      occurredAt: fakeNow,
    );
    // Money to my own account: not spending (rule 4).
    final transfer = await sms(
      'Rs 5,000.00 debited from A/c XX4821. Ref 222.',
      minute: 5,
    );
    await tx.markNotExpense(transfer, NotExpenseKind.ownTransfer);
    // Still waiting: not counted yet.
    await sms('Rs 80.00 debited from A/c XX4821 to DHRUV. Ref 333.', minute: 9);

    final report = await reports.watchMonth('2026-12').first;
    expect(report.total, Money(72000));
    expect(report.lines.map((l) => (l.name, l.spent.paise)), [
      ('Food', 60000),
      ('Travel', 12000),
    ]);
    expect(report.previousTotal, Money.zero);

    final food = await reports
        .watchPayments('2026-12', await cat('Food'))
        .first;
    expect(food.single.myShare, Money(60000));

    final trend = await reports.watchTrend('2026-12').first;
    expect(trend.length, 6);
    expect(trend.last.total, Money(72000));
    expect(trend.first.total, Money.zero);
  });

  test('the Excel file has the payments and a category sheet', () async {
    await splitDinner();
    await addCashExpense(
      db,
      amount: Money(12345),
      categoryId: await cat('Travel'),
      whatFor: 'Auto <station> & back',
      occurredAt: fakeNow,
    );
    final bytes = await exportExcel(reports, from: fakeNow, to: fakeNow);

    final zip = ZipDecoder().decodeBytes(bytes);
    String file(String name) =>
        utf8.decode(zip.findFile(name)!.content as List<int>);
    expect(file('xl/workbook.xml'), contains('name="Payments"'));
    expect(file('xl/workbook.xml'), contains('name="By category"'));

    final payments = file('xl/worksheets/sheet1.xml');
    expect(payments, contains('Spice Court'));
    expect(payments, contains('<v>2400.00</v>'));
    expect(payments, contains('<v>600.00</v>'));
    expect(payments, contains('<v>123.45</v>'));
    expect(payments, contains('Bank ••4821'));
    expect(payments, contains('Split'));
    // Escaped, so the file still opens.
    expect(payments, contains('Auto &lt;station&gt; &amp; back'));
    // The bank message itself is never in it (rule 3).
    expect(payments, isNot(contains('debited')));
    expect(payments, isNot(contains('XX4821')));
    // 23 Dec 2026 as an Excel date number.
    expect(payments, contains('<v>46379</v>'));

    final summary = file('xl/worksheets/sheet2.xml');
    expect(summary, contains('Food'));
    expect(summary, contains('<v>723.45</v>'));
  });

  test('row types in words', () {
    MoneyTransaction row({
      TransactionType type = TransactionType.expense,
      TransactionStatus status = TransactionStatus.sorted,
      TransactionSource source = TransactionSource.sms,
      String note = '',
      String? shared,
    }) => MoneyTransaction(
      id: 'x',
      type: type,
      status: status,
      amount: Money(100),
      myShare: Money(100),
      merchant: 'X',
      occurredAt: fakeNow,
      source: source,
      note: note,
      sharedExpenseId: shared,
    );
    expect(exportType(row()), 'Expense');
    // The Account column says it was cash.
    expect(exportType(row(source: TransactionSource.manual)), 'Expense');
    expect(exportType(row(shared: 'e1')), 'Split');
    expect(
      exportType(row(status: TransactionStatus.pending)),
      'Waiting to sort',
    );
    expect(exportType(row(status: TransactionStatus.ignored)), 'Set aside');
    expect(
      exportType(row(type: TransactionType.transfer, note: 'Card bill')),
      'Card bill',
    );
    expect(exportType(row(type: TransactionType.income)), 'Money in');
  });
}
