import 'package:flutter_test/flutter_test.dart';
import 'package:paisapal/core/dates.dart';

void main() {
  final now = DateTime(2026, 12, 23, 9, 30);

  test('header date', () => expect(headerDate(now), 'Wed, 23 December'));
  test('short date', () => expect(shortDate(DateTime(2026, 1, 5)), '5 Jan'));

  group('day label', () {
    test('today', () {
      expect(dayLabel(DateTime(2026, 12, 23, 0, 1), now), 'today');
      expect(dayLabel(DateTime(2026, 12, 23, 23, 59), now), 'today');
    });
    test('yesterday', () {
      expect(dayLabel(DateTime(2026, 12, 22, 23, 59), now), 'yesterday');
    });
    test('older', () {
      expect(dayLabel(DateTime(2026, 12, 20, 12), now), '20 Dec');
    });
    test('across the new year', () {
      expect(
        dayLabel(DateTime(2026, 12, 31, 20), DateTime(2027, 1, 1, 8)),
        'yesterday',
      );
    });
  });

  test('clock time', () {
    expect(clockTime(DateTime(2026, 12, 23, 7, 5)), '07:05');
  });
}
