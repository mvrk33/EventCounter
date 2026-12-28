import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/hive_boxes.dart';
import '../app_icon.dart';
import '../app_icon_picture.dart';
import '../look.dart';
import '../look_colours.dart';
import '../look_picker.dart';
import '../look_views.dart';
import 'colour_parts.dart';
import 'event_page.dart';
import 'look_parts.dart';
import 'own_colour_page.dart';

/// The way to [LookColoursPage] in the settings.
class LookColoursRow extends ConsumerWidget {
  const LookColoursRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final LookStyle style = LookStyle.of(context);
    return LookSection(
      child: LookRow(
        icon: Icons.palette_outlined,
        title: 'Look and colours',
        subtitle: ref.watch(lookProvider).title,
        trailing: <Widget>[
          ExcludeSemantics(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: <Widget>[
                for (final Color color in <Color>[
                  style.button ?? style.accent,
                  style.soft,
                  style.ground,
                ])
                  Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: color,
                      border: Border.all(color: style.dim),
                    ),
                  ),
              ],
            ),
          ),
        ],
        sign: const Icon(Icons.chevron_right_rounded, size: 22),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const LookColoursPage()),
        ),
      ),
    );
  }
}

/// The look, light or dark, and the colours. Everything applies at once.
class LookColoursPage extends ConsumerWidget {
  const LookColoursPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLook look = ref.watch(lookProvider);
    final LookColours colours = ref.watch(lookColoursProvider);
    final LookColoursNotifier notifier = ref.read(lookColoursProvider.notifier);
    final LookStyle style = LookStyle.of(context);
    // The colours of the look, for what is in use now.
    final LookStyle base = look.views.style(Theme.of(context).brightness);

    Widget accent(String name, Tint? tint, bool isChosen, VoidCallback onTap) =>
        ColourSwatch(
          name: name,
          accent: styleWith(base, colours.withAccent(tint)),
          isChosen: isChosen,
          onTap: onTap,
        );
    Widget page(String name, Tint? tint, bool isChosen, VoidCallback onTap) =>
        ColourSwatch(
          name: name,
          page: styleWith(
              base, colours.withBackground(tint).change(trueBlack: false)),
          isChosen: isChosen,
          onTap: onTap,
        );
    void openOwn({required bool isAccent}) => Navigator.of(context).push(
          MaterialPageRoute<void>(
              builder: (_) => OwnColourPage(isAccent: isAccent)),
        );
    void openAccent() => openOwn(isAccent: true);
    void openBackground() => openOwn(isAccent: false);

