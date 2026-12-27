# Changelog

All notable changes to this project will be documented in this file.

## [1.1.0] - 2026-12-27

### Added
- Optional end-to-end encryption for the cloud backup, protected by your own passphrase.
- Habits in JSON and CSV exports and imports, along with every detail of an event.
- A share button in the event details.
- "Restore older cloud data" on the Account screen, to undo "Start fresh".

### Changed
- The app is called Event Counter everywhere, including notifications and the lock screen.
- Much faster board, search and tab switching, especially with many events.
- Guests go straight to the board when opening the app.
- The home-screen widget counts down by itself every day, without opening the app.
- Android 7 is now the minimum version.

### Fixed
- Event and habit reminders now appear on Android, and come back after a restart.
- Repeating events count down to their next date, and past events count up instead of showing negative days.
- Changing or removing a reminder no longer leaves the old one behind.
- Deleted events and habits no longer come back from the cloud or other devices.
- "Start fresh" no longer downloads the old data again, and asks before removing anything.
- Saving no longer waits for the network, and "Sync now" says when it fails.
- Unlocking the app returns to the same screen without losing unsaved input.

## [1.0.1] - 2026-04-25

### Added
- Home screen filtering and sorting controls for faster event discovery.
- A dedicated filtered events provider to keep search, category, and sorting state centralized.
- Expanded event card presentation with grid support and adaptive density behavior.

### Changed
- Moved signed-in cloud restore into the home experience to keep app startup lighter while preserving local visibility.
- Requested notification permissions after first frame during startup-related flows to reduce critical-path work.
- Updated Android configuration for `compileSdk 35`, `targetSdk 34`, and back-invoked callback support.

### Improved
- Polished the events board and card layouts for a cleaner, more flexible browsing experience.
- Reduced startup overhead and release readiness friction for modern Android builds.

