import 'dart:async';
import 'dart:typed_data';

import 'package:paisapal/core/money.dart';
import 'package:paisapal/domain/backup.dart';
import 'package:paisapal/domain/shared.dart';
import 'package:paisapal/domain/shared_repositories.dart';
import 'package:paisapal/platform/launchers.dart';

/// Sign-in without Google: starts signed out unless given a user.
class FakeAuth implements AuthRepository {
  FakeAuth([this._user]);

  SignedInUser? _user;
  final _changes = StreamController<SignedInUser?>.broadcast();

  @override
  SignedInUser? get currentUser => _user;

  @override
  Stream<SignedInUser?> watchUser() async* {
    yield _user;
    yield* _changes.stream;
  }

  @override
  Future<SignedInUser> signInWithGoogle() async {
    _user = const SignedInUser(
      uid: 'vivek',
      email: 'vivek@gmail.com',
      emailVerified: true,
      displayName: 'Vivek Panchal',
    );
    _changes.add(_user);
    return _user!;
  }

  @override
  Future<void> signOut() async {
    _user = null;
    _changes.add(null);
  }

  @override
  Future<Map<String, String>?> googleAuthHeaders(
    List<String> scopes, {
    bool prompt = false,
  }) async => null;
}

const vivek = SignedInUser(
  uid: 'vivek',
  email: 'vivek@gmail.com',
  emailVerified: true,
  displayName: 'Vivek Panchal',
);

class FakeProfile implements ProfileRepository {
  FakeProfile([this.profile]);

  Profile? profile;

  @override
  Future<Profile?> load() async => profile;

  @override
  Future<void> saveDetails({required String name, String? upiId}) async =>
      profile = Profile(
        name: name,
        upiId: upiId,
        backupKey: profile?.backupKey,
        archived: profile?.archived ?? const {},
        findable: profile?.findable ?? true,
      );

  @override
  Future<void> saveBackupKey(String key) async => profile = Profile(
    name: profile?.name ?? '',
    upiId: profile?.upiId,
    backupKey: key,
    archived: profile?.archived ?? const {},
    findable: profile?.findable ?? true,
  );

  @override
  Future<void> setArchived(String groupId, DateTime? at) async {
    final archived = {...?profile?.archived};
    if (at == null) {
      archived.remove(groupId);
    } else {
      archived[groupId] = at;
    }
    profile = Profile(
      name: profile?.name ?? '',
      upiId: profile?.upiId,
      backupKey: profile?.backupKey,
      archived: archived,
      findable: profile?.findable ?? true,
    );
  }

  /// What the directory would hold for me; null when I cannot be found.
  String? listedAs;

  @override
  Future<void> setFindable(bool findable) async {
    profile = Profile(
      name: profile?.name ?? '',
      upiId: profile?.upiId,
      backupKey: profile?.backupKey,
      archived: profile?.archived ?? const {},
      findable: findable,
    );
    await updateDirectory(profile!);
  }

  @override
  Future<void> updateDirectory(Profile profile) async =>
      listedAs = profile.findable ? profile.name : null;
}

/// The directory and requests, kept in memory. [shared] is where accepting
/// joins.
class FakeFriends implements FriendRepository {
  FakeFriends(this.shared, {this.people = const {}, this.requests = const []});

  final InMemoryShared shared;

  /// email → who has it.
  final Map<String, FoundFriend> people;
  List<FriendRequest> requests;
  final _changed = StreamController<List<FriendRequest>>.broadcast();

  /// Requests I sent: "groupId.guestId" → bills.
  final sent = <String, int>{};
  final withdrawn = <String>[];
  final dismissed = <String>[];
  bool offline = false;

  @override
  Future<FoundFriend?> find(String email) async =>
      offline ? throw StateError('offline') : people[email.toLowerCase()];

  @override
  Stream<List<FriendRequest>> watchRequests() async* {
    yield requests;
    yield* _changed.stream;
  }

  @override
  Future<void> keepRequest({
    required SharedGroup group,
    required Person guest,
    required int bills,
    required bool create,
  }) async {
    final key = '${group.id}.${guest.id}';
    if (create || sent.containsKey(key)) sent[key] = bills;
  }

  @override
  Future<void> withdrawRequest(String groupId, Person guest) async {
    withdrawn.add('$groupId.${guest.id}');
    sent.remove('$groupId.${guest.id}');
  }

