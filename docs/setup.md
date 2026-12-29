# Setup

How to connect the app to your own Firebase project and build it. For a first run, start with [Building the app](../README.md#building-the-app) in the README.

## Accounts and sync

1. In the Firebase console, open Authentication and enable the providers you want: Google, Apple, Email/Password.
2. Create a Firestore database in production mode.
3. Publish [firestore.rules](../firestore.rules), which let each account read and write only its own data:

   ```bash
   firebase deploy --only firestore:rules --project YOUR_PROJECT_ID
   ```

## Google sign-in on Android

Google only accepts sign-ins from apps whose signing key it knows. Debug and release builds are signed with different keys, so add the SHA-1 fingerprint of each one you use.

1. Show the fingerprint of the debug key:

   ```bash
   keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android
   ```

   In PowerShell, write `$env:USERPROFILE\.android\debug.keystore` for the path. For the release key, use the path and alias of your own keystore and leave out `-storepass`; keytool then asks for the password.
2. In the Firebase console, open Project settings, choose the Android app and add the fingerprint.
3. Download `google-services.json` again and put it in `android/app/`.
4. In [lib/core/auth_service.dart](../lib/core/auth_service.dart), replace `_googleServerClientId` with the web client ID of your project. It is in `google-services.json`, in the entry with `"client_type": 3`.

If signing in fails and the log shows `DEVELOPER_ERROR`, the fingerprint of the build you are running is missing or the package name is different. A new fingerprint can take a few minutes to work.

## Android release build

Release builds must be signed.

1. Copy [android/key.properties.example](../android/key.properties.example) to `android/key.properties` and fill in the details of your keystore.
2. Build the APK:

   ```bash
   flutter build apk --release
   ```

   It runs on all types of processors. [Updates](architecture.md#updates) says how to make a smaller one for each.

Keep the keystore and `key.properties` out of version control, and keep a backup: Android only installs an update that is signed with the same key.

## iOS

Releases are for Android only so far. The iOS project is included and targets iOS 15 or newer, but it has no home-screen widget. To build it, in Xcode:

- choose your own team and bundle ID
- add the Sign in with Apple capability
- replace the Google URL scheme in `ios/Runner/Info.plist` with the reversed client ID from your `GoogleService-Info.plist`
- add `NSFaceIDUsageDescription` to `Info.plist`, which Face ID needs for the app lock

## Icons and screenshots

The app icon is a drawing with a set of colours for each look and accent, all in [app_icon_art.dart](../lib/features/looks/app_icon_art.dart). After a change there, write the files for Android, which are vectors, and the two pictures in `assets/branding`:

```bash
dart run tool/app_icons.dart
flutter test test/app_logo.dart
```

The icons and splash screens of the other systems, all in the colours of Classic, are made from those pictures:

```bash
dart run flutter_launcher_icons
dart run flutter_native_splash:create
```

Both are switched off for Android in `pubspec.yaml`. Leave it so: they would write pictures over the vectors. Look through `git diff` before committing, as the splash command also changes other generated files.

If you have changed the icon in a debug build, `flutter run` installs the app but cannot start it, as it only knows the icon of Classic. Open the app from the home screen and run `flutter attach`, or go back to Classic with the original colours first.

The screenshots in the README are drawn from the real screens with sample data. The output folder must exist, and `LOOK` is `classic`, `tiles`, `colour`, `night` or `blocks`. `WIDTH=390` gives the size used in the README, and `COLOURS=true` draws the page Theme and colours. The five shared cards come from `test/card_shots.dart` with `ONLY=readme`. Emoji only appear on Windows, whose emoji font is used:

```bash
flutter test test/look_shots.dart --dart-define=LOOK=classic --dart-define=WIDTH=390 --dart-define=OUT=C:/some/folder
```

`docs/social-preview.png` is the picture shown when someone shares a link to the repository. GitHub only takes it by hand: Settings > General > Social preview.