    return LookSettingsPage(
      page: LookPage.settings,
      title: 'Look and colours',
      subtitle: 'Every change shows at once',
      children: <Widget>[
        const LookSection(title: 'Look', child: LookPicker()),
        LookSection(
          title: 'Light or dark',
          child: look.views.onlyBrightness != null
              ? Text('${look.title} is always dark.', style: _small(style))
              : WordChoice<ThemeMode>(
                  choices: const <(ThemeMode, String)>[
                    (ThemeMode.light, 'Light'),
                    (ThemeMode.dark, 'Dark'),
                    (ThemeMode.system, 'As the phone'),
                  ],
                  chosen: ref.watch(themeModeProvider),
                  onChanged: (ThemeMode mode) {
                    ref.read(themeModeProvider.notifier).state = mode;
                    Hive.box<dynamic>(HiveBoxes.settings)
                        .put(themeModeKey, mode.name);
                  },
                ),
        ),
        LookSection(
          title: 'Accent colour',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SwatchGrid(
                children: <Widget>[
                  for (final MapEntry<String, Tint?>(:String key, :Tint? value)
                      in readyAccents.entries)
                    accent(
                        key,
                        value,
                        colours.accent == value,
                        () => notifier
                            .change((LookColours c) => c.withAccent(value))),
                  if (readyAccents.containsValue(colours.accent))
                    ColourSwatch(
                        name: 'Your own', isChosen: false, onTap: openAccent)
                  else
                    accent('Your own', colours.accent, true, openAccent),
                ],
              ),
              const SizedBox(height: 6),
              Text('Also colours your events, folders and pictures',
                  style: _small(style)),
            ],
          ),
        ),
        LookSection(
          title: 'Background',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (colours.trueBlack)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    'With true black, pages stay black in the dark. This '
                    'then colours cards and lines.',
                    style: _small(style),
                  ),
                ),
              SwatchGrid(
                children: <Widget>[
                  for (final MapEntry<String, Tint?>(:String key, :Tint? value)
                      in readyBackgrounds.entries)
                    page(
                        key,
                        value,
                        colours.background == value,
                        () => notifier.change(
                            (LookColours c) => c.withBackground(value))),
                  if (readyBackgrounds.containsValue(colours.background))
                    ColourSwatch(
                        name: 'Your own',
                        isChosen: false,
                        onTap: openBackground)
                  else
                    page('Your own', colours.background, true, openBackground),
                ],
              ),
            ],
          ),
        ),
        if (AppIconService.isSupported) const _AppIconSection(),
        LookSection(
          isLast: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final (
                    IconData icon,
                    String title,
                    String subtitle,
                    bool isOn,
                    LookColours Function(LookColours) toggle
                  ) in <(
                IconData,
                String,
                String,
                bool,
                LookColours Function(LookColours)
              )>[
                (
                  Icons.contrast_rounded,
                  'True black',
                  'In the dark, pages are fully black',
                  colours.trueBlack,
                  (LookColours c) => c.change(trueBlack: !c.trueBlack),
                ),
                (
                  Icons.text_increase_rounded,
                  'Stronger text',
                  'Small grey words are easier to read',
                  colours.strongText,
                  (LookColours c) => c.change(strongText: !c.strongText),
                ),
              ])
                LookRow(
                  icon: icon,
                  title: title,
                  subtitle: subtitle,
                  trailing: <Widget>[
                    Switch(
                        value: isOn, onChanged: (_) => notifier.change(toggle)),
                  ],
                  onTap: () => notifier.change(toggle),
                ),
              if (colours.hasOwnColours)
                LookRow(
                  icon: Icons.undo_rounded,
                  title: 'Original colours',
                  subtitle: 'Those the look came with',
                  onTap: () {
                    notifier.change((LookColours c) =>
                        c.withAccent(null).withBackground(null));
                    showColoursUndo(
                      context,
                      () => notifier.change((LookColours c) => c
                          .withAccent(colours.accent)
                          .withBackground(colours.background)),
                    );
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }

}

TextStyle _small(LookStyle style) => style.body(
    textStyle: TextStyle(fontSize: 14, height: 1.35, color: style.dim));

class _AppIconSection extends ConsumerWidget {
  const _AppIconSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppIcon icon = ref.watch(appIconProvider);
    final bool follows = ref.watch(keptIconProvider) == null;
    void change() =>
        ref.read(keptIconProvider.notifier).keep(follows ? icon : null);
    return LookSection(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          LookRow(
            leading: AppIconPicture(icon, size: 48),
            title: 'App icon',
            subtitle: 'Follows look and accent',
            trailing: <Widget>[
              Switch(value: follows, onChanged: (_) => change()),
            ],
            onTap: change,
          ),
          const SizedBox(height: 6),
          Text(
            'Changes when you leave the app. On some phones, the icon has to '
            'be put on the home screen again.',
            style: _small(LookStyle.of(context)),
          ),
        ],
      ),
    );
  }
}

/// [undo] must also work when the page is closed.
void showColoursUndo(BuildContext context, VoidCallback undo) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: const Text('Colours changed'),
      // It would stay for good otherwise.
      persist: false,
      action: SnackBarAction(label: 'Undo', onPressed: undo),
    ));
}
