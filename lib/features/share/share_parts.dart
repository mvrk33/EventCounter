import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../events/models/event_model.dart';
import '../events/utils/calm.dart';
import '../events/utils/milestones.dart';
import '../looks/look_views.dart';
import '../looks/pages/look_fields.dart';
import '../looks/pages/look_parts.dart';
import '../special/fancy.dart';
import '../special/widgets/fancy_card.dart';
import 'collage.dart';
import 'share_card.dart';
import 'share_photo.dart';
import 'share_store.dart';
import 'share_words.dart';

/// Hands [png] to the apps of the phone, with nothing else.
Future<void> sharePicture(Uint8List png, Rect? origin) async {
  final Directory dir = await getTemporaryDirectory();
  final File image = File('${dir.path}/$sharedPictureName');
  await image.writeAsBytes(png, flush: true);
  await SharePlus.instance.share(ShareParams(
    files: <XFile>[XFile(image.path, mimeType: 'image/png')],
    sharePositionOrigin: origin,
  ));
}

typedef SharesPicture = Future<void> Function(Uint8List png, Rect? origin);
typedef PicksPhotos = Future<PickedPhotos> Function(int most);

/// The special cards for [event], on the page of [milestone] if there is one: a
/// fancy number of days belongs to its own day.
List<Fancy> fanciesToShare(EventModel event, Milestone? milestone) =>
    isCalm(event)
        ? const <Fancy>[]
        : <Fancy>[
            for (final Fancy fancy in fancyOf(event))
              if (milestone == null ||
                  fancy.kind != FancyKind.fancyCount ||
                  DateUtils.isSameDay(fancy.day, milestone.day))
                fancy,
          ];

