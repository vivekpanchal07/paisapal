import 'package:flutter_test/flutter_test.dart';
import 'package:paisapal/domain/shared.dart';

void main() {
  // Vivek added Aarav by name; Aarav has not joined yet.
  const before = SharedGroup(
    id: 'd1',
    name: 'Aarav',
    type: GroupType.direct,
    memberIds: ['vivek'],
    createdBy: 'vivek',
    memberInfo: {'vivek': (name: 'Vivek', upiId: null)},
    guests: {'g_aarav': (name: 'Aarav', email: null)},
  );

  // Aarav joined with the friend code and took over the guest.
  const after = SharedGroup(
    id: 'd1',
    name: 'Aarav',
    type: GroupType.direct,
    memberIds: ['vivek', 'aarav'],
    createdBy: 'vivek',
    memberInfo: {
      'vivek': (name: 'Vivek', upiId: null),
      'aarav': (name: 'Aarav S', upiId: 'aarav@ok'),
    },
    guests: {'g_aarav': (name: 'Aarav', email: null)},
    claims: {'g_aarav': 'aarav'},
  );

  test('a direct group is named after the other person', () {
    expect(before.isDirect, isTrue);
    expect(before.titleFor('vivek'), 'Aarav');
    // After joining, each side sees the other's own name.
    expect(after.titleFor('vivek'), 'Aarav S');
    expect(after.titleFor('aarav'), 'Vivek');
  });

  test('the other person, before and after joining', () {
    expect(before.otherThan('vivek')!.id, 'g_aarav');
    expect(after.otherThan('vivek')!.id, 'aarav');
    expect(after.otherThan('aarav')!.id, 'vivek');
    expect(before.directGuestId, 'g_aarav');
  });

  test('friendKey: a guest is known by group, a member by uid', () {
    expect(friendKey(before, 'g_aarav'), 'd1.g_aarav');
    // A claimed guest is the member who claimed them.
    expect(friendKey(after, 'g_aarav'), 'aarav');
    expect(friendKey(after, 'vivek'), 'vivek');
  });

  test('a plain group keeps its own name', () {
    const goa = SharedGroup(
      id: 'goa',
      name: 'Goa trip',
      type: GroupType.group,
      memberIds: ['vivek'],
      createdBy: 'vivek',
    );
    expect(goa.isDirect, isFalse);
    expect(goa.titleFor('vivek'), 'Goa trip');
    expect(goa.directGuestId, isNull);
  });
}
