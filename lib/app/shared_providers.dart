import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/money.dart';
import '../data/firebase/firebase_auth_repository.dart';
import '../data/firebase/firestore_profile_repository.dart';
import '../data/firebase/firestore_shared_repository.dart';
import '../data/shared_sync.dart';
import '../domain/shared.dart';
import '../domain/shared_repositories.dart';
import '../platform/launchers.dart';
import 'providers.dart';

/// Sign-in, profile and shared groups. The Firebase versions are made here
/// and nowhere else; tests replace these with in-memory ones.
final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => FirebaseAuthRepository(),
);

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => FirestoreProfileRepository(),
);

final sharedRepositoryProvider = Provider<SharedRepository>(
  (ref) => FirestoreSharedRepository(),
);

/// Opens UPI apps and WhatsApp. Tests replace it.
final launchersProvider = Provider<Launchers>((ref) => const Launchers());

/// Null when signed out.
final currentUserProvider = StreamProvider<SignedInUser?>(
  (ref) => ref.watch(authRepositoryProvider).watchUser(),
);

/// My profile, read again after signing in or saving details.
final profileProvider = FutureProvider<Profile?>((ref) {
  ref.watch(currentUserProvider);
  return ref.watch(profileRepositoryProvider).load();
});

final groupsProvider = StreamProvider<List<SharedGroup>>((ref) {
  final user = ref.watch(currentUserProvider).value;
  if (user == null) return Stream.value(const []);
  return ref.watch(sharedRepositoryProvider).watchGroups();
});

final groupProvider = StreamProvider.family<SharedGroup?, String>(
  (ref, id) => ref.watch(sharedRepositoryProvider).watchGroup(id),
);

final groupExpensesProvider =
    StreamProvider.family<List<SharedExpense>, String>(
      (ref, id) => ref.watch(sharedRepositoryProvider).watchExpenses(id),
    );

final groupSettlementsProvider =
    StreamProvider.family<List<Settlement>, String>(
      (ref, id) => ref.watch(sharedRepositoryProvider).watchSettlements(id),
    );

/// Where a group's own screens go back to: a one-to-one split lives on the
/// friend's page, a group on its group page.
String groupHome(SharedGroup g, String uid) {
  final other = g.isDirect ? g.otherThan(uid) : null;
  return other == null
      ? '/split/group/${g.id}'
      : '/split/friend/${friendKey(g, other.id)}';
}

/// Ids that are me in a group: my uid and guests I have taken over.
Set<String> myIdsIn(SharedGroup g, String uid) => {
  uid,
  for (final MapEntry(:key, :value) in g.claims.entries)
    if (value == uid) key,
};

/// One group's balances and the payments that would even it up.
class GroupSummary {
  const GroupSummary({
    required this.group,
    required this.balances,
    required this.transfers,
    required this.myBalance,
    required this.expenseCount,
    required this.myId,
    this.lastActivity,
  });

  final SharedGroup group;

  /// The newest bill or settle-up, if any. A bill after archiving brings the
  /// group back.
  final DateTime? lastActivity;

  /// personId → balance (positive: gets back).
  final Map<String, Money> balances;
  final List<Transfer> transfers;

  /// Positive: the group owes me. Negative: I owe.
  final Money myBalance;
  final int expenseCount;
  final String myId;
}

