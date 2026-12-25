import 'package:flutter_test/flutter_test.dart';
import 'package:paisapal/core/money.dart';
import 'package:paisapal/domain/shared.dart';

void main() {
  final date = DateTime.utc(2026, 12, 23);

  SharedExpense expense(String paidBy, int rupees, Map<String, int> shares) =>
      SharedExpense(
        id: 'e${shares.hashCode}',
        groupId: 'g',
        title: 'x',
        amount: Money.rupees(rupees),
        date: date,
        paidBy: paidBy,
        shares: {
          for (final MapEntry(:key, :value) in shares.entries)
            key: Money.rupees(value),
        },
        splitMode: SplitMode.amount,
        createdBy: paidBy,
      );

  Settlement settle(
    String from,
    String to,
    int rupees, {
    bool deleted = false,
  }) => Settlement(
    id: 's',
    groupId: 'g',
    from: from,
    to: to,
    amount: Money.rupees(rupees),
    date: date,
    method: SettleMethod.upi,
    createdBy: from,
    deleted: deleted,
  );

  const goa = SharedGroup(
    id: 'g',
    name: 'Goa trip',
    type: GroupType.group,
    memberIds: ['vivek', 'aarav', 'kabir'],
    createdBy: 'vivek',
    memberInfo: {
      'vivek': (name: 'Vivek', upiId: 'vivek@ok'),
      'aarav': (name: 'Aarav', upiId: null),
      'kabir': (name: 'Kabir', upiId: null),
    },
    guests: {'g_diya': (name: 'Diya', email: 'diya@gmail.com')},
  );

  group('splitting a bill', () {
    final four = ['vivek', 'aarav', 'g_diya', 'kabir'];

    test('equal: ₹2,400 for four is ₹600 each (the design)', () {
      final r = splitBill(
        total: Money.rupees(2400),
        mode: SplitMode.equal,
        people: four,
      );
      expect(r.shares!.values, everyElement(Money.rupees(600)));
    });

    test('equal with uneven paise still adds up', () {
      final r = splitBill(
        total: Money.rupees(100),
        mode: SplitMode.equal,
        people: ['a', 'b', 'c'],
      );
      expect(r.shares, {
        'a': const Money(3334),
        'b': const Money(3333),
        'c': const Money(3333),
      });
    });

    test('by amount must add up to the bill', () {
      final ok = splitBill(
        total: Money.rupees(1000),
        mode: SplitMode.amount,
        people: ['a', 'b'],
        inputs: {'a': 70000, 'b': 30000},
      );
      expect(ok.shares!['a'], Money.rupees(700));
      final bad = splitBill(
        total: Money.rupees(1000),
        mode: SplitMode.amount,
        people: ['a', 'b'],
        inputs: {'a': 70000, 'b': 20000},
      );
      expect(bad.problem, SplitProblem.amountsDoNotAddUp);
    });

    test('by percent must add up to 100', () {
      final ok = splitBill(
        total: const Money(99999),
        mode: SplitMode.percent,
        people: ['a', 'b', 'c'],
        inputs: {'a': 50, 'b': 30, 'c': 20},
      );
      final sum = ok.shares!.values.fold(0, (s, m) => s + m.paise);
      expect(sum, 99999);
      expect(
        splitBill(
          total: Money.rupees(100),
          mode: SplitMode.percent,
          people: ['a', 'b'],
          inputs: {'a': 50, 'b': 40},
        ).problem,
        SplitProblem.percentNot100,
      );
    });

    test('by shares', () {
      final r = splitBill(
        total: Money.rupees(1000),
        mode: SplitMode.shares,
        people: ['a', 'b', 'c'],
        inputs: {'a': 2, 'b': 1, 'c': 1},
      );
      expect(r.shares!['a'], Money.rupees(500));
      expect(
        splitBill(
          total: Money.rupees(10),
          mode: SplitMode.shares,
          people: ['a'],
          inputs: {'a': 0},
        ).problem,
        SplitProblem.noShares,
      );
    });

    test('nobody to split with', () {
      expect(
        splitBill(
          total: Money.rupees(10),
          mode: SplitMode.equal,
          people: [],
        ).problem,
        SplitProblem.noPeople,
      );
    });
  });

  group('balances', () {
    test('the payer gets back everyone else\'s share', () {
      final b = balances(goa, [
        expense('vivek', 2400, {
          'vivek': 600,
          'aarav': 600,
          'g_diya': 600,
          'kabir': 600,
        }),
      ], []);
      expect(b['vivek'], Money.rupees(1800));
      expect(b['aarav'], Money.rupees(-600));
      expect(b['g_diya'], Money.rupees(-600));
      expect(b.values.fold(0, (s, m) => s + m.paise), 0);
    });

    test('settling up moves the balances back', () {
      final b = balances(
        goa,
        [
          expense('vivek', 2400, {
            'vivek': 600,
            'aarav': 600,
            'g_diya': 600,
            'kabir': 600,
          }),
        ],
        [
          settle('aarav', 'vivek', 600),
          settle('kabir', 'vivek', 100, deleted: true),
        ],
      );
      expect(b['aarav'], Money.zero);
      expect(b['vivek'], Money.rupees(1200));
      expect(b['kabir'], Money.rupees(-600));
    });

    test('deleted expenses are left out', () {
      final e = expense('vivek', 1000, {'vivek': 500, 'aarav': 500});
      final gone = SharedExpense(
        id: e.id,
        groupId: e.groupId,
        title: e.title,
        amount: e.amount,
        date: e.date,
        paidBy: e.paidBy,
        shares: e.shares,
        splitMode: e.splitMode,
        createdBy: e.createdBy,
        deleted: true,
      );
      expect(balances(goa, [gone], []).values.every((m) => m.isZero), isTrue);
    });

    test('a claimed guest counts as the member who claimed them', () {
      final claimed = SharedGroup(
        id: goa.id,
        name: goa.name,
        type: goa.type,
        memberIds: [...goa.memberIds, 'diya'],
        createdBy: goa.createdBy,
        memberInfo: {...goa.memberInfo, 'diya': (name: 'Diya', upiId: null)},
        guests: goa.guests,
        claims: const {'g_diya': 'diya'},
      );
      final b = balances(
        claimed,
        [
          expense('vivek', 1000, {'vivek': 500, 'g_diya': 500}),
        ],
        [settle('diya', 'vivek', 200)],
      );
      expect(b['diya'], Money.rupees(-300));
      expect(b.containsKey('g_diya'), isFalse);
      expect(claimed.people.map((p) => p.id), isNot(contains('g_diya')));
      expect(claimed.nameOf('g_diya'), 'Diya');
    });
  });

  group('simplifying debts', () {
    test('fewest payments that make everyone even', () {
      final t = simplifyDebts({
        'vivek': Money.rupees(1240),
        'aarav': Money.rupees(-840),
        'g_diya': Money.rupees(-400),
        'kabir': Money.zero,
      });
      expect(t, [
        Transfer('aarav', 'vivek', Money.rupees(840)),
        Transfer('g_diya', 'vivek', Money.rupees(400)),
      ]);
    });

    test('a chain collapses: A owes B, B owes C → A pays C', () {
      final b = balances(
        const SharedGroup(
          id: 'g',
          name: 'x',
          type: GroupType.group,
          memberIds: ['a', 'b', 'c'],
          createdBy: 'a',
        ),
        [
          expense('b', 100, {'a': 100}),
          expense('c', 100, {'b': 100}),
        ],
        [],
      );
      expect(simplifyDebts(b), [Transfer('a', 'c', Money.rupees(100))]);
    });

    test('everyone even: nothing to pay', () {
      expect(simplifyDebts({'a': Money.zero, 'b': Money.zero}), isEmpty);
    });

    test('the payments always clear every balance', () {
      final start = {
        'a': const Money(12345),
        'b': const Money(-5000),
        'c': const Money(-7000),
        'd': const Money(-345),
      };
      final left = {for (final e in start.entries) e.key: e.value.paise};
      for (final t in simplifyDebts(start)) {
        left[t.from] = left[t.from]! + t.amount.paise;
        left[t.to] = left[t.to]! - t.amount.paise;
      }
      expect(left.values, everyElement(0));
    });
  });

  test('guests matching an email, ignoring case', () {
    expect(goa.guestsMatching('Diya@Gmail.com').single.name, 'Diya');
    expect(goa.guestsMatching('other@gmail.com'), isEmpty);
  });

  test('invite codes avoid look-alike letters', () {
    var i = 0;
    final code = inviteCode((max) => (i++ * 7) % max);
    expect(code, hasLength(6));
    expect(code, isNot(matches(RegExp('[01OIL]'))));
  });
}
