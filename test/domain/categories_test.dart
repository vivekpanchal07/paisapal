import 'package:flutter_test/flutter_test.dart';
import 'package:paisapal/domain/categories.dart';

void main() {
  test('known merchants', () {
    expect(guessCategory('Swiggy'), 'Food');
    expect(guessCategory('BLINKIT'), 'Groceries');
    expect(guessCategory('metro@ybl'), 'Travel');
    expect(guessCategory('Amazon'), 'Shopping');
    expect(guessCategory('Airtel Prepaid'), 'Bills');
    expect(guessCategory('BookMyShow'), 'Fun');
  });

  test('earlier category wins', () {
    expect(guessCategory('Metro card recharge'), 'Travel');
  });

  test('whole words only', () {
    expect(guessCategory('Cola Corner'), isNull);
    expect(guessCategory('Ola'), 'Travel');
  });

  test('unknown or missing', () {
    expect(guessCategory('Spice Court'), isNull);
    expect(guessCategory(null), isNull);
  });

  test('every guess is a default category', () {
    for (final name in ['Swiggy', 'Zepto', 'Uber', 'Myntra', 'Jio', 'PVR']) {
      expect(defaultCategories, contains(guessCategory(name)));
    }
  });
}