/// What the page of an event and that of a milestone share: a card in one of its
/// styles, the photos on it, and the way to other apps.
mixin CardMaker<T extends StatefulWidget> on State<T> {
  final GlobalKey cardKey = GlobalKey();
  final GlobalKey shareKey = GlobalKey();

  EventPhotos get photos;
  PicksPhotos get picks;
  SharesPicture get shares;

  /// Null for a special card.
  ShareStyle? style;

  /// Which of the special cards, if there are several.
  int fancyIndex = 0;
  bool isBusy = false;

  /// The saved style of [store], if this event has it. Photos belong to one event,
  /// so a card with them is only shown first where there are some.
  ShareStyle styleFrom(ShareStore store, ShareWords words) {
    final ShareStyle? saved = ShareStyle.values.asNameMap()[store.style];
    final bool needsPhotos =
        saved == ShareStyle.photo || saved == ShareStyle.collage;
    return saved != null &&
            ShareStyle.of(words).contains(saved) &&
            (!needsPhotos || !photos.isEmpty || photos.isLoading)
        ? saved
        : ShareStyle.own;
  }

  bool get hasPhotoStyle =>
      style == ShareStyle.photo || style == ShareStyle.collage;

  void say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// Photos were added to a card of another style, or more than one to that for
  /// one.
  void showPhotos() => setState(() => style =
      photos.length > 1 || style == ShareStyle.collage
          ? ShareStyle.collage
          : ShareStyle.photo);

  Future<void> pickPhotosNow() async {
    if (isBusy) return;
    hideKeyboard();
    setState(() => isBusy = true);
    try {
      final PickedPhotos picked = await picks(photos.room);
      if (!mounted) {
        for (final ui.Image image in picked.images) {
          image.dispose();
        }
        return;
      }
      if (picked.images.isNotEmpty) {
        photos.add(picked.images);
        // One more for the card with one photo is the one to see.
        if (style == ShareStyle.photo && picked.images.length == 1) {
          photos.swap(0, photos.length - 1);
        } else {
          showPhotos();
        }
      }
      if (picked.unread > 0) {
        say(picked.unread == 1
            ? 'This photo could not be opened.'
            : '${picked.unread} photos could not be opened.');
      } else if (picked.tooMany > 0) {
        say('A card has room for $mostPhotos photos.');
      }
    } catch (error) {
      debugPrint('Photos not picked: $error');
      if (mounted) say('This photo could not be opened.');
    } finally {
      if (mounted) setState(() => isBusy = false);
    }
  }

  Future<void> shareCard() async {
    if (isBusy) return;
    hideKeyboard();
    setState(() => isBusy = true);
    try {
      await WidgetsBinding.instance.endOfFrame;
      final RenderRepaintBoundary card =
          cardKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      // In the units of the card, whatever its size on the screen.
      final ui.Image image = await card.toImage();
      final ByteData? png;
      try {
        png = await image.toByteData(format: ui.ImageByteFormat.png);
      } finally {
        image.dispose();
      }
      final RenderBox? button =
          shareKey.currentContext?.findRenderObject() as RenderBox?;
      await shares(
          png!.buffer.asUint8List(),
          button == null
              ? null
              : button.localToGlobal(Offset.zero) & button.size);
    } catch (error) {
      debugPrint('Card not shared: $error');
      if (mounted) say('The card could not be shared.');
    } finally {
      if (mounted) setState(() => isBusy = false);
    }
  }

  /// The large card, as it will be shared. [reached] is the label of the
  /// milestone it is for.
  Widget largeCard(EventModel event, ShareWords words, List<Fancy> fancies,
      {required bool isStory, required bool hasMark, String? reached}) {
    final LookStyle look = LookStyle.of(context);
    final Fancy? fancy = style == null && fancies.isNotEmpty
        ? fancies[math.min(fancyIndex, fancies.length - 1)]
        : null;
    final bool moves = fancy != null && !isStory && hasMark;
    final String? names = words.typed == '' ? null : words.typed;
    final Size size = ShareCard.sizeOf(isStory: isStory);
    final double height =
        (MediaQuery.sizeOf(context).height * 0.44).clamp(220, 460);
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: height),
        child: AspectRatio(
          aspectRatio: size.aspectRatio,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: look.line),
              boxShadow: look.softShadow,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  ExcludeSemantics(
                    // The one that covers it says the same.
                    excluding: moves,
                    child: FittedBox(
                      child: RepaintBoundary(
                        key: cardKey,
                        child: SizedBox.fromSize(
                          size: size,
                          child: fancy == null
                              ? ShareCard(
                                  event: event,
                                  words: words,
                                  style: style ?? ShareStyle.own,
                                  isStory: isStory,
                                  hasMark: hasMark,
                                  photos: photos.images)
                              : FancyCard(
                                  fancy: fancy,
                                  event: event,
                                  isStory: isStory,
                                  hasMark: hasMark,
                                  names: names,
                                  reached: reached),
                        ),
                      ),
                    ),
                  ),
                  // Moves on the page; what is shared is the still one below it.
                  if (moves)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      child: MovingFancyCard(
                          key: ObjectKey(fancy.kind),
                          fancy: fancy,
                          event: event,
                          names: names,
                          reached: reached),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Rings, Photo, Collage, Dots and Simple, and before them what is special.
  /// Null stands for the special cards.
  List<ShareStyle?> stylesOf(ShareWords words, List<Fancy> fancies) =>
      <ShareStyle?>[
        if (fancies.isNotEmpty) null,
        ...ShareStyle.of(words),
      ];

  List<Widget> styleChoice(ShareWords words, List<Fancy> fancies,
          {required ValueChanged<ShareStyle?> onChosen}) =>
      <Widget>[
        ChoiceBar<ShareStyle?>(
          options: stylesOf(words, fancies),
          label: (ShareStyle? s) => s?.label(words) ?? 'Special',
          spoken: 'Style: ',
          chosen: style,
          onChosen: onChosen,
        ),
        // Always there, or it would push away what is below.
        if (fancies.length > 1)
          ChoiceBar<int>(
            options: <int>[for (int i = 0; i < fancies.length; i++) i],
            label: (int i) => fancies[i].title,
            spoken: 'Special card: ',
            chosen: style == null ? fancyIndex : -1,
            onChosen: (int i) {
              fancyIndex = i;
              onChosen(null);
            },
          ),
      ];

  Widget photoStrip() => PhotoStrip(
        photos: photos,
        isForOne: style == ShareStyle.photo,
        onShow: hasPhotoStyle ? null : showPhotos,
        onAdd: isBusy ? null : pickPhotosNow,
      );
}

/// A card that follows the finger to the left and right, to the next of the
/// [options] and back. The bar below it does the same for those who tap.
class SwipedCard<T> extends StatefulWidget {
  const SwipedCard(
      {super.key,
      required this.options,
      required this.chosen,
      required this.onChosen,
      required this.child});

  final List<T> options;
  final T chosen;
  final ValueChanged<T> onChosen;
  final Widget child;

