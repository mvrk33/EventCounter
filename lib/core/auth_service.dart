import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

final Provider<AuthService> authServiceProvider = Provider<AuthService>(
  (Ref ref) => AuthService(),
);

final StreamProvider<User?> authStateChangesProvider =
    StreamProvider<User?>((Ref ref) {
  return ref.watch(authServiceProvider).authStateChanges;
});

class AuthService {
  static const String _googleServerClientId =
      '469114218525-l169tmdmmg0uavkk5q6svuq9c4m72isv.apps.googleusercontent.com';

  AuthService({FirebaseAuth? firebaseAuth, GoogleSignIn? googleSignIn})
      : _auth = firebaseAuth ??
            (Firebase.apps.isNotEmpty ? FirebaseAuth.instance : null),
        _googleSignIn = googleSignIn ?? GoogleSignIn.instance;

  final FirebaseAuth? _auth;
  final GoogleSignIn _googleSignIn;

  /// Must complete before any other call to [_googleSignIn], and run only once.
  ///
  /// serverClientId must match the client_type:3 (Web client) OAuth ID from your
  /// google-services.json. Without it, Android returns no idToken for Firebase.
  late final Future<void> _googleSignInReady =
      _googleSignIn.initialize(serverClientId: _googleServerClientId);

  FirebaseAuth _requireAuth() {
    final FirebaseAuth? auth = _auth;
    if (auth == null || !_firebaseReady) {
      throw StateError('Firebase is not configured.');
    }
    return auth;
  }

  User? get currentUser {
    if (!_firebaseReady) {
      return null;
    }
    return _auth?.currentUser;
  }

  bool get isSignedIn => currentUser != null;

  Stream<User?> get authStateChanges {
    if (!_firebaseReady) {
      return Stream<User?>.value(null);
    }
    return _auth?.authStateChanges() ?? Stream<User?>.value(null);
  }

  bool get _firebaseReady => Firebase.apps.isNotEmpty;

  Future<User> _awaitAuthenticatedUser({String? expectedUid}) async {
    final FirebaseAuth auth = _requireAuth();

    User? currentUser = auth.currentUser;
    if (currentUser == null ||
        (expectedUid != null && currentUser.uid != expectedUid)) {
      currentUser = await auth
          .authStateChanges()
          .where((User? value) =>
              value != null &&
              (expectedUid == null || value.uid == expectedUid))
          .cast<User>()
          .first
          .timeout(
            const Duration(seconds: 8),
            onTimeout: () => throw StateError(
              'Timed out waiting for Firebase Authentication state to settle.',
            ),
          );
    }

    // Force-refresh once so Firestore gets an authenticated request.auth context.
    await currentUser.getIdToken(true);
    return currentUser;
  }

  Future<OAuthCredential> _googleCredential() async {
    await _googleSignInReady;
    final GoogleSignInAccount account = await _googleSignIn.authenticate();
    final String? idToken = account.authentication.idToken;

    // idToken is null when the SHA-1 fingerprint is not registered in the
    // Firebase console or when google-services.json is misconfigured.
    if (idToken == null) {
      await _googleSignIn.signOut();
      throw StateError(
        'Google Sign-In returned a null idToken. '
        'Make sure the SHA-1 certificate fingerprint is registered in the '
        'Firebase console and that google-services.json is up to date. '
        'Error: DEVELOPER_ERROR typically means certificate SHA-1 mismatch. '
        'Debug keystore: ~/.android/debug.keystore',
      );
    }
    return GoogleAuthProvider.credential(idToken: idToken);
  }

  // Starts Google OAuth and signs into Firebase when available.
  Future<UserCredential?> signInWithGoogle() async {
    final FirebaseAuth auth = _requireAuth();

    try {
      final OAuthCredential credential = await _googleCredential();

      final UserCredential userCredential =
          await auth.signInWithCredential(credential);
      final User user =
          await _awaitAuthenticatedUser(expectedUid: userCredential.user?.uid);
      await _upsertProfile(user);
      return userCredential;
    } on GoogleSignInException catch (e) {
      debugPrint('Google Sign-In error: $e');
      // Android also reports some setup mistakes, such as an unregistered
      // signing key, as cancelled. The log line above tells them apart.
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    } catch (e) {
      debugPrint('Google Sign-In error: $e');
      rethrow;
    }
  }

  Future<UserCredential> signInWithEmailPassword({
    required String email,
    required String password,
  }) async {
    final FirebaseAuth auth = _requireAuth();

    final String normalizedEmail = email.trim();
    final UserCredential userCredential = await auth.signInWithEmailAndPassword(
      email: normalizedEmail,
      password: password,
    );
    final User user =
        await _awaitAuthenticatedUser(expectedUid: userCredential.user?.uid);
    await _upsertProfile(user);
    return userCredential;
  }

