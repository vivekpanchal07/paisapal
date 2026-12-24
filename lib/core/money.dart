/// An amount of money in whole paise. Never a double. Pure Dart.
///
/// ₹600 is `Money(60000)`.
extension type const Money(int paise) {
  static const zero = Money(0);

  factory Money.rupees(int rupees) => Money(rupees * 100);

  /// Reads what a person or a bank wrote: "2,400", "2400.5", "1,00,000.00".
  /// Returns null when it is not an amount.
  static Money? tryParse(String text) {
    final cleaned = text.replaceAll(',', '').replaceAll('₹', '').trim();
    final match = RegExp(r'^(\d+)(?:\.(\d{0,2}))?$').firstMatch(cleaned);
    if (match == null) return null;
    final rupees = int.parse(match.group(1)!);
    final fraction = (match.group(2) ?? '').padRight(2, '0');
    return Money(rupees * 100 + int.parse(fraction));
  }

  Money operator +(Money other) => Money(paise + other.paise);
  Money operator -(Money other) => Money(paise - other.paise);
  Money operator -() => Money(-paise);
  bool operator <(Money other) => paise < other.paise;
  bool operator >(Money other) => paise > other.paise;
  bool operator <=(Money other) => paise <= other.paise;
  bool operator >=(Money other) => paise >= other.paise;

  bool get isZero => paise == 0;
  bool get isNegative => paise < 0;
  Money abs() => Money(paise.abs());

  /// Indian grouping: "₹1,00,000". Paise only when there are some: "₹450.50".
  String format() {
    final sign = paise < 0 ? '-' : '';
    final value = paise.abs();
    final rest = value % 100;
    final fraction = rest == 0 ? '' : '.${rest.toString().padLeft(2, '0')}';
    return '$sign₹${_groupIndian(value ~/ 100)}$fraction';
  }

  /// Splits into [count] equal shares that always add up to this amount.
  List<Money> splitEvenly(int count) => splitByWeights(List.filled(count, 1));

  /// Splits by [weights] (shares, or percent as whole numbers).
  ///
  /// Each share is rounded down, then the leftover paise go one at a time
  /// to members in order (docs/database.md). The shares always add up to
  /// this amount.
  List<Money> splitByWeights(List<int> weights) {
    if (weights.isEmpty || weights.any((w) => w < 0)) {
      throw ArgumentError.value(weights, 'weights', 'must be non-negative');
    }
    final total = weights.fold(0, (a, b) => a + b);
    if (total == 0) throw ArgumentError.value(weights, 'weights', 'all zero');
    if (paise < 0) {
      return (-this).splitByWeights(weights).map((m) => -m).toList();
    }

    final shares = [for (final w in weights) paise * w ~/ total];
    var left = paise - shares.fold(0, (a, b) => a + b);
    for (var i = 0; left > 0; i = (i + 1) % shares.length) {
      if (weights[i] == 0) continue;
      shares[i]++;
      left--;
    }
    return [for (final s in shares) Money(s)];
  }
}

/// 1234567 -> "12,34,567": the last three digits, then groups of two.
String _groupIndian(int rupees) {
  final digits = rupees.toString();
  if (digits.length <= 3) return digits;
  var head = digits.substring(0, digits.length - 3);
  final groups = <String>[digits.substring(digits.length - 3)];
  while (head.length > 2) {
    groups.insert(0, head.substring(head.length - 2));
    head = head.substring(0, head.length - 2);
  }
  groups.insert(0, head);
  return groups.join(',');
}