final groupSummaryProvider = Provider.family<AsyncValue<GroupSummary>, String>((
  ref,
  groupId,
) {
  final user = ref.watch(currentUserProvider).value;
  final group = ref.watch(groupProvider(groupId));
  final expenses = ref.watch(groupExpensesProvider(groupId));
  final settlements = ref.watch(groupSettlementsProvider(groupId));
  if (user == null) return const AsyncLoading();
  return switch ((group, expenses, settlements)) {
    (
      AsyncData(value: final g?),
      AsyncData(value: final e),
      AsyncData(value: final s),
    ) =>
      AsyncData(() {
        final b = balances(g, e, s);
        DateTime? last;
        for (final d in [
          for (final x in e) x.date,
          for (final x in s) x.date,
        ]) {
          if (last == null || d.isAfter(last)) last = d;
        }
        return GroupSummary(
          group: g,
          balances: b,
          transfers: simplifyDebts(b),
          myBalance: b[user.uid] ?? Money.zero,
          expenseCount: e.where((x) => !x.deleted).length,
          myId: user.uid,
          lastActivity: last,
        );
      }()),
    (AsyncError(:final error, :final stackTrace), _, _) ||
    (_, AsyncError(:final error, :final stackTrace), _) ||
    (
      _,
      _,
      AsyncError(:final error, :final stackTrace),
    ) => AsyncError(error, stackTrace),
    _ => const AsyncLoading(),
  };
});

/// One place a friend and I have money between us.
class FriendPart {
  const FriendPart({
    required this.groupId,
    required this.groupName,
    required this.amount,
    required this.isDirect,
    required this.people,
  });

  final String groupId;
  final String groupName;

  /// Positive: they owe me here.
  final Money amount;
  final bool isDirect;
  final int people;
}

/// What one friend and I stand at, across every group we share.
class FriendBalance {
  const FriendBalance({
    required this.key,
    required this.personId,
    required this.name,
    required this.balance,
    required this.groupId,
    this.upiId,
    this.isGuest = false,
    this.directGroupId,
    this.parts = const [],
  });

  /// [friendKey]: the same friend across groups.
  final String key;

  /// Their id in [groupId].
  final String personId;
  final String name;

  /// Positive: they owe me. Negative: I owe them.
  final Money balance;

  /// A group to settle in: the one-to-one split if it has money in it, else
  /// the group with the biggest amount between us.
  final String groupId;
  final String? upiId;
  final bool isGuest;

  /// Our one-to-one split, if there is one.
  final String? directGroupId;

  /// Where [balance] comes from, one-to-one first.
  final List<FriendPart> parts;
}

/// Everything the Friends tab and the Home card need.
class FriendsOverview {
  const FriendsOverview({
    required this.groups,
    required this.friends,
    this.archived = const [],
  });

  /// Groups and one-to-one splits on my lists.
  final List<GroupSummary> groups;
  final List<FriendBalance> friends;

  /// Ones I archived, with nothing new since (design 27).
  final List<GroupSummary> archived;

  bool isArchived(String groupId) => archived.any((s) => s.group.id == groupId);

  Money get comingIn => Money(
    friends
        .where((f) => f.balance.paise > 0)
        .fold(0, (s, f) => s + f.balance.paise),
  );
  Money get toPay => Money(
    friends
        .where((f) => f.balance.isNegative)
        .fold(0, (s, f) => s - f.balance.paise),
  );
  Money get overall => comingIn - toPay;
}

/// Archived: archived by me, with no bill or settle-up since.
bool _stillArchived(GroupSummary s, Map<String, DateTime> archived) {
  final at = archived[s.group.id];
  if (at == null) return false;
  final last = s.lastActivity;
  return last == null || !last.isAfter(at);
}

final friendsOverviewProvider = Provider<AsyncValue<FriendsOverview>>((ref) {
  final groups = ref.watch(groupsProvider);
  final archived = ref.watch(profileProvider).value?.archived ?? const {};
  return switch (groups) {
    AsyncData(value: final list) => () {
      final shown = <GroupSummary>[];
      final hidden = <GroupSummary>[];
      for (final g in list) {
        final s = ref.watch(groupSummaryProvider(g.id));
        if (s case AsyncData(:final value)) {
          (_stillArchived(value, archived) ? hidden : shown).add(value);
        }
        if (s is AsyncLoading) return const AsyncLoading<FriendsOverview>();
      }
      return AsyncData(
        FriendsOverview(
          groups: shown,
          friends: _friends(shown),
          archived: hidden,
        ),
      );
    }(),
    AsyncError(:final error, :final stackTrace) => AsyncError(
      error,
      stackTrace,
    ),
    _ => const AsyncLoading(),
  };
});

