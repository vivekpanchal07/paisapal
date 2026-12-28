import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paisapal/app/app.dart';
import 'package:paisapal/core/money.dart';
import 'package:paisapal/data/database.dart';
import 'package:paisapal/data/drift_repositories.dart';
import 'package:paisapal/domain/repositories.dart';
import 'package:paisapal/domain/shared.dart';
import 'package:paisapal/domain/shared_repositories.dart';

import '../fakes.dart';
import '../shared_fakes.dart';

// Live queries are never awaited here (they hang under the test clock).
void main() {
  late AppDatabase db;
  late InMemoryShared shared;
  late FakeLaunchers launchers;

  const goa = SharedGroup(
    id: 'goa',
    name: 'Goa trip',
    type: GroupType.group,
    memberIds: ['vivek', 'aarav', 'kabir'],
    createdBy: 'vivek',
    memberInfo: {
      'vivek': (name: 'Vivek', upiId: 'vivek@ok'),
      'aarav': (name: 'Aarav', upiId: 'aarav@ok'),
      'kabir': (name: 'Kabir', upiId: 'kabir@okaxis'),
    },
    guests: {'g_diya': (name: 'Diya', email: 'diya@gmail.com')},
  );

  SharedExpense bill(String id, String paidBy, Map<String, int> shares) =>
      SharedExpense(
        id: id,
        groupId: 'goa',
        title: 'Hotel',
        amount: Money(shares.values.fold(0, (a, b) => a + b)),
        date: DateTime.utc(2026, 12, 22),
        paidBy: paidBy,
        shares: {for (final e in shares.entries) e.key: Money(e.value)},
        splitMode: SplitMode.amount,
        createdBy: paidBy,
      );

  setUp(() {
    db = memoryDatabase();
    shared = InMemoryShared(uid: 'vivek');
    launchers = FakeLaunchers();
  });
  tearDown(() => db.close());

  Future<void> open(
    WidgetTester tester,
    String route, {
    SignedInUser? user = vivek,
    FakeProfile? profile,
    double textScale = 1.0,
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
          launchers: launchers,
          profile:
              profile ??
              FakeProfile(const Profile(name: 'Vivek', upiId: 'vivek@ok')),
        ),
        child: const PaisaPalApp(),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() => tester.pumpWidget(const SizedBox()));
  }

  Future<void> scrollTo(WidgetTester tester, Finder f) => tester
      .scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);

  /// Scrolls the top page's list. A pushed page has the Split tab's list
  /// under it, which comes first.
  Future<void> scrollTop(WidgetTester tester, Finder f) async {
    await tester.dragUntilVisible(
      f,
      find.byType(ListView).last,
      const Offset(0, -200),
    );
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
  }

  testWidgets('signed out, the Split tab asks to sign in', (tester) async {
    await open(tester, '/split', user: null, profile: FakeProfile());
    expect(find.text('Split bills with friends'), findsOneWidget);
    expect(
      find.textContaining('Only bills you split are shared.'),
      findsOneWidget,
    );

    await scrollTo(tester, find.text('Continue with Google'));
    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();
    // A new account is asked for the name friends see.
    expect(find.text('Your details'), findsOneWidget);
    expect(find.text('Name your friends see'), findsOneWidget);
  });

  testWidgets('friends and groups: who owes whom, in words', (tester) async {
    shared.seedGroup(goa);
    // I paid ₹3,000 split three ways; Kabir paid ₹900 for me and him.
    shared.seedExpense(
      bill('e1', 'vivek', {'vivek': 100000, 'aarav': 100000, 'kabir': 100000}),
    );
    shared.seedExpense(bill('e2', 'kabir', {'vivek': 45000, 'kabir': 45000}));
    await open(tester, '/split');

    expect(find.text('Overall, you get back'), findsOneWidget);
    // Aarav owes 1,000; I owe Kabir 450 less the 1,000 he owes me = he owes 550.
    expect(find.text('owes you ₹1,000'), findsOneWidget);
    expect(find.text('owes you ₹550'), findsOneWidget);
    expect(find.text('Goa trip'), findsOneWidget);
    expect(find.text('get ₹1,550'), findsOneWidget);

    await tester.tap(find.text('Remind').first);
    await tester.pumpAndSettle();
    expect(launchers.opened.single, contains('you owe me ₹1,000 for Goa trip'));
    expect(launchers.opened.single, contains('vivek@ok'));
  });

  testWidgets('a new group gets a code to share on WhatsApp', (tester) async {
    await open(tester, '/split/new-group');
    await tester.enterText(find.byType(TextField).first, 'Flat 302');
    await tester.pumpAndSettle();
    await scrollTo(tester, find.text('Create group'));
    await tester.tap(find.text('Create group'));
    await tester.pumpAndSettle();

    expect(find.text('People and invite'), findsOneWidget);
    expect(find.text('K7M2Q0'), findsOneWidget);
    await scrollTo(tester, find.text('Invite on WhatsApp'));
    await tester.tap(find.text('Invite on WhatsApp'));
    await tester.pumpAndSettle();
    expect(launchers.opened.single, contains('K7M2Q0'));
    expect(shared.groups.values.single.name, 'Flat 302');
  });

  testWidgets('joining with a code, then "Is this you?"', (tester) async {
    const diya = SignedInUser(
      uid: 'diya',
      email: 'diya@gmail.com',
      emailVerified: true,
      displayName: 'Diya',
    );
    shared = InMemoryShared(uid: 'diya');
    shared.seedGroup(goa);
    await shared.createInvite('goa');
    await open(tester, '/split/join', user: diya);

    await tester.enterText(find.byType(TextField).first, 'k7m2q0');
    await tester.pumpAndSettle();
    expect(find.text('Goa trip'), findsOneWidget);
    await tester.tap(find.text('Join Goa trip'));
    await tester.pumpAndSettle();

    expect(find.text('Is this you?'), findsOneWidget);
    await tester.tap(find.text("Yes, I'm Diya"));
    await tester.pumpAndSettle();
    expect(shared.groups['goa']!.claims, {'g_diya': 'diya'});
    expect(shared.groups['goa']!.memberIds, contains('diya'));
  });

  testWidgets('splitting my own payment from the Sort screen', (tester) async {
    shared.seedGroup(goa);
    final now = DateTime.utc(2026, 12, 23, 9);
    final result = await DriftTransactionRepository(db).saveSms(
      sender: 'VM-BANK',
      body: 'Rs 2,400.00 debited from A/c XX4821 to SPICE COURT via UPI.',
      sentAt: now,
      receivedAt: now,
    ) as SmsPending;
    final txId = result.transaction.id;
    await open(tester, '/sort/$txId/split?category=Food');

    expect(find.text('Split the bill'), findsOneWidget);
    expect(find.text('₹2,400'), findsOneWidget);
    // Equal between the four people of Goa trip: ₹600 each.
    expect(find.text('₹600'), findsWidgets);
    await scrollTo(tester, find.text('Save split'));
    await tester.tap(find.text('Save split'));
    await tester.pumpAndSettle();

    final e = shared.expenses['goa']!.values.single;
    expect(e.paidBy, 'vivek');
    expect(e.shares.values.fold(0, (a, m) => a + m.paise), 240000);
    final row = await (db.select(
      db.transactions,
    )..where((t) => t.id.equals(txId))).getSingle();
    expect(row.mySharePaise, 60000);
    expect(row.sharedExpenseId, e.id);
  });

  testWidgets('recording that someone not on PaisaPal paid me', (tester) async {
    shared.seedGroup(goa);
    shared.seedExpense(bill('e1', 'vivek', {'vivek': 50000, 'g_diya': 50000}));
    await open(tester, '/split/group/goa');

    expect(find.text('pays you ₹500'), findsOneWidget);
    await tester.tap(find.text('Record'));
    await tester.pumpAndSettle();
    expect(find.text('Record from Diya'), findsOneWidget);
    await tester.tap(find.text('Diya paid me'));
    await tester.pumpAndSettle();

    final s = shared.settlements['goa']!.values.single;
    expect(s.from, 'g_diya');
    expect(s.to, 'vivek');
    expect(s.method, SettleMethod.cash);
    expect(find.text('Everyone is even.'), findsOneWidget);
  });

  // A one-to-one split with Aarav, who joined with the friend code.
  const withAarav = SharedGroup(
    id: 'd1',
    name: 'Aarav',
    type: GroupType.direct,
    memberIds: ['vivek', 'aarav'],
    createdBy: 'vivek',
    memberInfo: {
      'vivek': (name: 'Vivek', upiId: 'vivek@ok'),
      'aarav': (name: 'Aarav', upiId: 'aarav@ok'),
    },
    guests: {'g_aarav': (name: 'Aarav', email: null)},
    claims: {'g_aarav': 'aarav'},
  );

  testWidgets('adding a friend makes a one-to-one split with a code', (
    tester,
  ) async {
    await open(tester, '/split/add-friend?name=');
    expect(find.text('Add a friend'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Aarav');
    await tester.pumpAndSettle();
    await scrollTop(tester, find.text('Add Aarav'));
    await tester.tap(find.text('Add Aarav'));
    await tester.pumpAndSettle();

    final g = shared.groups.values.single;
    expect(g.type, GroupType.direct);
    expect(g.guests.values.single.name, 'Aarav');
    // The friend code names the guest, so joining takes them over.
    expect(shared.invites['K7M2Q0']!.guestId, g.directGuestId);
    expect(find.text('K7M2Q0'), findsOneWidget);

    await scrollTop(tester, find.text('Send code on WhatsApp'));
    await tester.tap(find.text('Send code on WhatsApp'));
    await tester.pumpAndSettle();
    expect(launchers.opened.single, contains('K7M2Q0'));

    await scrollTop(tester, find.text('Done'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Aarav · all even'), findsOneWidget);
    expect(
      find.text('Nothing split just between you two yet.'),
      findsOneWidget,
    );
  });

  testWidgets('a one-to-one friend is under Friends, with each place on '
      'their page', (tester) async {
    shared.seedGroup(goa);
    shared.seedGroup(withAarav);
    // Goa: I paid ₹3,000 for three. Just us: I paid ₹640 for both.
    shared.seedExpense(
      bill('e1', 'vivek', {'vivek': 100000, 'aarav': 100000, 'kabir': 100000}),
    );
    shared.seedExpense(
      SharedExpense(
        id: 'm1',
        groupId: 'd1',
        title: 'Movie tickets',
        amount: Money(64000),
        date: DateTime.utc(2026, 12, 23),
        paidBy: 'vivek',
        shares: {'vivek': Money(32000), 'g_aarav': Money(32000)},
        splitMode: SplitMode.equal,
        createdBy: 'vivek',
      ),
    );
    await open(tester, '/split');

    // ₹1,000 from Goa plus ₹320 from the two of us.
    expect(find.text('owes you ₹1,320'), findsOneWidget);
    // The one-to-one split is not listed as a group.
    expect(find.text('Goa trip'), findsOneWidget);
    expect(find.text('Aarav'), findsOneWidget);

    await tester.tap(find.text('Aarav'));
    await tester.pumpAndSettle();
    expect(find.text('Aarav · owes you'), findsOneWidget);
    expect(find.text('₹1,320'), findsOneWidget);
    expect(find.text('gets you ₹320'), findsOneWidget);
    expect(find.text('gets you ₹1,000'), findsOneWidget);
    await scrollTop(tester, find.text('Movie tickets'));
    expect(find.text('+₹320'), findsOneWidget);
    await scrollTop(tester, find.text('Add expense with Aarav'));

    // Recording a payment settles the one-to-one part. It is in the header,
    // so scroll back up.
    await tester.dragUntilVisible(
      find.text('Record payment'),
      find.byType(ListView).last,
      const Offset(0, 300),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Record payment'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aarav paid me'));
    await tester.pumpAndSettle();
    final s = shared.settlements['d1']!.values.single;
    expect(s.amount, Money(32000));
    expect(find.text('Aarav · owes you'), findsOneWidget);
    expect(find.text('₹1,000'), findsOneWidget);
  });

  testWidgets('a friend code joins as the friend, with no "Is this you?"', (
    tester,
  ) async {
    const aarav = SignedInUser(
      uid: 'aarav',
      email: 'aarav@gmail.com',
      emailVerified: true,
      displayName: 'Aarav',
    );
    shared = InMemoryShared(uid: 'aarav');
    shared.seedGroup(
      const SharedGroup(
        id: 'd1',
        name: 'Aarav',
        type: GroupType.direct,
        memberIds: ['vivek'],
        createdBy: 'vivek',
        memberInfo: {'vivek': (name: 'Vivek', upiId: 'vivek@ok')},
        guests: {'g_aarav': (name: 'Aarav', email: null)},
      ),
    );
    await shared.createInvite('d1');
    await open(tester, '/split/join', user: aarav);

    await tester.enterText(find.byType(TextField).first, 'K7M2Q0');
    await tester.pumpAndSettle();
    expect(
      find.text('wants to split bills with you, just the two of you'),
      findsOneWidget,
    );
    await tester.tap(find.text('Split with Vivek'));
    await tester.pumpAndSettle();

    expect(find.text('Is this you?'), findsNothing);
    expect(shared.groups['d1']!.claims, {'g_aarav': 'aarav'});
    expect(find.text('Vivek · all even'), findsOneWidget);
  });

  testWidgets('Split it offers friends and groups', (tester) async {
    shared.seedGroup(goa);
    shared.seedGroup(
      const SharedGroup(
        id: 'd2',
        name: 'Diya',
        type: GroupType.direct,
        memberIds: ['vivek'],
        createdBy: 'vivek',
        memberInfo: {'vivek': (name: 'Vivek', upiId: 'vivek@ok')},
        guests: {'g_diya2': (name: 'Diya', email: null)},
      ),
    );
    final now = DateTime.utc(2026, 12, 23, 9);
    final result = await DriftTransactionRepository(db).saveSms(
      sender: 'VM-BANK',
      body: 'Rs 640.00 debited from A/c XX4821 to PVR CINEMAS via UPI.',
      sentAt: now,
      receivedAt: now,
    ) as SmsPending;
    await open(tester, '/sort/${result.transaction.id}/split?category=Fun');

    expect(find.text('Friends'), findsOneWidget);
    expect(find.text('Groups'), findsOneWidget);
    // Friends come first: half each with Diya.
    expect(find.text('₹320'), findsWidgets);
    expect(find.text('Add someone not on PaisaPal'), findsNothing);
    await scrollTop(tester, find.text('Save split'));
    await tester.tap(find.text('Save split'));
    await tester.pumpAndSettle();
    final e = shared.expenses['d2']!.values.single;
    expect(e.shares, {'vivek': Money(32000), 'g_diya2': Money(32000)});
  });

  testWidgets('"Enter code" on the Split tab opens the code box', (
    tester,
  ) async {
    await open(tester, '/split');
    await tester.tap(find.text('Enter code'));
    await tester.pumpAndSettle();
    expect(find.text('Code from your friend'), findsOneWidget);
  });

  testWidgets('"Enter their code" on Add a friend opens the code box', (
    tester,
  ) async {
    await open(tester, '/split/add-friend?name=');
    await scrollTop(tester, find.text('Enter their code'));
    await tester.tap(find.text('Enter their code'));
    await tester.pumpAndSettle();
    expect(find.text('Code from your friend'), findsOneWidget);
  });

  testWidgets('archiving a group hides it, and Unarchive brings it back', (
    tester,
  ) async {
    // No bills: everyone is even.
    shared.seedGroup(goa);
    await open(tester, '/split/group/goa');
    await scrollTop(tester, find.text('Archive this group'));
    await tester.tap(find.text('Archive this group'));
    await tester.pumpAndSettle();
    expect(find.text('Archive Goa trip?'), findsOneWidget);
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();

    // Back on the Split tab, without it.
    expect(find.text('Goa trip'), findsNothing);
    await scrollTop(tester, find.text('Archived (1)'));
    await tester.tap(find.text('Archived (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Goa trip'), findsOneWidget);
    await tester.tap(find.text('Unarchive'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing archived.'), findsOneWidget);
  });

  testWidgets('a group with money owed cannot be archived', (tester) async {
    shared.seedGroup(goa);
    shared.seedExpense(bill('e1', 'vivek', {'vivek': 50000, 'aarav': 50000}));
    await open(tester, '/split/group/goa');
    await scrollTop(tester, find.text('Settle up first to archive'));
    final button = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Settle up first to archive'),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('an archived group comes back when a new bill is added', (
    tester,
  ) async {
    shared.seedGroup(goa);
    // Archived on 20 Dec; a bill dated 22 Dec came after.
    shared.seedExpense(bill('e1', 'vivek', {'vivek': 50000}));
    await open(
      tester,
      '/split',
      profile: FakeProfile(
        Profile(name: 'Vivek', archived: {'goa': DateTime.utc(2026, 12, 20)}),
      ),
    );
    expect(find.text('Goa trip'), findsOneWidget);
    expect(find.textContaining('Archived ('), findsNothing);
  });

  testWidgets('a bill in a group can be changed and deleted', (tester) async {
    shared.seedGroup(goa);
    shared.seedExpense(bill('e1', 'vivek', {'vivek': 50000, 'aarav': 50000}));
    await open(tester, '/split/group/goa');
    await tester.tap(find.text('Hotel'));
    await tester.pumpAndSettle();

    expect(find.text('Edit bill'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Hotel, 2 nights');
    await scrollTop(tester, find.text('Save changes'));
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    final e = shared.expenses['goa']!['e1']!;
    expect(e.title, 'Hotel, 2 nights');
    expect(e.amount, Money(100000));
    expect(e.createdBy, 'vivek');

    await tester.tap(find.text('Hotel, 2 nights'));
    await tester.pumpAndSettle();
    await scrollTop(tester, find.text('Delete this bill'));
    await tester.tap(find.text('Delete this bill'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(shared.expenses['goa']!['e1']!.deleted, isTrue);
    expect(find.text('No expenses yet.'), findsOneWidget);
  });

  testWidgets('Split screens survive 1.3x text', (tester) async {
    shared.seedGroup(goa);
    shared.seedExpense(bill('e1', 'vivek', {'vivek': 50000, 'aarav': 50000}));
    await open(tester, '/split', textScale: 1.3);
    expect(tester.takeException(), isNull);
    await scrollTop(tester, find.text('Goa trip'));
    await tester.tap(find.text('Goa trip'));
    await tester.pumpAndSettle();
    expect(find.text('Hotel'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
