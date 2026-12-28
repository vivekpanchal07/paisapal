import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../core/money.dart';
import '../../domain/shared.dart';
import '../../domain/shared_repositories.dart';

/// Groups, expenses and settle-ups in Cloud Firestore. Firestore types
/// (DocumentSnapshot, Timestamp…) stay in this file (docs/database.md).
class FirestoreSharedRepository implements SharedRepository {
  FirestoreSharedRepository({
    FirebaseFirestore? db,
    FirebaseAuth? auth,
    Random? random,
  }) : _db = db ?? FirebaseFirestore.instance,
       _auth = auth ?? FirebaseAuth.instance,
       _random = random ?? Random.secure();

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;
  final Random _random;

  String get _uid {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('Not signed in');
    return uid;
  }

  CollectionReference<Map<String, dynamic>> get _groups =>
      _db.collection('groups');

  // ---- Reading ------------------------------------------------------------

  @override
  Stream<List<SharedGroup>> watchGroups() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return Stream.value(const []);
    return _groups
        .where('memberIds', arrayContains: uid)
        .snapshots()
        .map(
          (s) => [for (final d in s.docs) firestoreGroup(d.id, d.data())]
            ..sort(
              (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
            ),
        );
  }

  @override
  Stream<SharedGroup?> watchGroup(String groupId) => _groups
      .doc(groupId)
      .snapshots()
      .map((d) => d.exists ? firestoreGroup(d.id, d.data()!) : null);

  @override
  Stream<List<SharedExpense>> watchExpenses(String groupId) => _groups
      .doc(groupId)
      .collection('expenses')
      .orderBy('date', descending: true)
      .snapshots()
      .map((s) => [for (final d in s.docs) _expense(groupId, d.id, d.data())]);

  @override
  Stream<List<Settlement>> watchSettlements(String groupId) => _groups
      .doc(groupId)
      .collection('settlements')
      .orderBy('date', descending: true)
      .snapshots()
      .map(
        (s) => [for (final d in s.docs) _settlement(groupId, d.id, d.data())],
      );

  // ---- Groups -----------------------------------------------------------

  @override
  Future<SharedGroup> createGroup({
    required String name,
    required GroupType type,
    required String myName,
    String? myUpiId,
    List<NewPerson> guests = const [],
  }) async {
    final uid = _uid;
    final ref = _groups.doc();
    final data = <String, dynamic>{
      'name': name.trim(),
      'type': type.name,
      'memberIds': [uid],
      'createdBy': uid,
      'createdAt': FieldValue.serverTimestamp(),
      'memberInfo': {
        uid: {'name': myName, 'upiId': myUpiId},
      },
      'guests': {for (final g in guests) _guestId(): _guestData(g)},
      'claims': <String, String>{},
    };
    await ref.set(data);
    return firestoreGroup(ref.id, {...data, 'createdAt': Timestamp.now()});
  }

  String _guestId() =>
      'g_${List.generate(10, (_) => _random.nextInt(36).toRadixString(36)).join()}';

  static Map<String, dynamic> _guestData(NewPerson p) => {
    'name': p.name.trim(),
    'email': _email(p.email),
    'uid': ?p.uid,
  };

  static String? _email(String? e) {
    final t = e?.trim().toLowerCase() ?? '';
    return t.isEmpty ? null : t;
  }

  @override
  Future<String> addGuest(String groupId, NewPerson person) async {
    final id = _guestId();
    await _groups.doc(groupId).update({'guests.$id': _guestData(person)});
    return id;
  }

  @override
  Future<void> editGuest(
    String groupId,
    String guestId, {
    required String name,
    String? email,
  }) async {
    final ref = _groups.doc(groupId);
    final old = ((await ref.get()).data()?['guests'] as Map?)?[guestId] as Map?;
    await ref.update({
      'guests.$guestId': _guestData(
        NewPerson(
          name: name,
          email: email,
          uid: old?['email'] == _email(email) ? (old?['uid'] as String?) : null,
        ),
      ),
    });
  }

  @override
  Future<void> renameGroup(String groupId, String name) =>
      _groups.doc(groupId).update({'name': name.trim()});

