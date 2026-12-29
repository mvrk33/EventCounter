
import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/auth/screens/app_lock_screen.dart';
import 'package:event_counter/features/auth/screens/lock_step_screen.dart';
import 'package:event_counter/features/auth/screens/login_screen.dart';
import 'package:event_counter/features/auth/screens/restore_data_screen.dart';
import 'package:event_counter/features/events/widgets/event_widget_dialog.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/pages/look_home.dart';
import 'package:event_counter/features/looks/pages/look_parts.dart';
import 'package:event_counter/features/looks/pages/search_page.dart';
import 'package:event_counter/features/settings/last_synced.dart';
import 'package:event_counter/features/settings/screens/about_screen.dart';
import 'package:event_counter/features/settings/screens/account_screen.dart';
import 'package:event_counter/features/settings/screens/files_screen.dart';
import 'package:event_counter/features/settings/screens/settings_screen.dart';
import 'package:event_counter/features/settings/widgets/settings_tiles.dart';
import 'package:event_counter/features/settings/widgets/sync_paused_banner.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
// ignore: depend_on_referenced_packages
import 'package:local_auth_platform_interface/local_auth_platform_interface.dart';
import 'package:material_ui/material_ui.dart';

import '../core/fake_devices.dart' show careTask, event, habit;
import 'classic_app.dart';

/// Answers the lock at once.
class _Prompt extends LocalAuthPlatform {
  _Prompt(this.answer);

  /// Null for a phone without a screen lock.
  bool? answer;

  @override
  Future<bool> deviceSupportsBiometrics() async => answer != null;

  @override
  Future<bool> isDeviceSupported() async => answer != null;

  @override
  Future<bool> authenticate({
    required String localizedReason,
    required Iterable<AuthMessages> authMessages,
    AuthenticationOptions options = const AuthenticationOptions(),
  }) async {
    if (error case final Object error) throw error;
    return answer!;
  }

  /// Thrown instead of an answer.
  Object? error;
}

class _Cloud extends TestSync {
  _Cloud(super.auth, this.summary);

  final CloudBackupSummary summary;
  bool isLocked = false;

  @override
  CloudEncryptionStatus get encryptionStatus =>
      isLocked ? CloudEncryptionStatus.locked : CloudEncryptionStatus.off;

  @override
  Future<CloudBackupSummary> getCloudBackupSummary() async => summary;

  @override
  Future<RestoreResult> restoreAll() async =>
      const RestoreResult(restored: 0, decryptionFailures: 9);
}

const CloudBackupSummary _full = CloudBackupSummary(
    eventsCount: 41, habitsCount: 6, foldersCount: 4, careCount: 1);
const CloudBackupSummary _none =
    CloudBackupSummary(eventsCount: 0, habitsCount: 0);
const CloudBackupSummary _unknown =
    CloudBackupSummary(eventsCount: 0, habitsCount: 0, failed: true);

/// The colour that is really behind [box].
Color _behind(Element box) {
  Color? found;
  box.visitAncestorElements((Element e) {
    final Widget widget = e.widget;
    final Color? color = switch (widget) {
      Material(type: MaterialType.transparency) => null,
      Material(:final Color? color) => color,
      ColoredBox(:final Color color) => color,
      DecoratedBox(decoration: BoxDecoration(:final Color? color)) => color,
      CustomPaint(painter: WavePainter(:final Color color)) => color,
      _ => null,
    };
    if (color == null || color.a < 1) return true;
    found = color;
    return false;
  });
  return found!;
}

