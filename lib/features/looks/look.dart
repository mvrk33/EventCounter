import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/hive_boxes.dart';
import '../../shared/theme/app_theme.dart';
import 'look_views.dart';
import 'views/calendar_views.dart';
import 'views/scenes_views.dart';
import 'views/stickers_views.dart';

const String lookSettingKey = 'look';

/// The designs to choose from in the settings. They change how the app looks,
/// not what it can do.
enum AppLook {
  classic('Classic', 'The design you know'),
  calendar('Calendar page', 'A friendly wall calendar'),
  scenes('Scenes', 'Postcards from the days ahead'),
  stickers('Sticker fun', 'Bright, chunky and cheerful');

  const AppLook(this.title, this.description);

  final String title;
  final String description;

  /// Null for [classic], which has its own screens.
  LookViews? get views => switch (this) {
        AppLook.classic => null,
        AppLook.calendar => const CalendarViews(),
        AppLook.scenes => const ScenesViews(),
        AppLook.stickers => const StickersViews(),
      };

  ThemeData theme(Brightness brightness) {
    final LookViews? views = this.views;
    if (views == null) {
      return brightness == Brightness.dark ? AppTheme.dark() : AppTheme.light();
    }
    // Built once: a new but equal theme would still animate the whole app.
    return _themes[(this, brightness)] ??=
        buildLookTheme(views.style(brightness), brightness);
  }

  static final Map<(AppLook, Brightness), ThemeData> _themes =
      <(AppLook, Brightness), ThemeData>{};
}

final StateProvider<AppLook> lookProvider = StateProvider<AppLook>((Ref ref) {
  final dynamic saved = Hive.isBoxOpen(HiveBoxes.settings)
      ? Hive.box<dynamic>(HiveBoxes.settings).get(lookSettingKey)
      : null;
  return AppLook.values.asNameMap()[saved] ?? AppLook.classic;
});

/// How the look draws. Null for [AppLook.classic].
final Provider<LookViews?> lookViewsProvider = Provider<LookViews?>(
  (Ref ref) => ref.watch(lookProvider).views,
  // Follows the look where only a part of the app has another one.
  dependencies: <ProviderOrFamily>[lookProvider],
);

/// The classic design and the others have separate main screens. Whether the
/// settings are open is kept here, as the look is changed from there.
final StateProvider<bool> settingsOpenProvider =
    StateProvider<bool>((Ref ref) => false);

Future<void> setLook(WidgetRef ref, AppLook look) async {
  ref.read(settingsOpenProvider.notifier).state = true;
  ref.read(lookProvider.notifier).state = look;
  await Hive.box<dynamic>(HiveBoxes.settings).put(lookSettingKey, look.name);
}

