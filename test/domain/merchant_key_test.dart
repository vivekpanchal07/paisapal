import 'package:flutter_test/flutter_test.dart';
import 'package:paisapal/domain/merchant_key.dart';

void main() {
  test('case, spaces and punctuation do not matter', () {
    expect(merchantKey('SPICE COURT'), 'spicecourt');
    expect(merchantKey('Spice Court'), 'spicecourt');
    expect(merchantKey(' spice-court. '), 'spicecourt');
  });

  test('UPI ids keep their handle', () {
    expect(merchantKey('Metro@YBL'), 'metro@ybl');
    expect(merchantKey('metro@ybl'), merchantKey('METRO@ybl'));
  });

  test('different merchants stay different', () {
    expect(merchantKey('Spice Court'), isNot(merchantKey('Spice Garden')));
  });
}
