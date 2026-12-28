import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paisapal/app/app.dart';
import 'package:paisapal/app/providers.dart';
import 'package:paisapal/data/database.dart';
import 'package:paisapal/data/drift_repositories.dart';
import 'package:paisapal/domain/models.dart';
import 'package:paisapal/platform/platform_bridge.dart';

import '../fakes.dart';

class _Bridge extends PlatformBridge {
  bool access = false;
  List<String>? chosen;

  @override
  Future<bool> notificationAccess() async => access;
  @override
  Future<List<String>?> chosenApps() async => chosen;
  @override
  Future<void> chooseApps(List<String> packages) async => chosen = packages;
  @override
  Future<List<String>> installedApps(List<String> packages) async => [
    'com.axis.mobile',
    'com.phonepe.app',
    'com.google.android.gm',
  ];
}

/// Designs 47 to 49.
void main() {
  late AppDatabase db;
  late _Bridge bridge;

  Future<void> open(WidgetTester tester, String start) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...testOverrides(db: db, start: start, phoneAnswers: false),
          platformBridgeProvider.overrideWithValue(bridge),
        ],
        child: const PaisaPalApp(),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() => tester.pumpWidget(const SizedBox()));
  }

  // Not a watched list: waiting for a stream freezes a widget test.
  Future<List<TransactionRow>> waiting() async => [
    for (final t in await db.select(db.transactions).get())
      if (t.status == TransactionStatus.pending) t,
  ];

  setUp(() {
    db = memoryDatabase();
    bridge = _Bridge();
  });
  tearDown(() => db.close());

  testWidgets('without access it explains how, and chooses nothing', (
    tester,
  ) async {
    await open(tester, '/app-notifications');
    expect(find.text('What PaisaPal reads'), findsOneWidget);
    expect(find.text('Switch is grey or blocked?'), findsOneWidget);
    expect(find.text('Your bank apps'), findsNothing);
    expect(bridge.chosen, isNull);
  });

  testWidgets('with access: bank apps start on, the others off', (
    tester,
  ) async {
    bridge.access = true;
    await open(tester, '/app-notifications');
    expect(find.text('No payment read yet'), findsOneWidget);
    expect(find.text('HDFC Bank'), findsNothing);
    expect(bridge.chosen, ['com.axis.mobile']);

    await tester.tap(find.text('PhonePe'));
    await tester.pumpAndSettle();
    expect(bridge.chosen, ['com.axis.mobile', 'com.phonepe.app']);
    await tester.tap(find.text('Axis Bank'));
    await tester.pumpAndSettle();
    expect(bridge.chosen, ['com.phonepe.app']);
    await tester.tap(find.text('Gmail'));
    await tester.pumpAndSettle();
    expect(bridge.chosen, ['com.phonepe.app', 'com.google.android.gm']);
  });

  testWidgets('a payment counted once can be undone and put back', (
    tester,
  ) async {
    final txs = DriftTransactionRepository(db, clock: () => fakeNow);
    await txs.saveSms(
      sender: 'com.axis.mobile',
      body: 'Rs 640.00 debited from your account.',
      sentAt: fakeNow,
      receivedAt: fakeNow,
      source: MessageSource.notification,
      app: 'com.axis.mobile',
    );
    final later = fakeNow.add(const Duration(minutes: 1));
    await txs.saveSms(
      sender: 'VM-BANK',
      body: 'INR 640.00 debited to FRESH BASKET',
      sentAt: later,
      receivedAt: later,
    );
    final tx = (await waiting()).single;
    final food = (await DriftCategoryRepository(db).active()).first;
    await txs.sortInto(tx.id, food.id);

    await open(tester, '/payment/${tx.id}');
    expect(find.text('Axis Bank app'), findsOneWidget);
    expect(find.text('SMS'), findsOneWidget);
    expect(find.text('Same amount, 1 minute apart.'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Now two payments'), findsOneWidget);
    expect(find.text('The one from SMS is waiting in Sort.'), findsOneWidget);
    expect(await waiting(), hasLength(1));

    await tester.tap(find.text('Count once'));
    await tester.pumpAndSettle();
    expect(find.text('Counted once'), findsOneWidget);
    expect(await waiting(), isEmpty);
  });
}