void main() {
  useClassicApp();

  /// Each page as it is seen, by a name for the test.
  final Map<String, Future<Widget> Function(WidgetTester)> pages =
      <String, Future<Widget> Function(WidgetTester)>{
    'lock': (_) async {
      LocalAuthPlatform.instance = _Prompt(false);
      return AppLockScreen(onUnlocked: () => fail('Must stay locked'));
    },
    'lock step': (_) async => const LockStepScreen(),
    'login': (_) async => const LoginScreen(),
    'account': (WidgetTester tester) async {
      auth.user = TestUser(displayName: 'Alexandria Papadopoulou-Montgomery');
      await tester.runAsync(() async {
        await sync.synchronize();
        // Shows the way back to older data too.
        await sync.startFresh();
      });
      return const AccountScreen();
    },
    'account of a guest': (_) async => const AccountScreen(),
    'restore': (_) async {
      auth.user = TestUser();
      sync = _Cloud(auth, _full);
      return const RestoreDataScreen();
    },
    'unreadable backup': (_) async {
      auth.user = TestUser();
      sync = _Cloud(auth, _full);
      return const RestoreDataScreen();
    },
    'no backup': (_) async {
      auth.user = TestUser();
      sync = _Cloud(auth, _none);
      return const RestoreDataScreen();
    },
    'unknown backup': (_) async {
      auth.user = TestUser();
      sync = _Cloud(auth, _unknown);
      return const RestoreDataScreen();
    },
    'items of another account': (WidgetTester tester) async {
      auth.user = TestUser();
      await tester.runAsync(() async {
        await eventsBox.put('a', event('a'));
        await Hive.box<dynamic>(HiveBoxes.syncMeta)
            .put('local_owner_uid', 'user-0');
      });
      return const RestoreDataScreen();
    },
    'settings': (WidgetTester tester) async {
      auth.user = TestUser();
      await tester.runAsync(sync.synchronize);
      return const SettingsScreen();
    },
    'settings of a guest': (_) async => const SettingsScreen(),
    'settings with a paused backup': (_) async {
      auth.user = TestUser();
      sync = _Cloud(auth, _full)..isLocked = true;
      return const SettingsScreen();
    },
    'files': (WidgetTester tester) async {
      await tester.runAsync(() => eventsBox.put('a', event('a')));
      return const FilesScreen();
    },
    'files with nothing to export': (_) async => const FilesScreen(),
    'about': (_) async => const AboutScreen(),
    'widget dialog': (_) async => EventWidgetDialog(
        event: event('e', title: 'A long summer weekend in Copenhagen')
            .copyWith(date: DateTime.now().add(const Duration(days: 20)))),
  };

  Future<void> show(WidgetTester tester, Widget page,
      {AppLook look = AppLook.classic,
      Brightness brightness = Brightness.light,
      Size size = const Size(390, 800),
      double scale = 1}) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.runAsync(() =>
        Hive.box<dynamic>(HiveBoxes.settings).put(lookSettingKey, look.name));
    await showApp(
        tester,
        MaterialApp(
          theme: look.theme(brightness),
          // The first page has no colour of its own.
          home: Material(
              color: look
                  .theme(brightness)
                  .extension<LookStyle>()!
                  .ground,
              child: page),
        ));
  }

  /// Text in too small a space is cut off without an error.
  void checkFits(WidgetTester tester) {
    expect(tester.takeException(), isNull);
    for (final RenderParagraph text
        in tester.renderObjectList<RenderParagraph>(find.byType(RichText))) {
      if (text.maxLines == 1) continue;
      expect(text.getMaxIntrinsicHeight(text.constraints.maxWidth),
          lessThanOrEqualTo(text.size.height + 1),
          reason: text.text.toPlainText());
    }
  }

  for (final AppLook look in AppLook.values) {
    for (final Brightness brightness in Brightness.values) {
      for (final MapEntry<String, Future<Widget> Function(WidgetTester)> page
          in pages.entries) {
        final String name = '${page.key}, ${look.name} ${brightness.name}';

        testWidgets('can be read and used: $name', (WidgetTester tester) async {
          final SemanticsHandle semantics = tester.ensureSemantics();
          await show(tester, await page.value(tester),
              look: look, brightness: brightness, size: const Size(390, 1400));
          if (page.key == 'unreadable backup') {
            await tapText(tester, 'Restore backup');
            expect(find.text('This backup cannot be opened'), findsOneWidget);
          }
          for (final Element text in find.byType(RichText).evaluate()) {
            final RichText widget = text.widget as RichText;
            final Color? color = widget.text.style?.color;
            if (color == null) continue;
            final bool isIcon =
                widget.text.style?.fontFamily == 'MaterialIcons';
            // Emoji have colours of their own.
            if (!isIcon &&
                !widget.text.toPlainText().contains(RegExp('[A-Za-z0-9]'))) {
              continue;
            }
            expect(contrast(color, _behind(text)),
                greaterThanOrEqualTo(isIcon ? 3 : 4.5),
                reason: widget.text.toPlainText());
          }
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(
              tester, meetsGuideline(labeledTapTargetGuideline));
          semantics.dispose();
          await closeApp(tester);
        });

        for (final (Size size, double scale) in const <(Size, double)>[
          (Size(320, 600), 1),
          (Size(320, 600), 2),
          (Size(640, 320), 1),
          (Size(640, 320), 2),
        ]) {
          testWidgets('fits: $name, $size x $scale',
              (WidgetTester tester) async {
            await show(tester, await page.value(tester),
                look: look, brightness: brightness, size: size, scale: scale);
            if (page.key == 'unreadable backup') {
              await tapText(tester, 'Restore backup');
            }
            checkFits(tester);
            // Everything can be reached.
            final Finder last = find.byWidgetPredicate((Widget w) =>
                w is ButtonStyleButton && w.enabled ||
                w is SettingsTile && w.onTap != null);
            await tester.ensureVisible(last.last);
            await settleApp(tester);
            checkFits(tester);
            expect(last.last.hitTestable(), findsOneWidget);
            await closeApp(tester);
          });
        }
      }
    }
  }

  testWidgets('the lock says what is wrong in plain words, and opens',
      (WidgetTester tester) async {
    final _Prompt prompt = _Prompt(null);
    LocalAuthPlatform.instance = prompt;
    int unlocked = 0;
    await show(tester, AppLockScreen(onUnlocked: () => unlocked++));
    expect(find.textContaining('Set up a screen lock'), findsOneWidget);
    prompt.answer = false;
    await tapText(tester, 'Unlock');
    expect(find.text('Could not unlock. Try again.'), findsOneWidget);
    expect(unlocked, 0);
    prompt.answer = true;
    await tapText(tester, 'Unlock');
    expect(unlocked, 1);
    await closeApp(tester);
  });

  testWidgets('what the account offers are buttons for screen readers',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    auth.user = TestUser();
    await show(tester, const AccountScreen(), size: const Size(390, 1400));
    for (final String label in <String>[
      'Clear cloud backup',
      'Sign out',
      'Delete account',
    ]) {
      expect(tester.getSemantics(find.text(label)),
          isSemantics(isButton: true, hasTapAction: true),
          reason: label);
    }
    semantics.dispose();
    await closeApp(tester);
  });

  testWidgets('what the settings offer is named for screen readers',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await show(tester, const SettingsScreen(), size: const Size(390, 2800));
    for (final Pattern label in <Pattern>[
      RegExp('^Keep your events safe\n'),
      'Theme and colours',
      'Folders',
      'All reminders',
      RegExp('^End-to-end encryption\n'),
      RegExp('^Backup and files\n'),
      RegExp('^About'),
    ]) {
      expect(tester.getSemantics(find.bySemanticsLabel(label)),
          isSemantics(isButton: true, hasTapAction: true),
          reason: '$label');
    }
    semantics.dispose();
    await closeApp(tester);
  });

  for (final AppLook look in AppLook.values) {
    testWidgets('no name is broken in its tile: ${look.name}',
        (WidgetTester tester) async {
      for (final double width in <double>[320, 360, 412]) {
        for (final double scale in <double>[1, 1.15, 1.3, 1.5, 2]) {
          await show(tester, const SettingsScreen(),
              look: look, size: Size(width, 3000), scale: scale);
          for (final String name in <String>['Look', 'Folders', 'Reminders']) {
            final RenderParagraph text = tester.renderObject<RenderParagraph>(
                find.descendant(
                    of: find.descendant(
                        of: find.byType(SettingsShortcuts),
                        matching: find.text(name)),
                    matching: find.byType(RichText)));
            expect(text.getMaxIntrinsicWidth(double.infinity),
                lessThanOrEqualTo(text.constraints.maxWidth),
                reason: '$name, $width x $scale');
          }
          await closeApp(tester);
        }
      }
    });
  }

  testWidgets('starting fresh is only offered with a backup, and asks first',
      (WidgetTester tester) async {
    for (final CloudBackupSummary summary in <CloudBackupSummary>[
      _none, _unknown, _full, //
    ]) {
      auth.user = TestUser();
      sync = _Cloud(auth, summary);
      await tester.runAsync(() => eventsBox.put('a', event('a')));
      await show(tester, const RestoreDataScreen());
      expect(find.text('Start fresh'),
          summary == _full ? findsOneWidget : findsNothing);
      if (summary == _full) {
        expect(find.text('41 events, 6 habits, 4 folders and 1 reminder'),
            findsOneWidget);
        await tapText(tester, 'Start fresh');
        expect(find.text('Start fresh?'), findsOneWidget);
        await tapText(tester, 'Cancel');
        expect(eventsBox.length, 1);
      }
      await closeApp(tester);
    }
  });

  testWidgets('says when it was synced like any other date',
      (WidgetTester tester) async {
    await show(tester, const Scaffold());
    final BuildContext context = tester.element(find.byType(Scaffold));
    final DateTime now = DateTime(2026, 3, 1, 12);
    String at(DateTime? day) => lastSyncedText(context, day, now: now);
    expect(at(null), 'Not synced yet');
    expect(at(DateTime(2026, 3, 1, 9, 5)), 'Last synced today, 9:05 AM');
    expect(at(DateTime(2026, 2, 28, 22, 58)),
        'Last synced yesterday, 10:58 PM');
    expect(at(DateTime(2020, 2, 3, 22, 58)),
        'Last synced ${shortDate(DateTime(2020, 2, 3))}, 10:58 PM');
    await closeApp(tester);
  });

  for (final AppLook look in AppLook.values) {
    testWidgets('a paused backup is said above what is due: ${look.name}',
        (WidgetTester tester) async {
      auth.user = TestUser();
      sync = _Cloud(auth, _full)..isLocked = true;
      await tester.runAsync(() async {
        await eventsBox.put('a', event('a'));
        await careBox.put('c', careTask('c'));
      });
      await show(tester, const LookHome(),
          look: look, size: const Size(390, 1600));
      expect(find.byType(SyncPausedBanner), findsOneWidget);
      expect(tester.getTopLeft(find.byType(SyncPausedBanner)).dy,
          lessThan(tester.getTopLeft(find.textContaining('Due today')).dy));
      await closeApp(tester);
    });

    testWidgets('all kinds of results begin at the same edge: ${look.name}',
        (WidgetTester tester) async {
      await tester.runAsync(() async {
        await eventsBox.put('a', event('a', title: 'Walk one'));
        await careBox.put('c', careTask('c', title: 'Walk two'));
        await habitsBox.put('h', habit('h').copyWith(title: 'Walk three'));
      });
      await show(tester, const SearchPage(), look: look);
      await tester.enterText(find.byType(TextField), 'walk');
      await settleApp(tester);
      double left(String text) =>
          tester.getTopLeft(find.text(text, findRichText: true).first).dx;
      expect(left('Walk one'), left('Walk two'));
      expect(left('Walk three'), left('Walk two'));
      await closeApp(tester);
    });
  }

  testWidgets('nothing is hidden behind the name of the developer',
      (WidgetTester tester) async {
    await show(tester, const AboutScreen(), size: const Size(390, 2800));
    for (int i = 0; i < 8; i++) {
      await tester.tap(find.text('Developer'));
      await tester.pump();
    }
    await settleApp(tester);
    expect(find.byType(AlertDialog), findsNothing);
    await closeApp(tester);
  });

  testWidgets('the last step of the start says why the lock stays off',
      (WidgetTester tester) async {
    for (final (_Prompt prompt, String said) in <(_Prompt, String)>[
      (_Prompt(null), 'Set up a screen lock'),
      (_Prompt(false), 'not confirmed'),
      (_Prompt(true)..error = StateError('broken'), 'could not be changed'),
    ]) {
      LocalAuthPlatform.instance = prompt;
      await showScreen(tester, const LockStepScreen(),
          size: const Size(412, 892));
      await tester.tap(find.byType(Switch));
      await tester.pump();
      await tester.pump();
      expect(find.textContaining(said), findsOneWidget);
      // It can be tried again.
      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
      expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNotNull);
      await closeApp(tester);
    }
  });
}
