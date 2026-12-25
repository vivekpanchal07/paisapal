import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../domain/shared_repositories.dart';

/// The web client id from android/app/google-services.json (client_type 3).
/// Not a secret: it only names the app to Google sign-in.
const _webClientId =
    '673393528896-bnorvn6mbagmeggpeh1255gpuvg76r0p.apps.googleusercontent.com';

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({FirebaseAuth? auth, GoogleSignIn? google})
    : _auth = auth ?? FirebaseAuth.instance,
      _google = google ?? GoogleSignIn.instance;

  final FirebaseAuth _auth;
  final GoogleSignIn _google;
  Future<void>? _ready;
  GoogleSignInAccount? _account;

  Future<void> _init() =>
      _ready ??= _google.initialize(serverClientId: _webClientId);

  static SignedInUser? _user(User? u) => u == null
      ? null
      : SignedInUser(
          uid: u.uid,
          email: u.email ?? '',
          emailVerified: u.emailVerified,
          displayName: u.displayName,
        );

  @override
  Stream<SignedInUser?> watchUser() => _auth.authStateChanges().map(_user);

  @override
  SignedInUser? get currentUser => _user(_auth.currentUser);

  @override
  Future<SignedInUser> signInWithGoogle() async {
    await _init();
    final GoogleSignInAccount account;
    try {
      account = await _google.authenticate();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        throw const SignInCancelled();
      }
      rethrow;
    }
    _account = account;
    final credential = GoogleAuthProvider.credential(
      idToken: account.authentication.idToken,
    );
    final result = await _auth.signInWithCredential(credential);
    return _user(result.user)!;
  }

  @override
  Future<void> signOut() async {
    await _init();
    _account = null;
    await _google.signOut();
    await _auth.signOut();
  }

  @override
  Future<Map<String, String>?> googleAuthHeaders(
    List<String> scopes, {
    bool prompt = false,
  }) async {
    if (_auth.currentUser == null) return null;
    await _init();
    // After an app restart the account object is gone: get it back quietly.
    _account ??= await _google.attemptLightweightAuthentication();
    final account = _account;
    if (account == null) return null;
    try {
      return await account.authorizationClient.authorizationHeaders(
        scopes,
        promptIfNecessary: prompt,
      );
    } on GoogleSignInException {
      return null;
    }
  }
}