/// The standard parts of the app (form, settings, dialogs) in a look's colours,
/// shapes and fonts.
ThemeData buildLookTheme(LookStyle style, Brightness brightness) {
  final bool dark = brightness == Brightness.dark;
  final ColorScheme scheme = ColorScheme.fromSeed(
    seedColor: style.accent,
    brightness: brightness,
  ).copyWith(
    primary: style.accent,
    onPrimary: style.onAccent,
    primaryContainer: style.doneSoft,
    onPrimaryContainer: style.ink,
    surface: style.card,
    onSurface: style.ink,
    onSurfaceVariant: style.dim,
    surfaceContainerLow: style.card,
    surfaceContainerHighest: style.soft,
    outline: style.dim,
    outlineVariant: style.line,
    error: style.error,
  );
  final ThemeData base = AppTheme.build(scheme, style.ground, dark: dark);
  TextStyle body(TextStyle? s) => style.body(textStyle: s);
  final TextTheme text = base.textTheme;
  final RoundedRectangleBorder button = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(style.buttonRadius),
    side: style.outline,
  );
  final TextStyle buttonText = style.body(
      textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700));
  return base.copyWith(
    extensions: <ThemeExtension<dynamic>>[style],
    textTheme: TextTheme(
      displayLarge: style.heading(textStyle: text.displayLarge),
      displayMedium: style.heading(textStyle: text.displayMedium),
      displaySmall: style.heading(textStyle: text.displaySmall),
      headlineLarge: style.heading(textStyle: text.headlineLarge),
      headlineMedium: style.heading(textStyle: text.headlineMedium),
      headlineSmall: style.heading(textStyle: text.headlineSmall),
      titleLarge: style.heading(textStyle: text.titleLarge),
      titleMedium: body(text.titleMedium),
      titleSmall: body(text.titleSmall),
      bodyLarge: body(text.bodyLarge),
      bodyMedium: body(text.bodyMedium),
      bodySmall: body(text.bodySmall),
      labelLarge: body(text.labelLarge),
      labelMedium: body(text.labelMedium),
      labelSmall: body(text.labelSmall),
    ),
    appBarTheme: base.appBarTheme.copyWith(
      titleTextStyle:
          style.heading(textStyle: TextStyle(fontSize: 22, color: style.ink)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: style.button ?? style.accent,
        foregroundColor: style.onButton ?? style.onAccent,
        minimumSize: const Size(48, 54),
        shape: button,
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: style.card,
        foregroundColor: style.ink,
        minimumSize: const Size(48, 50),
        shape: button,
        side: style.edge,
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: style.link,
        minimumSize: const Size(48, 48),
        textStyle: buttonText,
      ),
    ),
    inputDecorationTheme: _fields(style, base),
    // The words of a switch in the form, which have the font of the app in the
    // looks with cards.
    listTileTheme: style.box == null
        ? null
        : base.listTileTheme.copyWith(
            titleTextStyle: style.body(
                textStyle: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: style.ink)),
            subtitleTextStyle: style.body(
                textStyle: TextStyle(fontSize: 14, color: style.dim)),
            iconColor: style.ink,
          ),
    switchTheme: base.switchTheme.copyWith(
      trackOutlineColor: WidgetStateProperty.resolveWith(
          (Set<WidgetState> states) => states.contains(WidgetState.selected)
              ? Colors.transparent
              : style.fieldLine ?? Colors.transparent),
      // Ends where the lines end.
      padding: style.box == null ? null : EdgeInsets.zero,
    ),
    dialogTheme: base.dialogTheme.copyWith(
      titleTextStyle:
          style.heading(textStyle: TextStyle(fontSize: 21, color: style.ink)),
      contentTextStyle: style.body(
          textStyle: TextStyle(fontSize: 15, height: 1.45, color: style.ink)),
    ),
    popupMenuTheme: base.popupMenuTheme.copyWith(
      labelTextStyle: WidgetStatePropertyAll<TextStyle>(style.body(
          textStyle: TextStyle(
              fontSize: 14, fontWeight: FontWeight.w500, color: style.ink))),
    ),
    snackBarTheme: base.snackBarTheme.copyWith(
      contentTextStyle: style.body(
          textStyle: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: base.colorScheme.onInverseSurface)),
    ),
  );
}

InputDecorationThemeData _fields(LookStyle style, ThemeData base) {
  final InputDecorationThemeData fields = base.inputDecorationTheme.copyWith(
    hintStyle: style.body(textStyle: TextStyle(fontSize: 16, color: style.dim)),
    labelStyle:
        style.body(textStyle: TextStyle(fontSize: 16, color: style.dim)),
  );
  if (style.fieldLine == null) return fields;
  OutlineInputBorder border(BorderSide side) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(style.buttonRadius),
      borderSide: side);
  final Color error = base.colorScheme.error;
  return fields.copyWith(
    fillColor: style.card,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
    border: border(style.fieldEdge),
    enabledBorder: border(style.fieldEdge),
    focusedBorder: border(BorderSide(color: style.ink, width: 2)),
    errorBorder: border(BorderSide(color: error, width: 1.5)),
    focusedErrorBorder: border(BorderSide(color: error, width: 2)),
    // Drawn at three quarters of its size, which makes 13.
    floatingLabelStyle:
        style.body(textStyle: TextStyle(fontSize: 13 / 0.75, color: style.dim)),
  );
}

/// The fonts of the looks, from assets/google_fonts. Named one by one: looking
/// them up by name would add the list of all Google fonts, some 25 MB.
enum LookFontFamily {
  plusJakartaSans(GoogleFonts.plusJakartaSans),
  caprasimo(GoogleFonts.caprasimo),
  figtree(GoogleFonts.figtree),
  bagelFatOne(GoogleFonts.bagelFatOne),
  fredoka(GoogleFonts.fredoka),
  rubik(_rubik);

  const LookFontFamily(this._load);

  final TextStyle Function({
    TextStyle? textStyle,
    FontWeight? fontWeight,
    double? letterSpacing,
  }) _load;
}

/// There are files for three weights. For any other google_fonts would look for
/// one that is not there.
TextStyle _rubik(
    {TextStyle? textStyle, FontWeight? fontWeight, double? letterSpacing}) {
  final int weight =
      (fontWeight ?? textStyle?.fontWeight ?? FontWeight.w400).value;
  return GoogleFonts.rubik(
    textStyle: textStyle,
    fontWeight: weight < 500
        ? FontWeight.w400
        : weight < 700
            ? FontWeight.w500
            : FontWeight.w700,
    letterSpacing: letterSpacing,
  );
}

/// The weight must be given here: set afterwards, it would only be imitated.
TextStyle lookFont(LookFontFamily family, TextStyle? style,
        {FontWeight? weight, double? letterSpacing}) =>
    family._load(
        textStyle: style, fontWeight: weight, letterSpacing: letterSpacing);
