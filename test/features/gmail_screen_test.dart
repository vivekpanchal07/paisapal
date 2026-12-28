import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paisapal/app/app.dart';
import 'package:paisapal/app/gmail_providers.dart';
import 'package:paisapal/domain/bank_mail.dart';

import '../fakes.dart';
import '../shared_fakes.dart';

class _Mail implements BankMailRepository {
  bool access = false;
  BankMailException? error;

  @override
  Future<bool> askAccess() async => access;

  @override
  Future<List<BankMail>> payments(
    List<String> senders,
    DateTime since, {
    bool ask = false,
  }) async => error == null ? const [] : throw error!;
}

/// Designs 50 to 52.
void main() {
  testWidgets('turn on, check, switch a bank off, turn off', (tester) async {
    tester.view.physicalSize = const Size(390, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = memoryDatabase();
    addTearDown(db.close);
    final mail = _Mail();
    final store = FakeGmailSettings();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...testOverrides(
            db: db,
            start: '/settings',
            user: vivek,
            gmail: store,
          ),
          bankMailRepositoryProvider.overrideWithValue(mail),
        ],
        child: const PaisaPalApp(),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() => tester.pumpWidget(const SizedBox()));

    await tester.tap(find.text('Gmail'));
    await tester.pumpAndSettle();
    expect(find.text('Google will show a warning'), findsOneWidget);
    expect(find.text('Account: vivek@gmail.com'), findsOneWidget);

    await tester.tap(find.text('Allow Gmail'));
    await tester.pumpAndSettle();
    expect(find.text('Gmail stays off.'), findsOneWidget);
    expect(store.settings.on, isFalse);

    mail.access = true;
    await tester.tap(find.text('Allow Gmail'));
    await tester.pumpAndSettle();
    expect(find.text('Gmail is on'), findsOneWidget);
    expect(find.text('Last checked: today, 10:00'), findsOneWidget);

    mail.error = const BankMailException('Could not reach Gmail.');
    await tester.tap(find.text('Check now'));
    await tester.pumpAndSettle();
    expect(find.text('Could not reach Gmail.'), findsOneWidget);

    await tester.tap(find.text('slice'));
    await tester.pumpAndSettle();
    expect(store.settings.off, {'noreply@slice.bank.in'});

    await tester.tap(find.text('Turn off'));
    await tester.pumpAndSettle();
    expect(find.text('Allow Gmail'), findsOneWidget);
    expect(store.settings.on, isFalse);
  });
}