  Future<UserCredential> createAccountWithEmailPassword({
    required String email,
    required String password,
    String? displayName,
  }) async {
    final FirebaseAuth auth = _requireAuth();

    final String normalizedEmail = email.trim();
    final UserCredential userCredential =
        await auth.createUserWithEmailAndPassword(
      email: normalizedEmail,
      password: password,
    );

    final User? createdUser = userCredential.user;
    final String trimmedName = (displayName ?? '').trim();
    if (createdUser != null && trimmedName.isNotEmpty) {
      try {
        await createdUser.updateDisplayName(trimmedName);
        await createdUser.reload();
      } catch (e) {
        // The account exists all the same. Trying again would only say that
        // there is already one with this email.
        debugPrint('Saving the name failed: $e');
      }
    }

    final User user =
        await _awaitAuthenticatedUser(expectedUid: userCredential.user?.uid);
    await _upsertProfile(user);
    return userCredential;
  }

  Future<void> sendPasswordResetEmail(String email) async {
    final FirebaseAuth auth = _requireAuth();
    await auth.sendPasswordResetEmail(email: email.trim());
  }

  Future<OAuthCredential> _appleCredential() async {
    final bool appleAvailable = await SignInWithApple.isAvailable();
    if (!appleAvailable) {
      throw StateError(
          'Apple Sign-In is only available on supported Apple platforms.');
    }

    final AuthorizationCredentialAppleID appleCredential =
        await SignInWithApple.getAppleIDCredential(
      scopes: <AppleIDAuthorizationScopes>[
        AppleIDAuthorizationScopes.email,
        AppleIDAuthorizationScopes.fullName,
      ],
    );

    if (appleCredential.identityToken == null ||
        appleCredential.authorizationCode.isEmpty) {
      throw StateError('Apple Sign-In did not return a valid identity token.');
    }

    final OAuthProvider provider = OAuthProvider('apple.com');
    return provider.credential(
      idToken: appleCredential.identityToken,
      accessToken: appleCredential.authorizationCode,
    );
  }

  // Uses Apple credential with Firebase OAuth provider.
  Future<UserCredential?> signInWithApple() async {
    final FirebaseAuth auth = _requireAuth();
    final OAuthCredential credential = await _appleCredential();

    final UserCredential userCredential =
        await auth.signInWithCredential(credential);
    final User user =
        await _awaitAuthenticatedUser(expectedUid: userCredential.user?.uid);
    await _upsertProfile(user);
    return userCredential;
  }

  Future<void> signOut() async {
    final FirebaseAuth? auth = _auth;
    if (!_firebaseReady || auth == null) {
      return;
    }
    await auth.signOut();
    try {
      await _googleSignInReady;
      await _googleSignIn.signOut();
    } catch (_) {
      // Ignore provider-specific sign out failures; Firebase sign-out already completed.
    }
  }

  /// Throws if the account no longer exists, or if that cannot be found out. The
  /// phone itself only notices up to an hour later.
  Future<void> checkAccountExists() async {
    await _requireAuth().currentUser!.getIdToken(true);
  }

  Set<String> get _providers => <String>{
        for (final UserInfo info in currentUser?.providerData ?? <UserInfo>[])
          info.providerId,
      };

  /// Whether [confirmIdentity] needs the account's password.
  bool get confirmsWithPassword =>
      !_providers.contains('google.com') && !_providers.contains('apple.com');

  /// Signs in once more, which Firebase requires shortly before an account can
  /// be deleted. Returns false if the user cancelled.
  Future<bool> confirmIdentity({String? password}) async {
    final User user = _requireAuth().currentUser!;
    try {
      final AuthCredential credential = _providers.contains('google.com')
          ? await _googleCredential()
          : _providers.contains('apple.com')
              ? await _appleCredential()
              : EmailAuthProvider.credential(
                  email: user.email!, password: password ?? '');
      await user.reauthenticateWithCredential(credential);
      return true;
    } on GoogleSignInException catch (e) {
      debugPrint('Google Sign-In error: $e');
      if (e.code == GoogleSignInExceptionCode.canceled) return false;
      rethrow;
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) return false;
      rethrow;
    }
  }

  /// Deletes only the sign-in itself; SyncService.deleteAccount also erases the
  /// data and must be used instead.
  Future<void> deleteUser() async {
    final User user = _requireAuth().currentUser!;
    try {
      await user.delete();
    } on FirebaseAuthException {
      // The answer may have been lost although it worked.
      if (!await _isGone(user)) rethrow;
    }
    try {
      await signOut();
    } catch (e) {
      // The account is gone, and Firebase has already signed out.
      debugPrint('Sign-out after deletion failed: $e');
    }
  }

  /// Whether the server says that [user] no longer exists.
  Future<bool> _isGone(User user) async {
    try {
      await user.getIdToken(true);
      return false;
    } on FirebaseAuthException catch (e) {
      return e.code == 'user-not-found';
    } catch (_) {
      return false;
    }
  }

  Future<void> _upsertProfile(User? user) async {
    if (user == null) {
      return;
    }

    final FirebaseFirestore firestore = FirebaseFirestore.instance;
    try {
      await firestore
          .collection('users')
          .doc(user.uid)
          .collection('profile')
          .doc(user.uid)
          .set(<String, dynamic>{
        'displayName': user.displayName ?? '',
        'email': user.email ?? '',
        'photoUrl': user.photoURL ?? '',
        'createdAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)).timeout(const Duration(seconds: 10));
    } catch (e) {
      // Signed in all the same. It is saved again at the next sign-in.
      debugPrint('Saving the profile failed: $e');
    }
  }
}
