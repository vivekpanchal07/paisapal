import 'package:flutter_test/flutter_test.dart';
import 'package:paisapal/core/money.dart';
import 'package:paisapal/data/database.dart';
import 'package:paisapal/data/drift_repositories.dart';
import 'package:paisapal/domain/models.dart';
import 'package:paisapal/domain/repositories.dart';

import '../fakes.dart';
import '../cash.dart';

/// Own categories, and changing payments after they were saved.
void main() {
  late AppDatabase db;
  late DriftCategoryRepository categories;
  late DriftTransactionRepository transactions;

  setUp(() {
    db = memoryDatabase();
    categories = DriftCategoryRepository(db);
    transactions = DriftTransactionRepository(db, clock: () => fakeNow);
  });
  tearDown(() => db.close());

  Future<Category> named(String name) async =>
      (await categories.active()).firstWhere((c) => c.name == name);

  group('categories', () {
    test('a new one goes at the end, once per name', () async {
      final gifts = await categories.add('  Gifts ');
      expect(gifts!.name, 'Gifts');
      expect((await categories.active()).last.name, 'Gifts');
      expect(await categories.add('gifts'), isNull);
      expect(await categories.add('FOOD'), isNull);
      expect(await categories.add('   '), isNull);
    });

    test(
      'the starting ones can be renamed, but not onto another name',
      () async {
        final food = await named('Food');
        expect(await categories.rename(food.id, 'Eating out'), isTrue);
        expect((await categories.active()).first.name, 'Eating out');
        expect(await categories.rename(food.id, 'travel'), isFalse);
        // Same name, other case: fine.
        expect(await categories.rename(food.id, 'EATING OUT'), isTrue);
      },
    );

    test('archived ones leave the list and come back', () async {
      final fun = await named('Fun');
      await categories.setArchived(fun.id, true);
      expect(
        (await categories.active()).map((c) => c.name),
        isNot(contains('Fun')),
      );
      final all = await categories.watchAll().first;
      expect(all.last.name, 'Fun');
      expect(all.last.archived, isTrue);
      await categories.setArchived(fun.id, false);
      expect((await categories.active()).map((c) => c.name), contains('Fun'));
    });

    test('counts the payments a rename would change', () async {
      final food = await named('Food');
      for (var i = 0; i < 3; i++) {
        await addCashExpense(
          db,
          amount: Money(10000),
          categoryId: food.id,
          whatFor: 'Chai',
          occurredAt: fakeNow,
        );
      }
      expect(await categories.paymentCount(food.id), 3);
      expect(await categories.paymentCount((await named('Bills')).id), 0);
    });
  });

  group('changing payments', () {
    test('a cash expense can be changed and deleted', () async {
      final food = await named('Food');
      final travel = await named('Travel');
      final tx = await addCashExpense(
        db,
        amount: Money(12000),
        categoryId: food.id,
        whatFor: 'Auto',
        occurredAt: fakeNow,
      );
      await transactions.editPayment(
        tx.id,
        accountId: await accountId(db),
        amount: Money(15000),
        whatFor: 'Auto to station',
        occurredAt: fakeNow,
        categoryId: travel.id,
      );
      final changed = (await transactions.byId(tx.id))!;
      expect(changed.amount, Money(15000));
      // Only my share counts, and for cash it is all of it.
      expect(changed.myShare, Money(15000));
      expect(changed.categoryName, 'Travel');
      expect(changed.merchant, 'Auto to station');

      await transactions.deletePayment(tx.id);
      expect(await transactions.byId(tx.id), isNull);
    });

    test('an SMS payment keeps its bank amount and is never deleted', () async {
      final result = await transactions.saveSms(
        sender: 'VM-BANK',
        body: 'Rs 2,400.00 debited from A/c XX4821 to SPICE COURT.',
        sentAt: fakeNow,
        receivedAt: fakeNow,
      ) as SmsPending;
      final id = result.transaction.id;
      await transactions.sortInto(id, (await named('Food')).id);
      await transactions.editPayment(
        id,
        accountId: await accountId(db),
        amount: Money(100),
        whatFor: 'x',
        occurredAt: fakeNow,
        categoryId: (await named('Bills')).id,
      );
      await transactions.deletePayment(id);
      final row = (await transactions.byId(id))!;
      expect(row.amount, Money(240000));
      expect(row.categoryName, 'Food');

      // A later change of category, and a note of my own.
      await transactions.sortInto(id, (await named('Fun')).id);
      await transactions.setNote(id, ' Birthday dinner ');
      final sorted = (await transactions.byId(id))!;
      expect(sorted.categoryName, 'Fun');
      expect(sorted.note, 'Birthday dinner');
      expect(sorted.status, TransactionStatus.sorted);
    });
  });
}