  // ---- Invites and joining ----------------------------------------------

  @override
  Future<String> createInvite(String groupId) async {
    final uid = _uid;
    final group = await _groups.doc(groupId).get();
    final data = group.data()!;
    final myName =
        (data['memberInfo'] as Map?)?[uid]?['name'] as String? ?? 'A friend';
    // A friend code names the guest the friend was added as.
    final g = firestoreGroup(groupId, data);
    final guestId =
        g.isDirect &&
            g.memberIds.length == 1 &&
            g.directGuestId != null &&
            !g.claims.containsKey(g.directGuestId)
        ? g.directGuestId
        : null;
    if (g.isDirect && guestId == null) {
      throw StateError('This friend has already joined');
    }
    // A clash with a live code is very unlikely; try again if it happens.
    for (var attempt = 0; attempt < 5; attempt++) {
      final code = inviteCode(_random.nextInt);
      final ref = _db.collection('invites').doc(code);
      try {
        await ref.set({
          'groupId': groupId,
          'groupName': data['name'],
          'createdBy': uid,
          'createdByName': myName,
          'guestId': ?guestId,
          'expiresAt': Timestamp.fromDate(
            DateTime.now().add(const Duration(days: 7)),
          ),
        });
        return code;
      } on FirebaseException catch (e) {
        if (e.code != 'permission-denied') rethrow;
      }
    }
    throw StateError('Could not make an invite code');
  }

  @override
  Future<InvitePreview?> lookUpInvite(String code) async {
    final clean = code.trim().toUpperCase();
    if (clean.length != 6) return null;
    try {
      final d = await _db.collection('invites').doc(clean).get();
      final data = d.data();
      if (data == null) return null;
      return InvitePreview(
        code: clean,
        groupId: data['groupId'] as String,
        groupName: data['groupName'] as String? ?? 'A group',
        createdByName: data['createdByName'] as String? ?? 'A friend',
        guestId: data['guestId'] as String?,
      );
    } on FirebaseException catch (e) {
      // Expired codes are hidden by the rules.
      if (e.code == 'permission-denied') return null;
      rethrow;
    }
  }

  @override
  Future<SharedGroup> join(InvitePreview invite) async {
    final uid = _uid;
    final me = await _db.collection('users').doc(uid).get();
    final ref = _groups.doc(invite.groupId);
    await ref.update({
      'memberIds': FieldValue.arrayUnion([uid]),
      'memberInfo.$uid': {
        'name':
            me.data()?['name'] ?? _auth.currentUser?.displayName ?? 'Friend',
        'upiId': me.data()?['upiId'],
      },
      'lastJoinCode': invite.code,
      // A friend code: I am the friend I was added as.
      if (invite.guestId case final g?) ...{'claims.$g': uid, 'lastClaim': g},
    });
    final d = await ref.get();
    return firestoreGroup(d.id, d.data()!);
  }

  @override
  Future<void> claimGuest(String groupId, String guestId) async {
    final uid = _uid;
    final me = await _db.collection('users').doc(uid).get();
    await _groups.doc(groupId).update({
      'claims.$guestId': uid,
      'lastClaim': guestId,
      'memberInfo.$uid': {
        'name':
            me.data()?['name'] ?? _auth.currentUser?.displayName ?? 'Friend',
        'upiId': me.data()?['upiId'],
      },
    });
  }

  // ---- Expenses and settle-ups ------------------------------------------