  void _remove(FriendRequest r) =>
      _changed.add(requests = [...requests]..remove(r));

  @override
  Future<SharedGroup> accept(FriendRequest request) async {
    if (offline) throw StateError('offline');
    final group = await shared.join(
      InvitePreview(
        code: '',
        groupId: request.groupId,
        groupName: request.groupName,
        createdByName: request.fromName,
        guestId: request.guestId,
      ),
    );
    _remove(request);
    return group;
  }

  @override
  Future<void> dismiss(FriendRequest request) async {
    dismissed.add(request.groupId);
    _remove(request);
  }
}

/// Groups, expenses and settle-ups kept in memory, as Firestore would.
class InMemoryShared implements SharedRepository {
  InMemoryShared({required this.uid});

  final String uid;
  final groups = <String, SharedGroup>{};
  final expenses = <String, Map<String, SharedExpense>>{};
  final settlements = <String, Map<String, Settlement>>{};
  final invites = <String, InvitePreview>{};
  final _changed = StreamController<void>.broadcast();
  var _next = 0;

  String _id(String prefix) => '$prefix${_next++}';
  void _notify() => _changed.add(null);

  /// The current value, then again after every change. A controller rather
  /// than async*, so cancelling never hangs.
  Stream<T> _watch<T>(T Function() read) {
    StreamSubscription<void>? sub;
    late final StreamController<T> out;
    out = StreamController<T>(
      onListen: () {
        sub = _changed.stream.listen((_) => out.add(read()));
        out.add(read());
      },
      onCancel: () => sub?.cancel(),
    );
    return out.stream;
  }

  @override
  Stream<List<SharedGroup>> watchGroups() => _watch(
    () => [
      for (final g in groups.values)
        if (g.memberIds.contains(uid)) g,
    ],
  );

  @override
  Stream<SharedGroup?> watchGroup(String groupId) =>
      _watch(() => groups[groupId]);

  @override
  Stream<List<SharedExpense>> watchExpenses(String groupId) =>
      _watch(() => [...?expenses[groupId]?.values]);

  @override
  Stream<List<Settlement>> watchSettlements(String groupId) =>
      _watch(() => [...?settlements[groupId]?.values]);

  SharedGroup _copy(
    SharedGroup g, {
    String? name,
    List<String>? memberIds,
    Map<String, ({String name, String? upiId})>? memberInfo,
    Map<String, ({String name, String? email})>? guests,
    Map<String, String>? guestUids,
    Map<String, String>? claims,
  }) => SharedGroup(
    id: g.id,
    name: name ?? g.name,
    type: g.type,
    memberIds: memberIds ?? g.memberIds,
    createdBy: g.createdBy,
    memberInfo: memberInfo ?? g.memberInfo,
    guests: guests ?? g.guests,
    guestUids: guestUids ?? g.guestUids,
    claims: claims ?? g.claims,
  );

  @override
  Future<SharedGroup> createGroup({
    required String name,
    required GroupType type,
    required String myName,
    String? myUpiId,
    List<NewPerson> guests = const [],
  }) async {
    final ids = {for (final x in guests) _id('g_'): x};
    final g = SharedGroup(
      id: _id('group'),
      name: name.trim(),
      type: type,
      memberIds: [uid],
      createdBy: uid,
      memberInfo: {uid: (name: myName, upiId: myUpiId)},
      guests: {
        for (final MapEntry(:key, value: x) in ids.entries)
          key: (name: x.name, email: x.email),
      },
      guestUids: {
        for (final MapEntry(:key, value: x) in ids.entries) key: ?x.uid,
      },
    );
    groups[g.id] = g;
    _notify();
    return g;
  }

  /// Puts in a group as if friends had made it.
  void seedGroup(SharedGroup g) {
    groups[g.id] = g;
    _notify();
  }

  void seedExpense(SharedExpense e) {
    (expenses[e.groupId] ??= {})[e.id] = e;
    _notify();
  }

  @override
  Future<String> addGuest(String groupId, NewPerson person) async {
    final id = _id('g_');
    final g = groups[groupId]!;
    groups[groupId] = _copy(
      g,
      guests: {...g.guests, id: (name: person.name, email: person.email)},
      guestUids: {...g.guestUids, id: ?person.uid},
    );
    _notify();
    return id;
  }

