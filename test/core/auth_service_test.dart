import 'package:event_counter/core/auth_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter_test/flutter_test.dart';

class _NewUser extends Fake implements User {
  @override
  String get uid => 'user-1';

  @override
  String? get displayName => null;

  @override
  String? get email => 'a@example.com';

  @override
  String? get photoURL => null;

  /// The connection is gone right after the account was made.
  @override
  Future<void> updateDisplayName(String? displayName) async =>
      throw FirebaseAuthException(code: 'network-request-failed');

  @override
  Future<String?> getIdToken([bool forceRefresh = false]) async => 'token';
}

class _Credential extends Fake implements UserCredential {
  _Credential(this.user);

  @override
  final User user;
}

class _Accounts extends Fake implements FirebaseAuth {
  @override
  User? currentUser;

  @override
  Future<UserCredential> createUserWithEmailAndPassword(
      {required String email, required String password}) async {
    if (currentUser != null) {
      throw FirebaseAuthException(code: 'email-already-in-use');
    }
    return _Credential(currentUser = _NewUser());
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('an account that was made counts, also if its name was not saved',
      () async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    final UserCredential made =
        await AuthService(firebaseAuth: _Accounts()).createAccountWithEmailPassword(
      email: 'a@example.com',
      password: 'secret',
      displayName: 'Anna',
    );
    expect(made.user!.uid, 'user-1');
  }, timeout: const Timeout(Duration(seconds: 40)));
}
