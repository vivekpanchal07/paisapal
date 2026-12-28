import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../domain/shared_repositories.dart';
import 'email_key.dart';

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
      findable: data['findable'] != false,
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

  /// directory/{key of my email}. Null without a verified email.
  DocumentReference<Map<String, dynamic>>? get _entry {
    final user = _auth.currentUser;
    final email = user?.email ?? '';
    if (user == null || email.isEmpty || !user.emailVerified) return null;
    return _db.collection('directory').doc(emailKey(email));
  }

  @override
  Future<void> setFindable(bool findable) async {
    // The entry goes first, so "off" is never shown while I can be found.
    if (!findable) await _entry?.delete();
    await _me?.set({'findable': findable}, SetOptions(merge: true));
    if (findable) {
      final profile = await load();
      if (profile != null) await updateDirectory(profile);
    }
  }

  @override
  Future<void> updateDirectory(Profile profile) async {
    final entry = _entry;
    final uid = _auth.currentUser?.uid;
    if (entry == null || uid == null) return;
    final now = (await entry.get()).data();
    if (!profile.findable) {
      if (now != null) await entry.delete();
      return;
    }
    final typed = profile.name.trim();
    final name = typed.length > 60 ? typed.substring(0, 60) : typed;
    if (name.isEmpty || (now?['name'] == name && now?['uid'] == uid)) return;
    await entry.set({'uid': uid, 'name': name});
  }
}