  @override
  Future<void> editGuest(
    String groupId,
    String guestId, {
    required String name,
    String? email,
  }) async {
    final g = groups[groupId]!;
    groups[groupId] = _copy(
      g,
      guests: {...g.guests, guestId: (name: name, email: email)},
    );
    _notify();
  }

  @override
  Future<void> renameGroup(String groupId, String name) async {
    groups[groupId] = _copy(groups[groupId]!, name: name);
    _notify();
  }

  @override
  Future<String> createInvite(String groupId) async {
    final code = 'K7M2Q${invites.length}';
    final g = groups[groupId]!;
    invites[code] = InvitePreview(
      code: code,
      groupId: groupId,
      groupName: g.name,
      createdByName: 'Vivek',
      guestId: g.directGuestId,
    );
    return code;
  }

  @override
  Future<InvitePreview?> lookUpInvite(String code) async =>
      invites[code.toUpperCase()];

  @override
  Future<SharedGroup> join(InvitePreview invite) async {
    final g = groups[invite.groupId]!;
    groups[g.id] = _copy(
      g,
      memberIds: [...g.memberIds, uid],
      memberInfo: {...g.memberInfo, uid: (name: 'Me', upiId: null)},
      claims: {...g.claims, ?invite.guestId: uid},
    );
    _notify();
    return groups[g.id]!;
  }

  @override
  Future<void> claimGuest(String groupId, String guestId) async {
    final g = groups[groupId]!;
    groups[groupId] = _copy(g, claims: {...g.claims, guestId: uid});
    _notify();
  }

  @override
  String newExpenseId(String groupId) => _id('expense');

  @override
  Future<String> addExpense({
    String? id,
    required String groupId,
    required String title,
    required Money amount,
    required DateTime date,
    required String paidBy,
    required Map<String, Money> shares,
    required SplitMode splitMode,
  }) async {
    final e = SharedExpense(
      id: id ?? _id('expense'),
      groupId: groupId,
      title: title,
      amount: amount,
      date: date,
      paidBy: paidBy,
      shares: shares,
      splitMode: splitMode,
      createdBy: uid,
    );
    (expenses[groupId] ??= {})[e.id] = e;
    _notify();
    return e.id;
  }

  @override
  Future<void> updateExpense(SharedExpense expense) async {
    expenses[expense.groupId]![expense.id] = expense;
    _notify();
  }

  @override
  Future<void> deleteExpense(String groupId, String expenseId) async {
    final e = expenses[groupId]![expenseId]!;
    expenses[groupId]![expenseId] = SharedExpense(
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
    _notify();
  }

  @override
  Future<String> addSettlement({
    required String groupId,
    required String from,
    required String to,
    required Money amount,
    required SettleMethod method,
  }) async {
    final s = Settlement(
      id: _id('settle'),
      groupId: groupId,
      from: from,
      to: to,
      amount: amount,
      date: DateTime.utc(2026, 12, 23, 9),
      method: method,
      createdBy: uid,
    );
    (settlements[groupId] ??= {})[s.id] = s;
    _notify();
    return s.id;
  }
}

class FakeBackup implements BackupRepository {
  BackupInfo? onDrive;
  DateTime? last;
  var backups = 0;

  @override
  Future<BackupInfo?> latestOnDrive({bool askAccess = false}) async => onDrive;

  @override
  Future<BackupInfo> backUpNow({bool askAccess = true}) async {
    backups++;
    last = DateTime.utc(2026, 12, 23, 9);
    return BackupInfo(madeAt: last!, device: 'XIAOMI', payments: 0);
  }

  @override
  Future<DateTime?> lastBackupAt() async => last;

  @override
  Future<Uint8List> downloadFromDrive() async => Uint8List(0);

  @override
  Future<Uint8List> exportFile(String password) async => Uint8List(0);

  @override
  Future<Uint8List> openFile(Uint8List file, String password) async => file;

  @override
  Future<int> paymentsHere() async => 0;
}

/// Records what would have opened in WhatsApp or a UPI app.
class FakeLaunchers implements Launchers {
  final opened = <String>[];

  @override
  Future<bool> payByUpi({
    required String upiId,
    required String name,
    required Money amount,
    required String note,
  }) async {
    opened.add('upi:$upiId:${amount.paise}');
    return true;
  }

  @override
  Future<bool> whatsApp(String text) async {
    opened.add('whatsapp:$text');
    return true;
  }
}
