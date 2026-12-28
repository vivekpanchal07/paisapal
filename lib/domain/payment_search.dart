/// Finding payments on All payments (design 45). Pure Dart.
library;

import '../core/money.dart';
import 'models.dart';

/// What to show. Anything left null (or empty) shows all.
class PaymentFilter {
  const PaymentFilter({
    this.text = '',
    this.from,
    this.to,
    this.categoryId,
    this.accountId,
  });

  final String text;

  /// Local days, both included.
  final DateTime? from;
  final DateTime? to;
  final String? categoryId;
  final String? accountId;

  bool get isEmpty =>
      text.trim().isEmpty &&
      from == null &&
      to == null &&
      categoryId == null &&
      accountId == null;
}

/// "Transfer to Paytm wallet" when it is known where the money went.
String paymentTitle(MoneyTransaction tx, Map<String, String> accountNames) {
  final to = accountNames[tx.toAccountId];
  return tx.type == TransactionType.transfer &&
          to != null &&
          tx.title == 'Transfer'
      ? 'Transfer to $to'
      : tx.title;
}

/// [payments] that fit [filter], in the same order. Text is looked for in the
/// shop and my note; an account in both ends of a transfer.
List<MoneyTransaction> findPayments(
  List<MoneyTransaction> payments,
  PaymentFilter filter,
  Map<String, String> accountNames,
) {
  final text = filter.text.trim().toLowerCase();
  final from = filter.from;
  final to = filter.to;
  final start = from == null ? null : DateTime(from.year, from.month, from.day);
  final end = to == null ? null : DateTime(to.year, to.month, to.day + 1);

  bool fits(MoneyTransaction tx) {
    if (start != null && tx.occurredAt.isBefore(start)) return false;
    if (end != null && !tx.occurredAt.isBefore(end)) return false;
    if (filter.categoryId case final id? when tx.categoryId != id) return false;
    if (filter.accountId case final id?
        when tx.accountId != id && tx.toAccountId != id) {
      return false;
    }
    return text.isEmpty ||
        paymentTitle(tx, accountNames).toLowerCase().contains(text) ||
        tx.note.toLowerCase().contains(text);
  }

  return payments.where(fits).toList();
}

/// My share of the expenses; refunds take off. Never transfers or money in.
Money spendingOf(Iterable<MoneyTransaction> payments) => payments
    .where((t) => t.type == TransactionType.expense)
    .fold(Money.zero, (sum, t) => sum + t.myShare);

/// Payments under their local day, in the order they come.
List<({DateTime day, List<MoneyTransaction> payments})> byDay(
  List<MoneyTransaction> payments,
) {
  final days = <({DateTime day, List<MoneyTransaction> payments})>[];
  for (final tx in payments) {
    final at = tx.occurredAt.toLocal();
    final day = DateTime(at.year, at.month, at.day);
    if (days.isEmpty || days.last.day != day) {
      days.add((day: day, payments: []));
    }
    days.last.payments.add(tx);
  }
  return days;
}
