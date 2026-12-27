# Event Counter

[![CI](https://github.com/mvrk33/EventCounter/actions/workflows/ci.yml/badge.svg)](https://github.com/mvrk33/EventCounter/actions/workflows/ci.yml)
[![Latest release](https://img.shields.io/github/v/release/mvrk33/EventCounter)](https://github.com/mvrk33/EventCounter/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

Count the days to what is coming, the days since what has been, and keep your daily habits going. Event Counter works offline and without an account. There are no ads and no tracking.

**[Download the latest APK](https://github.com/mvrk33/EventCounter/releases/latest)** for Android 7 or newer · [What's new](CHANGELOG.md) · [Privacy policy](https://mvrk33.github.io/EventCounter/privacy/)

## Screenshots

| Today | An event | Habits |
| :---: | :---: | :---: |
| <img src="docs/screenshots/calendar-today.png" width="240" alt="Today screen with three habits, a birthday in 5 days and a list of coming events"> | <img src="docs/screenshots/calendar-event.png" width="240" alt="Event screen with the days left, a checklist, notes and reminders"> | <img src="docs/screenshots/calendar-habits.png" width="240" alt="Habits screen with the streak and the last seven days of each habit"> |

The app comes in four looks. Above is Calendar page; these are Scenes, in light and dark mode, and Sticker fun. The fourth is Classic, the original design.

| Scenes | Scenes, dark | Sticker fun |
| :---: | :---: | :---: |
| <img src="docs/screenshots/scenes-today.png" width="240" alt="Scenes look with an illustrated birthday cake"> | <img src="docs/screenshots/scenes-dark.png" width="240" alt="Scenes look in dark mode with the same picture at night"> | <img src="docs/screenshots/stickers-today.png" width="240" alt="Sticker fun look with colorful cards"> |

## Features

- **Events** that count down or up, once or repeating, with notes, a checklist and reminders from the same day to 30 days ahead
- **Habits** with daily check-ins, streaks and a reminder
- **Home-screen widgets** on Android, in two sizes, that show the next event, a pinned one or one you choose
- **Cloud backup and sync**, if you sign in with Google, Apple (on Apple devices) or email
- **End-to-end encryption** for the backup, if you set a passphrase
- **App lock** with your fingerprint, face or screen lock
- **Export and import** as JSON or CSV, and events shared as pictures
- **Light and dark mode** in every look

## How your data is handled

Everything is saved on the phone first, so the app never waits for the network. If you sign in, changes are also sent to the cloud, and those made offline follow once you are connected.

When two devices change the same event, the latest change wins. Habit check-ins from both devices are combined.

## Building the app

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.50.4, the version the app is developed and tested with, and your own Firebase project. The Firebase configuration is not in this repository.

1. Get the code:

   ```bash
   git clone https://github.com/mvrk33/EventCounter.git
   cd EventCounter
   flutter pub get
   ```

2. Create a project in the [Firebase console](https://console.firebase.google.com) and connect it. This needs the [Firebase CLI](https://firebase.google.com/docs/cli) and creates `lib/firebase_options.dart` and the configuration files for each platform:

   ```bash
   dart pub global activate flutterfire_cli
   flutterfire configure
   ```

3. Start the app:

   ```bash
   flutter run
   ```

To only compile the app and run its tests, you can use the placeholder files instead of a Firebase project. Signing in does not work with them.

```bash
cp .github/ci/firebase_options.dart lib/firebase_options.dart
cp .github/ci/google-services.json android/app/google-services.json
```

<details>
<summary><b>Setting up sign-in and sync</b></summary>

1. Under Authentication, enable the providers you want: Google, Apple, Email/Password.
2. For Google on Android, add the SHA-1 fingerprint of your signing key to the Android app in Firebase. Then replace `_googleServerClientId` in [lib/core/auth_service.dart](lib/core/auth_service.dart) with the web client ID of your project.
3. Create a Firestore database in production mode and publish [firestore.rules](firestore.rules), which let each account read and write only its own data:

   ```bash
   firebase deploy --only firestore:rules --project YOUR_PROJECT_ID
   ```

</details>

<details>
<summary><b>Android release build</b></summary>

Release builds must be signed. Copy [android/key.properties.example](android/key.properties.example) to `android/key.properties`, fill in the details of your keystore, and run:

```bash
flutter build apk --release
```

Keep the keystore and `key.properties` out of version control.

</details>

<details>
<summary><b>iOS</b></summary>

Releases are for Android only so far. The iOS project is included and targets iOS 15 or newer, but it has no home-screen widget. To build it, in Xcode:

- choose your own team and bundle ID
- add the Sign in with Apple capability
- replace the Google URL scheme in `ios/Runner/Info.plist` with the reversed client ID from your `GoogleService-Info.plist`
- add `NSFaceIDUsageDescription` to `Info.plist`, which Face ID needs for the app lock

</details>

## Working on the code

The app uses [Riverpod](https://riverpod.dev) for state, [Hive](https://pub.dev/packages/hive) for storage on the phone, and Firebase for accounts and sync. The Dart package is called `daymark`, the app's first name.

| Folder | What is in it |
| --- | --- |
| `lib/app` | App setup and navigation |
| `lib/core` | Accounts, sync, encryption and local storage |
| `lib/features` | Events, habits, looks, notifications, sign-in and settings |
| `lib/shared` | Theme, date helpers and common widgets |
| `test` | Unit and widget tests |

Before you open a pull request, run the checks that also run on GitHub:

```bash
flutter analyze
flutter test
```

<details>
<summary><b>Updating icons and screenshots</b></summary>

The app icon and splash screen are made from `assets/branding/app_logo.png`:

```bash
dart run flutter_launcher_icons
dart run flutter_native_splash:create
```

The screenshots are drawn from the real screens with sample data. The folder must exist, and `LOOK` is `calendar`, `scenes` or `stickers`. Emoji only appear on Windows, whose emoji font is used:

```bash
flutter test test/look_shots.dart --dart-define=LOOK=calendar --dart-define=OUT=C:/some/folder
```

</details>

## Contributing

Bug reports and pull requests are welcome. For a change to the code:

1. Fork the repository and create a branch.
2. Add tests for new behavior.
3. Make sure it still works offline: saving must never depend on the cloud.
4. Open a pull request that says what changed, with screenshots if it can be seen.

## License

[MIT](LICENSE). The bundled fonts are under the SIL Open Font License; their licenses are in [assets/google_fonts](assets/google_fonts).
