/// What the app may ask of sign-in and shared data. The Firebase versions
/// are in lib/data/firebase/; screens only see these (rule 5).
library;

import '../core/money.dart';
import 'shared.dart';

class SignedInUser {
  const SignedInUser({
    required this.uid,
    required this.email,
    required this.emailVerified,
    this.displayName,
  });

  final String uid;
  final String email;
  final bool emailVerified;
  final String? displayName;
}

abstract interface class AuthRepository {
  /// Null when signed out.
  Stream<SignedInUser?> watchUser();
  SignedInUser? get currentUser;

  /// Opens the Google account picker. Throws [SignInCancelled] when the user
  /// backs out.
  Future<SignedInUser> signInWithGoogle();
  Future<void> signOut();

  /// "Authorization: Bearer …" for the given Google scopes, asking the user
  /// once if needed. Null when not signed in or refused.
  Future<Map<String, String>?> googleAuthHeaders(
    List<String> scopes, {
    bool prompt = false,
  });
}

class SignInCancelled implements Exception {
  const SignInCancelled();
}

/// The user's own private profile (users/{uid}).
class Profile {
  const Profile({
    required this.name,
    this.upiId,
    this.backupKey,
    this.archived = const {},
    this.findable = true,
  });

  final String name;
  final String? upiId;

  /// Base64 key for the Drive backup.
  final String? backupKey;

  /// Groups and one-to-one splits I archived: groupId → when (UTC). Only I
  /// see this; the group itself is unchanged.
  final Map<String, DateTime> archived;

  /// "Friends can find me" (design 41): on unless I turned it off.
  final bool findable;
}

abstract interface class ProfileRepository {
  Future<Profile?> load();

  /// Saves name and UPI id here and in every group's memberInfo.
  Future<void> saveDetails({required String name, String? upiId});
  Future<void> saveBackupKey(String key);

  /// Archives [groupId] for me at [at], or unarchives it when [at] is null.
  Future<void> setArchived(String groupId, DateTime? at);

  /// Remembers the "Friends can find me" switch and, at once, adds or removes
  /// my entry in the directory.
  Future<void> setFindable(bool findable);

  /// Brings my directory entry in line with [profile].
  Future<void> updateDirectory(Profile profile);
}

/// Someone on PaisaPal, found by their exact email.
class FoundFriend {
  const FoundFriend({
    required this.uid,
    required this.name,
    required this.email,
  });

  final String uid;
  final String name;
  final String email;
}

/// Someone added me to a group or a one-to-one split (design 39).
class FriendRequest {
  const FriendRequest({
    required this.box,
    required this.groupId,
    required this.groupName,
    required this.isDirect,
    required this.guestId,
    required this.fromName,
    required this.fromEmail,
    this.fromUid = '',
    this.bills = 0,
  });

  /// Where it was filed: under my uid or my email.
  final String box;
  final String groupId;
  final String groupName;
  final bool isDirect;

  /// The guest I was added as.
  final String guestId;
  final String fromUid;
  final String fromName;
  final String fromEmail;

  /// Bills already recorded with me.
  final int bills;
}

/// Finding friends by email, and the requests they answer.
abstract interface class FriendRepository {
  /// Null when nobody findable has this email.
  Future<FoundFriend?> find(String email);

  /// Requests for me, without the ones I answered "Not now".
  Stream<List<FriendRequest>> watchRequests();

  /// Makes sure [guest] has my request to join [group], with [bills]
  /// recorded so far. Sends a new one only when [create] is true. Leaves
  /// alone one that was dismissed or that another member sent.
  Future<void> keepRequest({
    required SharedGroup group,
    required Person guest,
    required int bills,
    required bool create,
  });

  /// Takes back my request to [guest], whose email is being changed.
  Future<void> withdrawRequest(String groupId, Person guest);

  /// Joins as the guest I was added as.
  Future<SharedGroup> accept(FriendRequest request);
  Future<void> dismiss(FriendRequest request);
}

/// What an invite shows before joining.
class InvitePreview {
  const InvitePreview({
    required this.code,
    required this.groupId,
    required this.groupName,
    required this.createdByName,
    this.guestId,
  });

  final String code;
  final String groupId;
  final String groupName;
  final String createdByName;

  /// Set for a friend code (a direct group): joining takes over this guest.
  final String? guestId;

  bool get isDirect => guestId != null;
}

/// Groups, expenses and settle-ups shared with friends.
abstract interface class SharedRepository {
  /// Groups I am in, newest first.
  Stream<List<SharedGroup>> watchGroups();
  Stream<SharedGroup?> watchGroup(String groupId);
  Stream<List<SharedExpense>> watchExpenses(String groupId);
  Stream<List<Settlement>> watchSettlements(String groupId);

  Future<SharedGroup> createGroup({
    required String name,
    required GroupType type,
    required String myName,
    String? myUpiId,
    List<NewPerson> guests = const [],
  });

  /// Adds someone who has not joined. Returns their person id.
  Future<String> addGuest(String groupId, NewPerson person);

  /// A changed email drops the account the old one was found with.
  Future<void> editGuest(
    String groupId,
    String guestId, {
    required String name,
    String? email,
  });
  Future<void> renameGroup(String groupId, String name);

  /// A fresh 6-character code, valid for 7 days.
  Future<String> createInvite(String groupId);
  Future<InvitePreview?> lookUpInvite(String code);

  /// Joins with a code and returns the group. With a friend code, also
  /// takes over the guest the friend was added as.
  Future<SharedGroup> join(InvitePreview invite);

  /// Takes over a guest added with my verified email.
  Future<void> claimGuest(String groupId, String guestId);

  /// An id for an expense not saved yet, so the phone can link its own row
  /// before the expense reaches Firestore (and the sync).
  String newExpenseId(String groupId);

  Future<String> addExpense({
    String? id,
    required String groupId,
    required String title,
    required Money amount,
    required DateTime date,
    required String paidBy,
    required Map<String, Money> shares,
    required SplitMode splitMode,
  });
  Future<void> updateExpense(SharedExpense expense);
  Future<void> deleteExpense(String groupId, String expenseId);

  Future<String> addSettlement({
    required String groupId,
    required String from,
    required String to,
    required Money amount,
    required SettleMethod method,
  });
}
