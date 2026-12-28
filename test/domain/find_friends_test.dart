import 'package:flutter_test/flutter_test.dart';
import 'package:paisapal/core/money.dart';
import 'package:paisapal/data/firebase/email_key.dart';
import 'package:paisapal/domain/shared.dart';

void main() {
  test('one key per email, whatever the capitals or spaces', () {
    // The known SHA-256 of "abc@example.com", as the cloud rules make it.
    const key =
        '9eceb13483d7f187ec014fd6d4854d1420cfc634328af85f51d0323ba8622e21';
    expect(emailKey('abc@example.com'), key);
    expect(emailKey(' ABC@Example.com '), key);
    expect(emailKey('abc@example.com'), isNot(emailKey('abd@example.com')));
  });

  test('a friend found on PaisaPal is the same friend in every group', () {
    SharedGroup g(String id, String guest, Map<String, String> uids) =>
        SharedGroup(
          id: id,
          name: id,
          type: GroupType.group,
          memberIds: const ['vivek'],
          createdBy: 'vivek',
          guests: {guest: (name: 'Aarav', email: 'aarav@gmail.com')},
          guestUids: uids,
        );
    expect(friendKey(g('a', 'g_1', {'g_1': 'aarav'}), 'g_1'), 'aarav');
    expect(friendKey(g('b', 'g_2', {'g_2': 'aarav'}), 'g_2'), 'aarav');
    expect(friendKey(g('c', 'g_3', const {}), 'g_3'), 'c.g_3');
  });

  test('bills waiting counts what they paid or share, not deleted ones', () {
    SharedExpense e(String paidBy, List<String> who, {bool deleted = false}) =>
        SharedExpense(
          id: '$paidBy$who$deleted',
          groupId: 'g',
          title: '',
          amount: Money(100),
          date: DateTime.utc(2026),
          paidBy: paidBy,
          shares: {for (final p in who) p: Money(1)},
          splitMode: SplitMode.equal,
          createdBy: 'vivek',
          deleted: deleted,
        );
    expect(
      billsWith([
        e('vivek', ['vivek', 'g_1']),
        e('g_1', ['vivek']),
        e('vivek', ['vivek']),
        e('vivek', ['g_1'], deleted: true),
      ], 'g_1'),
      2,
    );
  });
}
