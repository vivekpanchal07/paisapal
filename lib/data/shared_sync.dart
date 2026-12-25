import 'dart:async';

import '../domain/repositories.dart';
import '../domain/shared.dart';
import '../domain/shared_repositories.dart';

/// While the app is open and signed in, follows every group's expenses and
/// settle-ups and keeps the matching rows on this phone in step
/// (docs/database.md, "Linking the two"). Uses only the repository
/// interfaces, so it does not change when Firebase is replaced.
class SharedSync {
  SharedSync({required this.shared, required this.local, required this.uid});

  final SharedRepository shared;
  final TransactionRepository local;

  /// The signed-in user.
  final String uid;

  StreamSubscription<List<SharedGroup>>? _groups;
  final _perGroup = <String, List<StreamSubscription<Object?>>>{};
  final _latest = <String, SharedGroup>{};

  /// Ids that are me in [g]: my uid and any guest I have taken over.
  Set<String> myIdsIn(SharedGroup g) => {
    uid,
    for (final MapEntry(:key, :value) in g.claims.entries)
      if (value == uid) key,
  };

  void start() {
    _groups ??= shared.watchGroups().listen(_onGroups);
  }

  void _onGroups(List<SharedGroup> groups) {
    final ids = {for (final g in groups) g.id};
    for (final g in groups) {
      _latest[g.id] = g;
    }
    // Groups I left or lost: stop following them.
    for (final gone
        in _perGroup.keys.where((id) => !ids.contains(id)).toList()) {
      for (final s in _perGroup.remove(gone)!) {
        s.cancel();
      }
      _latest.remove(gone);
    }
    for (final g in groups) {
      _perGroup.putIfAbsent(
        g.id,
        () => [
          shared.watchExpenses(g.id).listen((list) => _onExpenses(g.id, list)),
          shared
              .watchSettlements(g.id)
              .listen((list) => _onSettlements(g.id, list)),
        ],
      );
    }
  }

  Future<void> _onExpenses(String groupId, List<SharedExpense> list) async {
    final g = _latest[groupId];
    if (g == null) return;
    final me = myIdsIn(g);
    for (final e in list) {
      await local.syncSharedExpense(
        e,
        myIds: me,
        payerName: me.contains(e.paidBy) ? 'You' : g.nameOf(e.paidBy),
      );
    }
  }

  Future<void> _onSettlements(String groupId, List<Settlement> list) async {
    final g = _latest[groupId];
    if (g == null) return;
    final me = myIdsIn(g);
    for (final s in list) {
      final other = me.contains(s.from) ? s.to : s.from;
      await local.syncSettlement(s, myIds: me, otherName: g.nameOf(other));
    }
  }

  Future<void> stop() async {
    await _groups?.cancel();
    _groups = null;
    for (final subs in _perGroup.values) {
      for (final s in subs) {
        await s.cancel();
      }
    }
    _perGroup.clear();
    _latest.clear();
  }
}