  @override
  State<SwipedCard<T>> createState() => _SwipedCardState<T>();
}

class _SwipedCardState<T> extends State<SwipedCard<T>>
    with SingleTickerProviderStateMixin {
  /// How far the card is from its place, in its own width.
  late final AnimationController _place =
      AnimationController.unbounded(vsync: this, value: 0);
  bool _isLeaving = false;

  @override
  void dispose() {
    _place.dispose();
    super.dispose();
  }

  /// By [by] places, or null at the end.
  T? _next(int by, {required void Function() atEnd}) {
    final int index = widget.options.indexOf(widget.chosen) + by;
    if (index >= 0 && index < widget.options.length) {
      return widget.options[index];
    }
    atEnd();
    return null;
  }

  Future<void> _go(double to) async {
    if (MediaQuery.disableAnimationsOf(context)) {
      _place.value = to;
      return;
    }
    await _place
        .animateTo(to,
            duration: const Duration(milliseconds: 170), curve: Curves.easeOut)
        .orCancel;
  }

  Future<void> _release(double speed) async {
    if (_isLeaving) return;
    final double at = _place.value;
    bool isEnd = false;
    // To the left is on to the next one.
    final int by = at < 0 ? 1 : -1;
    final bool isMeant =
        at.abs() > 0.28 || (speed.abs() > 500 && speed.sign == at.sign);
    final T? next = _next(by, atEnd: () => isEnd = true);
    try {
      if (!isMeant || isEnd || at == 0) return await _go(0);
      _isLeaving = true;
      await _go(-by * 1.15);
      if (!mounted) return;
      widget.onChosen(next as T);
      // The new one comes from the other side.
      _place.value = by * 1.15;
      await _go(0);
    } on TickerCanceled {
      // The page was closed.
    } finally {
      _isLeaving = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.options.length < 2) return widget.child;
    return LayoutBuilder(
      builder: (_, BoxConstraints room) => GestureDetector(
        // Screen readers have the bar.
        excludeFromSemantics: true,
        onHorizontalDragUpdate: (DragUpdateDetails drag) {
          if (_isLeaving) return;
          final double to = _place.value + drag.delta.dx / room.maxWidth;
          bool isEnd = false;
          _next(to < 0 ? 1 : -1, atEnd: () => isEnd = true);
          // It gives a little where nothing follows.
          _place.value = isEnd ? to.clamp(-0.08, 0.08) : to;
        },
        onHorizontalDragEnd: (DragEndDetails drag) =>
            unawaited(_release(drag.primaryVelocity ?? 0)),
        onHorizontalDragCancel: () => unawaited(_release(0)),
        child: AnimatedBuilder(
          animation: _place,
          child: widget.child,
          builder: (_, Widget? child) => Transform.translate(
            offset: Offset(_place.value * room.maxWidth, 0),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Some choices on one tinted pill, the chosen one on a white one. In several
/// lines where they do not fit into one.
class ChoiceBar<T> extends StatelessWidget {
  const ChoiceBar({
    super.key,
    required this.options,
    required this.label,
    this.spoken = '',
    required this.chosen,
    required this.onChosen,
  });

  final List<T> options;
  final String Function(T option) label;

  /// What screen readers say before the label.
  final String spoken;
  final T chosen;
  final ValueChanged<T> onChosen;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    TextStyle words(bool isChosen) => style.body(
        textStyle: TextStyle(
            fontSize: 13.5,
            height: 1.25,
            fontWeight: isChosen ? FontWeight.w700 : FontWeight.w500,
            color: isChosen ? style.ink : style.dim));
    final TextPainter painter = TextPainter(
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context));
    // As wide as its words when chosen, so that nothing moves.
    final List<double> widths = <double>[
      for (final T option in options)
        math.max(
            48,
            (painter
                      ..text = TextSpan(
                          text: label(option),
                          style: DefaultTextStyle.of(context)
                              .style
                              .merge(words(true)))
                      ..layout())
                    .width +
                10),
    ];
    painter.dispose();
    final double all = widths.fold(0, (double a, double b) => a + b);
    final double widest = widths.fold(0, math.max);

    Widget choice(T option, {double? width}) {
      final bool isChosen = option == chosen;
      return Semantics(
        container: true,
        button: true,
        selected: isChosen,
        label: '$spoken${label(option)}',
        excludeSemantics: true,
        onTap: () => onChosen(option),
        child: InkWell(
          onTap: () => onChosen(option),
          borderRadius: BorderRadius.circular(24),
          child: Container(
            width: width,
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Container(
              alignment: Alignment.center,
              padding: EdgeInsets.symmetric(
                  horizontal: width == null ? 14 : 2, vertical: 6),
              decoration: BoxDecoration(
                color: !isChosen
                    ? null
                    : style.isDark
                        ? Color.lerp(style.soft, style.ink, 0.2)
                        : style.card,
                borderRadius: BorderRadius.circular(20),
                boxShadow: !isChosen || style.isDark
                    ? null
                    : const <BoxShadow>[
                        BoxShadow(
                            offset: Offset(0, 1),
                            blurRadius: 4,
                            color: Color(0x1A000000)),
                      ],
              ),
              child: Text(label(option),
                  textAlign: TextAlign.center, style: words(isChosen)),
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints room) {
        const double edge = 3;
        final double width = room.maxWidth - 2 * edge;
        final bool isOneLine = all <= width;
        final bool isEven = widest * options.length <= width;
        return Material(
          type: MaterialType.transparency,
          child: Stack(
            children: <Widget>[
              // Lower than what can be tapped.
              Positioned.fill(
                top: 4,
                bottom: 4,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: style.isDark
                        ? style.soft
                        : Color.lerp(style.ground, style.ink, 0.07),
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: edge),
                child: isOneLine
                    ? Row(
                        children: <Widget>[
                          for (final (int i, T option) in options.indexed)
                            choice(option,
                                width: isEven
                                    ? width / options.length
                                    : widths[i] +
                                        (width - all) / options.length),
                        ],
                      )
                    : Center(
                        heightFactor: 1,
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          children: <Widget>[
                            for (final T option in options)
                              IntrinsicWidth(child: choice(option)),
                          ],
                        ),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// The photos of a card in a row. A tap on one and then on another swaps them, or
/// it can be removed.
class PhotoStrip extends StatefulWidget {
  const PhotoStrip(
      {super.key,
      required this.photos,
      required this.isForOne,
      this.onShow,
      required this.onAdd});

  final EventPhotos photos;

  /// Whether the card shows only the first one: then a tap shows another.
  final bool isForOne;

  /// Shows a card with photos, where another one is shown.
  final VoidCallback? onShow;
  final VoidCallback? onAdd;

  @override
  State<PhotoStrip> createState() => _PhotoStripState();
}

class _PhotoStripState extends State<PhotoStrip> {
  int? _tapped;

  int? get _chosen => widget.photos.isEmpty
      ? null
      : widget.isForOne
          ? 0
          : _tapped != null && _tapped! < widget.photos.length
              ? _tapped
              : null;

  void _tap(int i) {
    if (widget.onShow case final VoidCallback show) {
      // The one that was tapped is the first on it.
      if (i > 0) widget.photos.swap(0, i);
      return show();
    }
    final int? chosen = _chosen;
    if (chosen == null) {
      setState(() => _tapped = i);
    } else {
      setState(() => _tapped = null);
      widget.photos.swap(chosen, i);
    }
  }

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final EventPhotos photos = widget.photos;
    final TextStyle small = style.body(
        textStyle: TextStyle(fontSize: 13, height: 1.35, color: style.dim));
    final Widget note = Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text('Photos stay on this phone and are not in your backup.',
          textAlign: TextAlign.center, style: small),
    );
    if (photos.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: <Widget>[AddPhotos(onTap: widget.onAdd), note],
      );
    }
    final int? chosen = _chosen;
    final List<ui.Image> images = photos.images;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: <Widget>[
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (final (int i, ui.Image image) in images.indexed)
              Semantics(
                container: true,
                button: true,
                selected: i == chosen,
                label: 'Photo ${i + 1} of ${images.length}',
                hint: widget.isForOne
                    ? 'Shows it on the card'
                    : chosen == null
                        ? 'Chooses it to swap or remove'
                        : i == chosen
                            ? null
                            : 'Swaps it with photo ${chosen + 1}',
                onTap: () => _tap(i),
                excludeSemantics: true,
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => _tap(i),
                    child: Container(
                      width: 52,
                      height: 52,
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            width: 2.5,
                            color:
                                i == chosen ? style.accent : Colors.transparent),
                      ),
                      child: ClipRRect(
                          borderRadius: BorderRadius.circular(9),
                          child: CardPhoto(image)),
                    ),
                  ),
                ),
              ),
            if (photos.room > 0)
              Tooltip(
                message: 'Add photos',
                excludeFromSemantics: true,
                child: Semantics(
                  container: true,
                  button: true,
                  label: 'Add photos',
                  onTap: widget.onAdd,
                  excludeSemantics: true,
                  child: SizedBox(
                    width: 52,
                    height: 52,
                    child: _Dashed(
                      onTap: widget.onAdd,
                      radius: 14,
                      child: Icon(Icons.add_rounded, color: style.ink),
                    ),
                  ),
                ),
              ),
          ],
        ),
        // As high in either case, as this changes with the style of the card.
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Center(
          child: chosen != null ? Center(
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: <Widget>[
                if (images.length > 1)
                  Text(
                      widget.isForOne
                          ? 'Tap another one to show it.'
                          : 'Tap another one to swap them.',
                      style: small),
                TextButton.icon(
                  onPressed: () {
                    setState(() => _tapped = null);
                    photos.removeAt(chosen);
                  },
                  icon: const Icon(Icons.delete_outline_rounded, size: 20),
                  label: const Text('Remove photo'),
                ),
              ],
            ),
          ) : Text(
              images.length == 1
                  ? 'Add one more, or tap the photo to remove it.'
                  : 'Tap a photo to swap or remove it.',
              textAlign: TextAlign.center,
              style: small),
        )),
        note,
      ],
    );
  }
}

/// "Add photos" where there are none yet.
class AddPhotos extends StatelessWidget {
  const AddPhotos({super.key, required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return Semantics(
      container: true,
      button: true,
      label: 'Add photos',
      onTap: onTap,
      excludeSemantics: true,
      child: _Dashed(
        onTap: onTap,
        radius: 18,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 6,
            children: <Widget>[
              Icon(Icons.add_rounded, size: 20, color: style.ink),
              Flexible(
                child: Text('Add photos',
                    style: style.body(
                        textStyle: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: style.ink))),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Dashed extends StatelessWidget {
  const _Dashed(
      {required this.onTap, required this.radius, required this.child});

  final VoidCallback? onTap;
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(radius),
          child: CustomPaint(
            painter: _DashPainter(LookStyle.of(context).dim, radius),
            child: child,
          ),
        ),
      );
}

class _DashPainter extends CustomPainter {
  const _DashPainter(this.color, this.radius);

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color.withValues(alpha: 0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final Path edge = Path()
      ..addRRect(RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1), Radius.circular(radius)));
    for (final ui.PathMetric line in edge.computeMetrics()) {
      final int count = (line.length / 11).round();
      final double step = line.length / count;
      for (int i = 0; i < count; i++) {
        canvas.drawPath(
            line.extractPath(i * step, i * step + step * 0.55), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) =>
      old.color != color || old.radius != radius;
}

/// The top of a page about one card: the way back, and the title in the middle.
class CardBar extends StatelessWidget implements PreferredSizeWidget {
  const CardBar({super.key, required this.title, this.action, this.onTitle});

  final String title;
  final Widget? action;

  /// Opens what the title names.
  final VoidCallback? onTitle;

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return AppBar(
      toolbarHeight: 56,
      titleSpacing: 0,
      leadingWidth: 72,
      centerTitle: true,
      automaticallyImplyLeading: false,
      leading: Navigator.canPop(context)
          ? const Center(child: RoundGround(child: BackButton()))
          : null,
      // A long one ends before the buttons.
      title: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: _title(context, style),
      ),
      actions: <Widget>[
        if (action case final Widget action) RoundGround(child: action),
        const SizedBox(width: 13),
      ],
    );
  }

  Widget _title(BuildContext context, LookStyle style) {
    final Widget text = Text(title,
        overflow: TextOverflow.ellipsis,
        textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4),
        style: style.heading(
            textStyle: TextStyle(
                fontSize: 17, fontWeight: FontWeight.w600, color: style.ink)));
    if (onTitle == null) return text;
    return Tooltip(
      message: 'Open the event',
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTitle,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const SizedBox(width: 10),
              Flexible(child: text),
              Icon(Icons.chevron_right_rounded, color: style.dim),
            ],
          ),
        ),
      ),
    );
  }
}
