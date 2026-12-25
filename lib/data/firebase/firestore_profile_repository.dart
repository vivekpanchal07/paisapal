import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../domain/shared_repositories.dart';

/// users/{uid}: private to the user (see firebase/firestore.rules).
class FirestoreProfileRepository implements ProfileRepository {
  FirestoreProfileRepository({FirebaseFirestore? db, FirebaseAuth? auth})
    : _db = db ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  DocumentReference<Map<String, dynamic>>? get _me {
    final uid = _auth.currentUser?.uid;
    return uid == null ? null : _db.collection('users').doc(uid);
  }

  @override
  Future<Profile?> load() async {
    final ref = _me;
    if (ref == null) return null;
    final data = (await ref.get()).data();
    if (data == null) return null;
    final archived = (data['archived'] as Map?) ?? const {};
    return Profile(
      name: data['name'] as String? ?? '',
      upiId: data['upiId'] as String?,
      backupKey: data['backupKey'] as String?,
      archived: {
        for (final MapEntry(:key, :value) in archived.entries)
          if (value is Timestamp) '$key': value.toDate().toUtc(),
      },
    );
  }

  @override
  Future<void> setArchived(String groupId, DateTime? at) async {
    final ref = _me;
    if (ref == null) return;
    await ref.set({
      'archived': {
        groupId: at == null ? FieldValue.delete() : Timestamp.fromDate(at),
      },
    }, SetOptions(merge: true));
  }

  @override
  Future<void> saveDetails({required String name, String? upiId}) async {
    final ref = _me;
    if (ref == null) return;
    final upi = (upiId?.trim().isEmpty ?? true) ? null : upiId!.trim();
    await ref.set({'name': name.trim(), 'upiId': upi}, SetOptions(merge: true));

    // Friends see the name and UPI id through each group's memberInfo.
    final uid = ref.id;
    final groups = await _db
        .collection('groups')
        .where('memberIds', arrayContains: uid)
        .get();
    final batch = _db.batch();
    for (final g in groups.docs) {
      batch.update(g.reference, {
        'memberInfo.$uid': {'name': name.trim(), 'upiId': upi},
      });
    }
    await batch.commit();
  }

  @override
  Future<void> saveBackupKey(String key) async {
    await _me?.set({'backupKey': key}, SetOptions(merge: true));
  }
}
