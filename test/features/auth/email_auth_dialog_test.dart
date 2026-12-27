import 'package:event_counter/features/auth/widgets/email_auth_dialog.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/fake_devices.dart';

class _Credential extends Fake implements UserCredential {}

class _Auth extends FakeAuth {
  final List<String> resets = <String>[];
  String? createdName;

  @override
  Future<UserCredential> signInWithEmailPassword(
      {required String email, required String password}) async {
    if (password != 'right') {
      throw FirebaseAuthException(code: 'invalid-credential');
    }
    return _Credential();
  }

  @override
  Future<UserCredential> createAccountWithEmailPassword(
      {required String email,
      required String password,
      String? displayName}) async {
    createdName = displayName;
    return _Credential();
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    resets.add(email);
    throw FirebaseAuthException(code: 'user-not-found');
  }
}

void main() {
  late _Auth auth;
  bool? result;

  Future<void> open(WidgetTester tester) async {
    auth = _Auth();
    result = null;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (BuildContext context) => TextButton(
          onPressed: () async =>
              result = await showEmailAuthDialog(context, auth),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.widgetWithText(TextField, label);

  testWidgets('explains a wrong password and then signs in',
      (WidgetTester tester) async {
    await open(tester);
    await tester.enterText(field('Email'), 'a@example.com');
    await tester.enterText(field('Password'), 'wrong');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('The email or password is not correct.'), findsOneWidget);

    await tester.enterText(field('Password'), 'right');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('resets a password without telling whether the account exists',
      (WidgetTester tester) async {
    await open(tester);
    await tester.enterText(field('Email'), 'a@example.com');
    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send link'));
    await tester.pumpAndSettle();
    expect(auth.resets, <String>['a@example.com']);
    expect(find.textContaining('is on its way'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Forgot password?'), findsOneWidget);
  });

  testWidgets('creates an account', (WidgetTester tester) async {
    await open(tester);
    await tester.tap(find.text('New here? Create an account'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Name (optional)'), 'Sam');
    await tester.enterText(field('Email'), 'a@example.com');
    await tester.enterText(field('Password'), 'secret1');
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pumpAndSettle();
    expect(auth.createdName, 'Sam');
    expect(result, isTrue);
  });
}
