/// Which icon the app has on the home screen of an Android phone. The drawing
/// and the colours are in app_icon_art.dart.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../core/hive_boxes.dart';
import 'app_icon_art.dart';
import 'look.dart';
import 'look_colours.dart';

export 'app_icon_art.dart' show AppIcon;

/// Those of [readyAccents], by the names there.
const Map<String, AppIcon> accentIcons = <String, AppIcon>{
  'Ocean': AppIcon.ocean,
  'Lagoon': AppIcon.lagoon,
  'Forest': AppIcon.forest,
  'Sunset': AppIcon.sunset,
  'Coral': AppIcon.coral,
  'Berry': AppIcon.berry,
  'Lavender': AppIcon.lavender,
  'Graphite': AppIcon.graphite,
};

/// Below this, in percent, a colour counts as a grey.
const int _weak = 25;

/// The icon that goes with a look and the accent chosen on top of it. An own
/// colour gets that of the ready accent with the nearest hue.
AppIcon iconFor(AppLook look, Tint? accent) {
  if (accent == null) {
    return switch (look) {
      AppLook.classic => AppIcon.classic,
      AppLook.tiles => AppIcon.tiles,
      AppLook.colour => AppIcon.colour,
      AppLook.night => AppIcon.night,
      AppLook.blocks => AppIcon.blocks,
    };
  }
  if (accent.strength < _weak) return AppIcon.graphite;
  int distance(AppIcon icon) {
    final int turn = (_tintOf(icon).hue - accent.hue).abs();
    return turn > 180 ? 360 - turn : turn;
  }

  return accentIcons.values
      .where((AppIcon icon) => _tintOf(icon).strength >= _weak)
      .reduce((AppIcon a, AppIcon b) => distance(a) <= distance(b) ? a : b);
}

Tint _tintOf(AppIcon icon) => readyAccents[accentIcons.entries
    .firstWhere((MapEntry<String, AppIcon> e) => e.value == icon)
    .key]!;

const String keptIconKey = 'app_icon';

/// The icon that stays whatever the look and accent are. Null while it follows
/// them.
final NotifierProvider<KeptIcon, AppIcon?> keptIconProvider =
    NotifierProvider<KeptIcon, AppIcon?>(KeptIcon.new);

class KeptIcon extends Notifier<AppIcon?> {
  Box<dynamic>? get _settings => Hive.isBoxOpen(HiveBoxes.settings)
      ? Hive.box<dynamic>(HiveBoxes.settings)
      : null;

  @override
  AppIcon? build() => AppIcon.values.asNameMap()[_settings?.get(keptIconKey)];

  void keep(AppIcon? icon) {
    state = icon;
    _settings?.put(keptIconKey, icon?.name);
  }
}

final Provider<AppIcon> appIconProvider = Provider<AppIcon>((Ref ref) =>
    ref.watch(keptIconProvider) ??
    iconFor(ref.watch(lookProvider), ref.watch(lookColoursProvider).accent));

/// Tells Android which icon to show. To be read once when the app starts.
final Provider<void> appIconSyncProvider = Provider<void>((Ref ref) {
  const AppIconService service = AppIconService();
  ref.listen(appIconProvider, (_, AppIcon icon) => service.choose(icon),
      fireImmediately: true);
});

/// The app's end of AppIcons.kt. Does nothing except on Android.
class AppIconService {
  const AppIconService();

  static const MethodChannel _channel = MethodChannel('event_counter/app');

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Android changes the icon when the user leaves the app, if it is another
  /// one.
  Future<void> choose(AppIcon icon) async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('setAppIcon', icon.alias);
    } on Exception catch (e) {
      debugPrint('setAppIcon failed: $e');
    }
  }
}
