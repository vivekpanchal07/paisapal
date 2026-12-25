import 'dart:typed_data';

import '../../domain/models.dart';
import '../../domain/reports.dart';
import 'xlsx_writer.dart';

/// The Excel file of design 36: one row per payment, and a sheet with each
/// category's total. Bank message text is never put in it (rule 3), and
/// accounts are named by their last digits only.
Future<Uint8List> exportExcel(
  ReportRepository reports, {
  required DateTime from,
  required DateTime to,
}) async {
  final payments = await reports.allBetween(from, to);
  final accounts = await reports.accountNames();
  return writeXlsx(exportSheets(payments, accounts));
}

const exportHeadings = [
  'Date',
  'What',
  'Category',
  'Amount',
  'Your share',
  'Account',
  'Type',
  'Note',
];

/// What kind of row it is, in words.
String exportType(MoneyTransaction tx) => switch (tx) {
  MoneyTransaction(status: TransactionStatus.pending) => 'Waiting to sort',
  MoneyTransaction(isSettleUp: true) => 'Settle-up',
  MoneyTransaction(status: TransactionStatus.ignored) => 'Set aside',
  MoneyTransaction(type: TransactionType.transfer) =>
    tx.note == 'Card bill' ? 'Card bill' : 'Transfer',
  MoneyTransaction(isRefund: true) => 'Refund',
  MoneyTransaction(type: TransactionType.income) => 'Money in',
  MoneyTransaction(source: TransactionSource.split) => 'Friend paid',
  MoneyTransaction(isSharedWithFriends: true) => 'Split',
  MoneyTransaction(source: TransactionSource.manual) => 'Cash',
  _ => 'Expense',
};

/// Only notes the user wrote or friends' bills: not the app's own labels.
String _note(MoneyTransaction tx) => switch (tx) {
  MoneyTransaction(type: TransactionType.transfer) => '',
  MoneyTransaction(status: TransactionStatus.ignored) => '',
  _ => tx.note,
};

List<Sheet> exportSheets(
  List<MoneyTransaction> payments,
  Map<String, String> accounts,
) {
  final rows = <List<Cell>>[
    [for (final h in exportHeadings) TextCell(h)],
    for (final tx in payments)
      [
        DateCell(tx.occurredAt.toLocal()),
        TextCell(tx.title),
        TextCell(tx.categoryName ?? ''),
        RupeesCell(tx.amount.paise),
        RupeesCell(tx.myShare.paise),
        TextCell(accounts[tx.accountId] ?? ''),
        TextCell(exportType(tx)),
        TextCell(_note(tx)),
      ],
  ];

  // Spending only, as in Reports: sorted expenses, my share.
  final byCategory = <String, int>{};
  final counts = <String, int>{};
  for (final tx in payments) {
    if (tx.status != TransactionStatus.sorted ||
        tx.type != TransactionType.expense) {
      continue;
    }
    final name = tx.categoryName ?? 'No category';
    byCategory[name] = (byCategory[name] ?? 0) + tx.myShare.paise;
    counts[name] = (counts[name] ?? 0) + 1;
  }
  final order = byCategory.keys.toList()
    ..sort((a, b) => byCategory[b]!.compareTo(byCategory[a]!));
  final total = byCategory.values.fold(0, (a, b) => a + b);
  final summary = <List<Cell>>[
    const [TextCell('Category'), TextCell('Your share'), TextCell('Payments')],
    for (final name in order)
      [
        TextCell(name),
        RupeesCell(byCategory[name]!),
        TextCell('${counts[name]}'),
      ],
    [const TextCell('Total'), RupeesCell(total), const TextCell('')],
  ];

  return [Sheet('Payments', rows), Sheet('By category', summary)];
}
