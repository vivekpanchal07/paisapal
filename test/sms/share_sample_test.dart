import 'package:flutter_test/flutter_test.dart';
import 'package:paisapal/sms/share_sample.dart';

void main() {
  test('numbers and IDs are hidden, the layout stays', () {
    expect(
      hideNumbers('Paid ₹1,250.50 to diya.s@okbank from XX4821. Ref 6345'),
      'Paid ₹1,111.11 to name@okbank from XX1111. Ref 1111',
    );
  });
}
