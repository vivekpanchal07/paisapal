import 'package:flutter_test/flutter_test.dart';
import 'package:paisapal/core/money.dart';

void main() {
  group('format', () {
    test('zero', () => expect(Money.zero.format(), '₹0'));
    test('under a thousand', () => expect(const Money(45000).format(), '₹450'));
    test('thousands', () => expect(const Money(240000).format(), '₹2,400'));
    test('lakh', () => expect(const Money(10000000).format(), '₹1,00,000'));
    test('crore', () {
      expect(const Money(1234567800).format(), '₹1,23,45,678');
    });
    test('paise shown when present', () {
      expect(const Money(45050).format(), '₹450.50');
      expect(const Money(7).format(), '₹0.07');
    });
    test('negative', () => expect(const Money(-60000).format(), '-₹600'));
  });

  group('tryParse', () {
    test('whole rupees', () => expect(Money.tryParse('600'), Money(60000)));
    test('Indian grouping', () {
      expect(Money.tryParse('1,00,000.00'), const Money(10000000));
    });
    test('rupee sign and spaces', () {
      expect(Money.tryParse(' ₹2,400 '), const Money(240000));
    });
    test('one decimal place', () {
      expect(Money.tryParse('450.5'), const Money(45050));
    });
    test('trailing dot while typing', () {
      expect(Money.tryParse('450.'), const Money(45000));
    });
    test('two decimal places', () => expect(Money.tryParse('0.07'), Money(7)));
    test('not an amount', () {
      expect(Money.tryParse('abc'), isNull);
      expect(Money.tryParse(''), isNull);
      expect(Money.tryParse('1.234'), isNull);
      expect(Money.tryParse('-5'), isNull);
    });
  });

  test('arithmetic stays in paise', () {
    expect(const Money(100) + const Money(250), const Money(350));
    expect(const Money(100) - const Money(250), const Money(-150));
    expect(const Money(100) < const Money(250), isTrue);
    expect(Money.rupees(600), const Money(60000));
  });

  group('split', () {
    test('₹2,400 for four is ₹600 each', () {
      expect(Money.rupees(2400).splitEvenly(4), List.filled(4, Money(60000)));
    });

    test('leftover paise go to members in order', () {
      expect(Money.rupees(100).splitEvenly(3), const [
        Money(3334),
        Money(3333),
        Money(3333),
      ]);
      expect(const Money(5).splitEvenly(3), const [
        Money(2),
        Money(2),
        Money(1),
      ]);
    });

    test('by shares', () {
      expect(Money.rupees(1000).splitByWeights([2, 1, 1]), const [
        Money(50000),
        Money(25000),
        Money(25000),
      ]);
    });

    test('by percent', () {
      expect(const Money(99999).splitByWeights([50, 30, 20]), const [
        Money(50000),
        Money(30000),
        Money(19999),
      ]);
    });

    test('a zero weight gets nothing, even leftover paise', () {
      expect(const Money(10).splitByWeights([0, 1, 1, 1]), const [
        Money(0),
        Money(4),
        Money(3),
        Money(3),
      ]);
    });

    test('shares always add up to the total', () {
      for (var paise = 0; paise < 500; paise += 7) {
        for (final weights in [
          [1, 1, 1],
          [3, 2],
          [33, 33, 34],
          [1, 0, 5, 2],
        ]) {
          final parts = Money(paise).splitByWeights(weights);
          final sum = parts.fold(0, (a, b) => a + b.paise);
          expect(sum, paise, reason: '$paise by $weights');
        }
      }
    });

    test('refunds split the same way', () {
      expect(const Money(-100).splitEvenly(3), const [
        Money(-34),
        Money(-33),
        Money(-33),
      ]);
    });

    test('bad weights', () {
      expect(() => Money(100).splitByWeights([]), throwsArgumentError);
      expect(() => Money(100).splitByWeights([0, 0]), throwsArgumentError);
      expect(() => Money(100).splitByWeights([1, -1]), throwsArgumentError);
    });
  });
}
