import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../domain/shared.dart';
import '../../domain/shared_repositories.dart';
import 'email_key.dart';
import 'firestore_shared_repository.dart';

/// directory/{emailKey} and requests/{uid or emailKey}/from/{groupId}
/// (docs/database.md).
class FirestoreFriendRepository implements FriendRepository {
  FirestoreFriendRepository({FirebaseFirestore? db, FirebaseAuth? auth})
    : _db = db ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  DocumentReference<Map<String, dynamic>> _request(
    String box,
    String groupId,
  ) => _db.collection('requests').doc(box).collection('from').doc(groupId);

  /// Null for a guest added by name only.
  static String? _boxOf(Person guest) {
    if (guest.uid case final uid?) return uid;
    final email = guest.email?.trim() ?? '';
    return email.isEmpty ? null : emailKey(email);
  }

  @override
  Future<FoundFriend?> find(String email) async {
    final clean = email.trim().toLowerCase();
    // From the server: an old copy could show someone who turned this off.
    final d = await _db
        .collection('directory')
        .doc(emailKey(clean))
        .get(const GetOptions(source: Source.server));
    final data = d.data();
    if (data == null) return null;
    return FoundFriend(
      uid: data['uid'] as String,
      name: data['name'] as String? ?? 'Friend',
      email: clean,
    );
  }

  @override
  Stream<List<FriendRequest>> watchRequests() {
    final user = _auth.currentUser;
    if (user == null) return Stream.value(const []);
    final email = user.email ?? '';
    final boxes = [
      user.uid,
      if (user.emailVerified && email.isNotEmpty) emailKey(email),
    ];
    final byBox = <String, List<FriendRequest>>{};
    final subs = <StreamSubscription<Object?>>[];
    late final StreamController<List<FriendRequest>> out;
    out = StreamController(
      onListen: () {
        for (final box in boxes) {
          subs.add(
            _db
                .collection('requests')
                .doc(box)
                .collection('from')
                .snapshots()
                .listen((s) {
                  byBox[box] = [
                    for (final d in s.docs)
                      if (d.data()['dismissed'] != true)
                        _toRequest(box, d.id, d.data()),
                  ];
                  out.add([for (final list in byBox.values) ...list]);
                }, onError: out.addError),
          );
        }
      },
      onCancel: () async {
        for (final s in subs) {
          await s.cancel();
        }
      },
    );
    return out.stream;
  }

  static FriendRequest _toRequest(
    String box,
    String groupId,
    Map<String, dynamic> d,
  ) => FriendRequest(
    box: box,
    groupId: groupId,
    groupName: d['groupName'] as String? ?? 'A group',
    isDirect: d['type'] == GroupType.direct.name,
    guestId: d['guestId'] as String? ?? '',
    fromUid: d['fromUid'] as String? ?? '',
    fromName: d['fromName'] as String? ?? 'Someone',
    fromEmail: d['fromEmail'] as String? ?? '',
    bills: (d['bills'] as num?)?.toInt() ?? 0,
  );

  @override
  Future<void> keepRequest({
    required SharedGroup group,
    required Person guest,
    required int bills,
    required bool create,
  }) async {
    final user = _auth.currentUser;
    final box = _boxOf(guest);
    final myEmail = user?.email ?? '';
    if (user == null || box == null || !user.emailVerified) return;
    if (box == user.uid || box == emailKey(myEmail)) return;
    final ref = _request(box, group.id);
    try {
      final now = (await ref.get()).data();
      if (now == null ? !create : now['dismissed'] == true) return;
      final data = {
        'groupName': group.name,
        'type': group.type.name,
        'guestId': guest.id,
        'fromUid': user.uid,
        'fromName': group.memberInfo[user.uid]?.name ?? 'A friend',
        'fromEmail': myEmail,
        'bills': bills,
        'dismissed': false,
      };
      if (now != null && data.entries.every((e) => now[e.key] == e.value)) {
        return;
      }
      await ref.set(data);
    } on FirebaseException catch (e) {
      // Sent by another member, or the person has just joined.
      if (e.code != 'permission-denied') rethrow;
    }
  }

  @override
  Future<void> withdrawRequest(String groupId, Person guest) async {
    final box = _boxOf(guest);
    if (box == null) return;
    try {
      await _request(box, groupId).delete();
    } on FirebaseException catch (e) {
      // There was none, or another member sent it.
      if (e.code != 'permission-denied') rethrow;
    }
  }

  @override
  Future<SharedGroup> accept(FriendRequest request) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('Not signed in');
    final uid = user.uid;
    final me = (await _db.collection('users').doc(uid).get()).data();
    final group = _db.collection('groups').doc(request.groupId);
    await group.update({
      // Adds nothing when I already joined with the group's code.
      'memberIds': FieldValue.arrayUnion([uid]),
      'memberInfo.$uid': {
        'name': me?['name'] ?? user.displayName ?? 'Friend',
        'upiId': me?['upiId'],
      },
      'claims.${request.guestId}': uid,
      'lastClaim': request.guestId,
    });
    // I am in. A request left behind is hidden by the app, so failing to
    // remove it is not a failure to accept.
    try {
      await _request(request.box, request.groupId).delete();
    } on FirebaseException {
      // Hidden by requestsProvider.
    }
    final d = await group.get();
    return firestoreGroup(d.id, d.data()!);
  }

  @override
  Future<void> dismiss(FriendRequest request) =>
      _request(request.box, request.groupId).update({'dismissed': true});
}