/// Adds up, per friend, the simplified payments between me and them. Friends
/// I split with one-to-one are listed even when we are even.
List<FriendBalance> _friends(List<GroupSummary> groups) {
  final parts = <String, Map<String, int>>{};
  final ids = <String, Map<String, String>>{}; // key → groupId → personId
  final info = <String, ({String name, String? upiId, bool guest})>{};
  final direct = <String, String>{};
  final byId = {for (final s in groups) s.group.id: s};

  void note(GroupSummary s, String other, int paise) {
    final key = friendKey(s.group, other);
    final id = s.group.resolve(other);
    (parts[key] ??= {}).update(
      s.group.id,
      (v) => v + paise,
      ifAbsent: () => paise,
    );
    (ids[key] ??= {})[s.group.id] = id;
    // A name and UPI id from a group where they are a member beat a guest's.
    final guest = Person.isGuestId(id);
    if (info[key] == null || (info[key]!.guest && !guest)) {
      info[key] = (
        name: s.group.nameOf(id),
        upiId: s.group.memberInfo[id]?.upiId,
        guest: guest,
      );
    }
  }

  for (final s in groups) {
    final me = myIdsIn(s.group, s.myId);
    if (s.group.isDirect) {
      if (s.group.otherThan(s.myId) case final other?) {
        note(s, other.id, 0);
        direct[friendKey(s.group, other.id)] = s.group.id;
      }
    }
    for (final t in s.transfers) {
      if (me.contains(t.to) && !me.contains(t.from)) {
        note(s, t.from, t.amount.paise);
      } else if (me.contains(t.from) && !me.contains(t.to)) {
        note(s, t.to, -t.amount.paise);
      }
    }
  }

  final list = <FriendBalance>[];
  for (final MapEntry(:key, value: byGroup) in parts.entries) {
    final total = byGroup.values.fold(0, (a, b) => a + b);
    final directId = direct[key];
    if (total == 0 && directId == null) continue;
    final ordered = byGroup.entries.toList()
      ..sort((a, b) {
        if (a.key == directId) return -1;
        if (b.key == directId) return 1;
        return b.value.abs().compareTo(a.value.abs());
      });
    final settleIn = directId != null && byGroup[directId] != 0
        ? directId
        : ordered
              .firstWhere((e) => e.value != 0, orElse: () => ordered.first)
              .key;
    list.add(
      FriendBalance(
        key: key,
        personId: ids[key]![settleIn]!,
        name: info[key]!.name,
        balance: Money(total),
        groupId: settleIn,
        upiId: info[key]!.upiId,
        isGuest: info[key]!.guest,
        directGroupId: directId,
        parts: [
          for (final e in ordered)
            if (e.value != 0 || e.key == directId)
              FriendPart(
                groupId: e.key,
                groupName: byId[e.key]!.group.titleFor(byId[e.key]!.myId),
                amount: Money(e.value),
                isDirect: e.key == directId,
                people: byId[e.key]!.group.people.length,
              ),
        ],
      ),
    );
  }
  list.sort((a, b) {
    final c = b.balance.paise.compareTo(a.balance.paise);
    return c != 0 ? c : a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
  return list;
}

/// Keeps local rows in step with groups while signed in. Watched by the app
/// root; tests replace it with nothing.
final sharedSyncProvider = Provider<void>((ref) {
  final user = ref.watch(currentUserProvider).value;
  if (user == null) return;
  final sync = SharedSync(
    shared: ref.watch(sharedRepositoryProvider),
    local: ref.watch(transactionRepositoryProvider),
    uid: user.uid,
  )..start();
  ref.onDispose(sync.stop);
});
