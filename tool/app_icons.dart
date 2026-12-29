// Writes the app icons for Android: dart run tool/app_icons.dart
// Their drawing and colours are in lib/features/looks/app_icon_art.dart.
import 'dart:io';
import 'dart:math' as math;

import 'package:event_counter/features/looks/app_icon_art.dart';

const String androidResources = 'android/app/src/main/res';

/// All files by their path in [androidResources].
Map<String, String> androidIconFiles() => <String, String>{
      for (final AppIcon icon in AppIcon.values) ...<String, String>{
        'mipmap-anydpi-v26/${icon.resource}.xml': _adaptive(icon),
        'drawable/${icon.resource}_foreground.xml': _vector(
          dp: 108,
          viewport: iconSize,
          body: _parts(icon),
        ),
        'drawable/${icon.resource}_background.xml': _vector(
          dp: 108,
          viewport: iconSize,
          body: _path('M0 0L108 0L108 108L0 108Z', icon.ground) + _waves(),
        ),
        // Android 7 shows icons as they are.
        'mipmap/${icon.resource}.xml': _tile(icon, dp: 48, margin: 1.5),
      },
      'drawable/ic_launcher_monochrome.xml': _vector(
        dp: 108,
        viewport: iconSize,
        body: _path(iconMonochrome, 0xFFFFFFFF),
      ),
      'drawable/ic_notification.xml': _vector(
        dp: 24,
        viewport: 24,
        body: _path(iconNotification, 0xFFFFFFFF),
      ),
      // Behind the icon, the start screen of Android 11 and earlier can be dark.
      'drawable/splash.xml': _tile(AppIcon.classic, dp: 128),
      // From Android 12 on, the system cuts out a circle.
      'drawable-v31/splash.xml': _vector(
        dp: 108,
        viewport: iconSize,
        body: _path('M0 0L108 0L108 108L0 108Z', AppIcon.classic.ground) +
            _waves() +
            _parts(AppIcon.classic),
      ),
    };

void main() {
  for (final MapEntry<String, String>(:String key, :String value)
      in androidIconFiles().entries) {
    File('$androidResources/$key')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(value);
  }
}

const String _note = '<!-- Written by tool/app_icons.dart. -->';
const String _head = '<?xml version="1.0" encoding="utf-8"?>\n$_note\n';
const String _android =
    'xmlns:android="http://schemas.android.com/apk/res/android"';

String _hex(int color) =>
    '#${(color & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

String _number(double value) => value == value.roundToDouble()
    ? '${value.round()}'
    : double.parse(value.toStringAsFixed(2)).toString();

String _adaptive(AppIcon icon) => '$_head'
    '<adaptive-icon $_android>\n'
    '    <background android:drawable="@drawable/${icon.resource}_background" />\n'
    '    <foreground android:drawable="@drawable/${icon.resource}_foreground" />\n'
    '    <monochrome android:drawable="@drawable/ic_launcher_monochrome" />\n'
    '</adaptive-icon>\n';

String _vector(
        {required int dp, required double viewport, required String body}) =>
    '$_head'
    '<vector $_android\n'
    '    android:width="${dp}dp"\n'
    '    android:height="${dp}dp"\n'
    '    android:viewportWidth="${_number(viewport)}"\n'
    '    android:viewportHeight="${_number(viewport)}">\n'
    '$body'
    '</vector>\n';

String _path(String data, int color, {String indent = '    '}) =>
    '$indent<path\n'
    '$indent    android:fillColor="${_hex(color)}"\n'
    '$indent    android:pathData="$data" />\n';

String _waves({String indent = '    '}) => '$indent<path\n'
    '$indent    android:strokeColor="#${iconWaveColor.toRadixString(16).toUpperCase()}"\n'
    '$indent    android:strokeWidth="$iconWaveWidth"\n'
    '$indent    android:pathData="$iconWaves" />\n';

String _parts(AppIcon icon, {String indent = '    '}) => <String>[
      for (final (:String path, :int color) in icon.parts)
        _path(path, color, indent: indent),
    ].join();

/// The icon in its own shape. [margin] is the empty edge.
String _tile(AppIcon icon, {required int dp, double margin = 0}) {
  final double move = margin - iconMargin;
  final String shape =
      _rounded(iconMargin, iconShown, iconShown * iconCorner);
  return _vector(
    dp: dp,
    viewport: iconShown + 2 * margin,
    body: '    <group\n'
        '        android:translateX="${_number(move)}"\n'
        '        android:translateY="${_number(move)}">\n'
        '${_path(shape, icon.ground, indent: '        ')}'
        // Only the lines are cut: a cut edge is not smooth on old phones.
        '        <group>\n'
        '            <clip-path android:pathData="$shape" />\n'
        '${_waves(indent: '            ')}'
        '        </group>\n'
        '${_parts(icon, indent: '        ')}'
        '    </group>\n',
  );
}

/// A square with round corners.
String _rounded(double from, double size, double radius) {
  final double to = from + size;
  // How far the handles of a curve that looks like a quarter of a circle are
  // from its corner.
  final double bend = radius * (1 - 4 / 3 * (math.sqrt(2) - 1));
  String n(double value) => _number(value);
  return 'M${n(from + radius)} ${n(from)}'
      'L${n(to - radius)} ${n(from)}'
      'C${n(to - bend)} ${n(from)} ${n(to)} ${n(from + bend)} ${n(to)} ${n(from + radius)}'
      'L${n(to)} ${n(to - radius)}'
      'C${n(to)} ${n(to - bend)} ${n(to - bend)} ${n(to)} ${n(to - radius)} ${n(to)}'
      'L${n(from + radius)} ${n(to)}'
      'C${n(from + bend)} ${n(to)} ${n(from)} ${n(to - bend)} ${n(from)} ${n(to - radius)}'
      'L${n(from)} ${n(from + radius)}'
      'C${n(from)} ${n(from + bend)} ${n(from + bend)} ${n(from)} ${n(from + radius)} ${n(from)}Z';
}