  @override
  String newExpenseId(String groupId) =>
      _groups.doc(groupId).collection('expenses').doc().id;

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
    final ref = _groups.doc(groupId).collection('expenses').doc(id);
    await ref.set({
      'title': title.trim(),
      'amountPaise': amount.paise,
      'date': Timestamp.fromDate(date),
      'paidBy': paidBy,
      'shares': {for (final e in shares.entries) e.key: e.value.paise},
      'splitMode': splitMode.name,
      'createdBy': _uid,
      'updatedAt': FieldValue.serverTimestamp(),
      'deleted': false,
    });
    return ref.id;
  }

  @override
  Future<void> updateExpense(SharedExpense e) =>
      _groups.doc(e.groupId).collection('expenses').doc(e.id).update({
        'title': e.title.trim(),
        'amountPaise': e.amount.paise,
        'date': Timestamp.fromDate(e.date),
        'paidBy': e.paidBy,
        'shares': {for (final s in e.shares.entries) s.key: s.value.paise},
        'splitMode': e.splitMode.name,
        'updatedAt': FieldValue.serverTimestamp(),
        'deleted': e.deleted,
      });

  @override
  Future<void> deleteExpense(String groupId, String expenseId) => _groups
      .doc(groupId)
      .collection('expenses')
      .doc(expenseId)
      .update({'deleted': true, 'updatedAt': FieldValue.serverTimestamp()});

  @override
  Future<String> addSettlement({
    required String groupId,
    required String from,
    required String to,
    required Money amount,
    required SettleMethod method,
  }) async {
    final ref = _groups.doc(groupId).collection('settlements').doc();
    await ref.set({
      'from': from,
      'to': to,
      'amountPaise': amount.paise,
      'date': Timestamp.now(),
      'method': method.name,
      'createdBy': _uid,
      'deleted': false,
    });
    return ref.id;
  }

  // ---- Mapping ------------------------------------------------------------

  static DateTime _date(Object? t) =>
      t is Timestamp ? t.toDate().toUtc() : DateTime.now().toUtc();

  static SharedExpense _expense(
    String groupId,
    String id,
    Map<String, dynamic> d,
  ) {
    final shares = (d['shares'] as Map?) ?? const {};
    return SharedExpense(
      id: id,
      groupId: groupId,
      title: d['title'] as String? ?? '',
      amount: Money((d['amountPaise'] as num?)?.toInt() ?? 0),
      date: _date(d['date']),
      paidBy: d['paidBy'] as String? ?? '',
      shares: {
        for (final MapEntry(:key, :value) in shares.entries)
          '$key': Money((value as num).toInt()),
      },
      splitMode: SplitMode.values.firstWhere(
        (m) => m.name == d['splitMode'],
        orElse: () => SplitMode.amount,
      ),
      createdBy: d['createdBy'] as String? ?? '',
      deleted: d['deleted'] == true,
    );
  }

  static Settlement _settlement(
    String groupId,
    String id,
    Map<String, dynamic> d,
  ) => Settlement(
    id: id,
    groupId: groupId,
    from: d['from'] as String? ?? '',
    to: d['to'] as String? ?? '',
    amount: Money((d['amountPaise'] as num?)?.toInt() ?? 0),
    date: _date(d['date']),
    method: d['method'] == 'cash' ? SettleMethod.cash : SettleMethod.upi,
    createdBy: d['createdBy'] as String? ?? '',
    deleted: d['deleted'] == true,
  );
}

/// A groups/{id} document as the app's own type. Only for lib/data/firebase.
SharedGroup firestoreGroup(String id, Map<String, dynamic> d) {
  final info = (d['memberInfo'] as Map?) ?? const {};
  final guests = (d['guests'] as Map?) ?? const {};
  final claims = (d['claims'] as Map?) ?? const {};
  return SharedGroup(
    id: id,
    name: d['name'] as String? ?? '',
    type: d['type'] == 'direct' ? GroupType.direct : GroupType.group,
    memberIds: [for (final m in (d['memberIds'] as List? ?? const [])) '$m'],
    createdBy: d['createdBy'] as String? ?? '',
    memberInfo: {
      for (final MapEntry(:key, :value) in info.entries)
        '$key': (
          name: (value as Map?)?['name'] as String? ?? 'Friend',
          upiId: value?['upiId'] as String?,
        ),
    },
    guests: {
      for (final MapEntry(:key, :value) in guests.entries)
        '$key': (
          name: (value as Map?)?['name'] as String? ?? 'Friend',
          email: value?['email'] as String?,
        ),
    },
    guestUids: {
      for (final MapEntry(:key, :value) in guests.entries)
        if ((value as Map?)?['uid'] case final String uid) '$key': uid,
    },
    claims: {
      for (final MapEntry(:key, :value) in claims.entries) '$key': '$value',
    },
  );
}
