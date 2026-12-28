import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paisapal/app/app.dart';
import 'package:paisapal/core/money.dart';
import 'package:paisapal/data/database.dart';
import 'package:paisapal/domain/shared.dart';
import 'package:paisapal/domain/shared_repositories.dart';

import '../fakes.dart';
import '../shared_fakes.dart';

/// Designs 37 to 41: find by email, requests, Add people, Friends can find me.
void main() {
  late AppDatabase db;
  late InMemoryShared shared;
  late FakeFriends friends;
  late FakeProfile profile;

  const aarav = FoundFriend(
    uid: 'aarav',
    name: 'Aarav Sharma',
    email: 'aarav@gmail.com',
  );

  // Meera added me with my email, and split a bill with me.
  const fromMeera = SharedGroup(
    id: 'm1',
    name: 'Vivek',
    type: GroupType.direct,
    memberIds: ['meera'],
    createdBy: 'meera',
    memberInfo: {'meera': (name: 'Meera', upiId: null)},
    guests: {'g_me': (name: 'Vivek', email: 'vivek@gmail.com')},
  );
  const meeraAsks = FriendRequest(
    box: 'vivek',
    groupId: 'm1',
    groupName: 'Vivek',
    isDirect: true,
    guestId: 'g_me',
    fromUid: 'meera',
    fromName: 'Meera',
    fromEmail: 'meera@gmail.com',
    bills: 2,
  );

  setUp(() {
    db = memoryDatabase();
    shared = InMemoryShared(uid: 'vivek');
    friends = FakeFriends(shared, people: {'aarav@gmail.com': aarav});
    profile = FakeProfile(const Profile(name: 'Vivek', upiId: 'vivek@ok'));
  });
  tearDown(() => db.close());

  Future<void> open(
    WidgetTester tester,
    String route, {
    double textScale = 1,
    SignedInUser? user = vivek,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: testOverrides(
          db: db,
          start: route,
          user: user,
          shared: shared,
          friends: friends,
          profile: profile,
        ),
        child: const PaisaPalApp(),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() => tester.pumpWidget(const SizedBox()));
  }

  Future<void> tap(WidgetTester tester, String label) async {
    // Lists build only what is near the screen.
    if (find.text(label).evaluate().isEmpty) {
      await tester.dragUntilVisible(
        find.text(label),
        find.byType(ListView).last,
        const Offset(0, -200),
      );
    }
    await tester.ensureVisible(find.text(label).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.descendant(
    of: find
        .ancestor(
          of: find.textContaining(label, findRichText: true),
          matching: find.byType(Column),
        )
        .first,
    matching: find.byType(TextField),
  );

  testWidgets('a friend found by email gets a request and bills can start', (
    tester,
  ) async {
    await open(tester, '/split/add-friend');
    await tester.enterText(find.byType(TextField), 'Aarav@Gmail.com');
    await tap(tester, 'Find');
    expect(find.text('Found on PaisaPal'), findsOneWidget);
    expect(find.text('Aarav Sharma'), findsOneWidget);
    await tap(tester, 'Add Aarav');

    final g = shared.groups.values.single;
    expect(g.isDirect, isTrue);
    expect(g.guests.values.single, (
      name: 'Aarav Sharma',
      email: 'aarav@gmail.com',
    ));
    expect(g.guestUids.values.single, 'aarav');
    expect(friends.sent, {'${g.id}.${g.directGuestId}': 0});
    expect(find.text('Aarav Sharma · all even'), findsOneWidget);

    // The request carries how many bills are waiting.
    shared.seedExpense(
      SharedExpense(
        id: 'e1',
        groupId: g.id,
        title: 'Lunch',
        amount: Money(20000),
        date: DateTime.utc(2026, 12, 23),
        paidBy: 'vivek',
        shares: {'vivek': Money(10000), g.directGuestId!: Money(10000)},
        splitMode: SplitMode.equal,
        createdBy: 'vivek',
      ),
    );
    await tester.pumpAndSettle();
    expect(friends.sent.values.single, 1);
  });

  testWidgets('no one has the email: add by name, linked to the email', (
    tester,
  ) async {
    await open(tester, '/split/add-friend');
    await tester.enterText(find.byType(TextField), 'kabir@gmail.com');
    await tap(tester, 'Find');
    expect(find.text('No one found with this email'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Kabir');
    await tester.pumpAndSettle();
    await tap(tester, 'Add Kabir without an account');

    final g = shared.groups.values.single;
    expect(g.guests.values.single, (name: 'Kabir', email: 'kabir@gmail.com'));
    expect(g.guestUids, isEmpty);
    // Waiting for them under the email, for when they sign in.
    expect(friends.sent, hasLength(1));
  });

  testWidgets('says why when the email is wrong, mine, or offline', (
    tester,
  ) async {
    await open(tester, '/split/add-friend');
    await tester.enterText(find.byType(TextField), 'aarav');
    await tap(tester, 'Find');
    expect(
      find.text('That does not look like an email address.'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField), 'vivek@gmail.com');
    await tap(tester, 'Find');
    expect(find.text('That is your own email.'), findsOneWidget);
    friends.offline = true;
    await tester.enterText(find.byType(TextField), 'aarav@gmail.com');
    await tap(tester, 'Find');
    expect(find.textContaining('Could not look.'), findsOneWidget);
    expect(find.text('No one found with this email'), findsNothing);
  });

  testWidgets('another email clears the answer for the last one', (
    tester,
  ) async {
    await open(tester, '/split/add-friend');
    await tester.enterText(find.byType(TextField), 'aarav@gmail.com');
    await tap(tester, 'Find');
    await tester.enterText(find.byType(TextField), 'diya@gmail.com');
    await tester.pumpAndSettle();
    expect(find.text('Aarav Sharma'), findsNothing);
    expect(find.text('Add Aarav'), findsNothing);
  });

  testWidgets('adding a friend I already have opens them, no second split', (
    tester,
  ) async {
    shared.seedGroup(
      const SharedGroup(
        id: 'd1',
        name: 'Aarav',
        type: GroupType.direct,
        memberIds: ['vivek', 'aarav'],
        createdBy: 'vivek',
        memberInfo: {
          'vivek': (name: 'Vivek', upiId: null),
          'aarav': (name: 'Aarav', upiId: null),
        },
        guests: {'g_a': (name: 'Aarav', email: null)},
        claims: {'g_a': 'aarav'},
      ),
    );
    await open(tester, '/split/add-friend');
    await tester.enterText(find.byType(TextField), 'aarav@gmail.com');
    await tap(tester, 'Find');
    await tap(tester, 'Add Aarav');
    expect(shared.groups, hasLength(1));
    expect(find.text('Aarav · all even'), findsOneWidget);
  });

  testWidgets('adding someone who already added me accepts their request', (
    tester,
  ) async {
    shared.seedGroup(fromMeera);
    friends.requests = [meeraAsks];
    await open(tester, '/split/add-friend');
    await tester.enterText(find.byType(TextField), 'meera@gmail.com');
    await tap(tester, 'Find');
    await tester.enterText(find.byType(TextField).last, 'Meera');
    await tester.pumpAndSettle();
    await tap(tester, 'Add Meera without an account');
    expect(shared.groups, hasLength(1));
    expect(shared.groups['m1']!.claims, {'g_me': 'vivek'});
  });

  testWidgets('a request shows who and how many bills; Accept joins', (
    tester,
  ) async {
    shared.seedGroup(fromMeera);
    friends.requests = [meeraAsks];
    await open(tester, '/split');
    expect(find.text('Meera added you as a friend'), findsOneWidget);
    expect(
      find.text(
        'meera@gmail.com · 2 bills waiting. Accept only if you know them.',
      ),
      findsOneWidget,
    );
    await tap(tester, 'Accept');
    expect(shared.groups['m1']!.memberIds, ['meera', 'vivek']);
    expect(shared.groups['m1']!.claims, {'g_me': 'vivek'});
    expect(find.text('Meera added you as a friend'), findsNothing);
    expect(find.text('Meera'), findsOneWidget);
  });

  testWidgets('Not now hides a group request and joins nothing', (
    tester,
  ) async {
    friends.requests = const [
      FriendRequest(
        box: 'vivek',
        groupId: 'goa',
        groupName: 'Goa trip',
        isDirect: false,
        guestId: 'g_me',
        fromName: 'Meera',
        fromEmail: 'meera@gmail.com',
      ),
    ];
    await open(tester, '/split');
    expect(find.text('Meera added you to Goa trip'), findsOneWidget);
    expect(
      find.text('meera@gmail.com. Accept only if you know them.'),
      findsOneWidget,
    );
    await tap(tester, 'Not now');
    expect(find.text('Meera added you to Goa trip'), findsNothing);
    expect(friends.dismissed, ['goa']);
    expect(shared.groups, isEmpty);
  });

  testWidgets('a request that fails stays, and says so', (tester) async {
    shared.seedGroup(fromMeera);
    friends
      ..requests = [meeraAsks]
      ..offline = true;
    await open(tester, '/split');
    await tap(tester, 'Accept');
    expect(
      find.text('That did not work. Try again in a moment.'),
      findsOneWidget,
    );
    expect(find.text('Accept'), findsOneWidget);
  });

  testWidgets('new group: friends, someone found and someone by name', (
    tester,
  ) async {
    // Kabir is a friend added with an email, not on PaisaPal.
    shared.seedGroup(
      const SharedGroup(
        id: 'd1',
        name: 'Kabir',
        type: GroupType.direct,
        memberIds: ['vivek'],
        createdBy: 'vivek',
        memberInfo: {'vivek': (name: 'Vivek', upiId: null)},
        guests: {'g_k': (name: 'Kabir', email: 'kabir@gmail.com')},
      ),
    );
    await open(tester, '/split/new-group');
    await tester.enterText(find.byType(TextField).first, 'Goa trip');
    await tap(tester, '+ Add people');
    expect(find.text('Your friends'), findsOneWidget);
    await tap(tester, 'Kabir');
    expect(find.text('Add 1 person'), findsOneWidget);

    await tester.enterText(
      field('Someone new: their Google email').last,
      'aarav@gmail.com',
    );
    await tap(tester, 'Find');
    expect(find.text('Aarav Sharma'), findsOneWidget);

    await tap(tester, 'No email? Add by name only');
    await tester.enterText(find.byType(TextField).first, 'Riya');
    await tester.pumpAndSettle();
    await tap(tester, 'Add Riya');
    await tap(tester, 'Add 3 people');

    await tap(tester, 'Create group');
    final g = shared.groups.values.singleWhere((g) => !g.isDirect);
    expect(g.guests.values.map((x) => x.name), [
      'Kabir',
      'Aarav Sharma',
      'Riya',
    ]);
    expect(g.guestUids.values, ['aarav']);
    // Kabir and Aarav can be asked; Riya has no email.
    expect(friends.sent.keys.where((k) => k.startsWith(g.id)), hasLength(2));
    expect(find.text('Request sent · a•••@gmail.com'), findsOneWidget);

    // Opened again, people already in it are not offered.
    await tap(tester, '+ Add people');
    expect(find.text('Your friends'), findsNothing);
  });

  testWidgets('changing a wrong email takes the request back', (tester) async {
    shared.seedGroup(
      const SharedGroup(
        id: 'd1',
        name: 'Kabir',
        type: GroupType.direct,
        memberIds: ['vivek'],
        createdBy: 'vivek',
        memberInfo: {'vivek': (name: 'Vivek', upiId: null)},
        guests: {'g_k': (name: 'Kabir', email: 'wrong@gmail.com')},
      ),
    );
    await open(tester, '/split/add-friend?group=d1');
    await tester.enterText(find.byType(TextField).last, 'kabir@gmail.com');
    await tap(tester, 'Save');
    expect(friends.withdrawn, ['d1.g_k']);
    // And a new one goes to the right email.
    expect(friends.sent, {'d1.g_k': 0});
  });

  testWidgets('Friends can find me: on at first, and off removes me', (
    tester,
  ) async {
    await open(tester, '/settings');
    expect(profile.listedAs, 'Vivek');
    final tile = find.widgetWithText(SwitchListTile, 'Friends can find me');
    await tester.scrollUntilVisible(
      tile,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(tile).value, isTrue);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(tile).value, isFalse);
    expect(profile.listedAs, isNull);
    expect(profile.profile!.name, 'Vivek');
  });

  testWidgets('the new screens survive 1.3x text', (tester) async {
    friends.requests = [meeraAsks];
    await open(tester, '/split', textScale: 1.3);
    expect(tester.takeException(), isNull);
    await tap(tester, 'Add friend');
    await tester.enterText(find.byType(TextField), 'kabir@gmail.com');
    await tap(tester, 'Find');
    expect(tester.takeException(), isNull);
  });
}
