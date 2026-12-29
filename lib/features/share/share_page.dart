import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../events/models/event_model.dart';
import '../events/utils/milestones.dart';
import '../looks/look_views.dart';
import '../looks/pages/event_tools.dart';
import '../looks/pages/look_fields.dart';
import '../looks/pages/look_parts.dart';
import 'share_card.dart';
import 'share_photo.dart';
import 'share_store.dart';
import 'share_words.dart';

/// Opens the page for a card of [event], or of its milestone if [openedAs] is
/// the id of one.
Future<void> openShare(BuildContext context, EventModel event,
        {String? openedAs}) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => SharePage(event: event, openedAs: openedAs)));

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

/// Shows the card for an event, lets the user change it, and shares it.
class SharePage extends StatefulWidget {
  const SharePage(
      {super.key,
      required this.event,
      this.openedAs,
      this.store = const ShareStore(),
      this.pick = pickPhoto,
      this.share = sharePicture});

  final EventModel event;
  final String? openedAs;
  final ShareStore store;
  final Future<ui.Image?> Function() pick;
  final Future<void> Function(Uint8List png, Rect? origin) share;

  @override
  State<SharePage> createState() => _SharePageState();
}

class _SharePageState extends State<SharePage> {
  final GlobalKey _card = GlobalKey();
  final GlobalKey _button = GlobalKey();
  late final TextEditingController _field;
  late final TextEditingController _placeField;
  final DateTime _today = DateTime.now();

  late final Milestone? _milestone =
      milestoneToShare(widget.event, widget.openedAs, _today);

  String? _typed;
  String? _place;
  late ShareStyle _style;
  late bool _isStory;
  late bool _hasMark;
  ui.Image? _photo;
  bool _isBusy = false;

  ShareWords get _words => ShareWords.of(widget.event,
      milestone: _milestone, today: _today, typed: _typed, typedPlace: _place);

  @override
  void initState() {
    super.initState();
    final ShareStore store = widget.store;
    _typed = store.wordsOf(widget.event.id);
    _place = store.placeOf(widget.event.id);
    final ShareWords words = _words;
    _field = TextEditingController(text: _typed ?? words.suggested);
    _placeField =
        TextEditingController(text: _place ?? words.suggestedPlace ?? '');
    final ShareStyle? saved = ShareStyle.values.asNameMap()[store.style];
    // The photo itself is not kept.
    _style = saved != null &&
            saved != ShareStyle.photo &&
            ShareStyle.of(words).contains(saved)
        ? saved
        : ShareStyle.own;
    _isStory = store.isStory;
    _hasMark = store.hasMark;
  }

  @override
  void dispose() {
    _field.dispose();
    _placeField.dispose();
    _photo?.dispose();
    super.dispose();
  }

  void _save() => unawaited(widget.store
      .save(style: _style.name, isStory: _isStory, hasMark: _hasMark));

  void _write(String text) {
    setState(() => _typed = text.trim() == _words.suggested ? null : text);
    unawaited(widget.store.setWords(widget.event.id, _typed));
  }

  void _writePlace(String text) {
    setState(() => _place = text.trim() == _words.suggestedPlace ? null : text);
    unawaited(widget.store.setPlace(widget.event.id, _place));
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _choose(ShareStyle style) async {
    if (style == ShareStyle.photo && _photo == null) return _pick();
    setState(() => _style = style);
    _save();
  }

  Future<void> _pick() async {
    if (_isBusy) return;
    hideKeyboard();
    setState(() => _isBusy = true);
    try {
      final ui.Image? photo = await widget.pick();
      if (photo == null) return;
      if (!mounted) return photo.dispose();
      final ui.Image? old = _photo;
      setState(() {
        _photo = photo;
        _style = ShareStyle.photo;
      });
      // Still painted until then.
      WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());
    } catch (error) {
      debugPrint('Photo not read: $error');
      if (mounted) _say('This photo could not be opened.');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _share() async {
    if (_isBusy) return;
    hideKeyboard();
    setState(() => _isBusy = true);
    try {
      await WidgetsBinding.instance.endOfFrame;
      final RenderRepaintBoundary card =
          _card.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      // In the units of the card, whatever its size on the screen.
      final ui.Image image = await card.toImage();
      final ByteData? png;
      try {
        png = await image.toByteData(format: ui.ImageByteFormat.png);
      } finally {
        image.dispose();
      }
      final RenderBox? button =
          _button.currentContext?.findRenderObject() as RenderBox?;
      await widget.share(
          png!.buffer.asUint8List(),
          button == null
              ? null
              : button.localToGlobal(Offset.zero) & button.size);
    } catch (error) {
      debugPrint('Card not shared: $error');
      if (mounted) _say('The card could not be shared.');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final ShareWords words = _words;
    final Size card = ShareCard.sizeOf(isStory: _isStory);
    final double height =
        (MediaQuery.sizeOf(context).height * 0.44).clamp(220, 460);
    final double side = style.sideSpace ?? 20;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: barStyleOn(style.ground),
      child: Scaffold(
        backgroundColor: style.ground,
        appBar: const LookBar(title: 'Share'),
        bottomNavigationBar: LookBottomBar(
          child: SizedBox(
            key: _button,
            width: double.infinity,
            child: FilledButton(
              onPressed: _isBusy ? null : _share,
              child: const Text('Share'),
            ),
          ),
        ),
        // All of it is there at once, so that the card can always be painted.
        body: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(side, 4, side, 24),
          child: SafeArea(
            top: false,
            bottom: false,
            child: LookWidth(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 16,
                children: <Widget>[
                  Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: height),
                      child: AspectRatio(
                        aspectRatio: card.aspectRatio,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: style.line),
                            boxShadow: style.softShadow,
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: FittedBox(
                              child: RepaintBoundary(
                                key: _card,
                                child: _cardIn(words, _style),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  _styles(context, words),
                  if (_style == ShareStyle.photo)
                    Align(
                      child: TextButton.icon(
                        onPressed: _isBusy ? null : _pick,
                        icon: const Icon(Icons.photo_outlined),
                        label: const Text('Another photo'),
                      ),
                    ),
                  if (words.suggestedPlace case final String suggested)
                    _textField(
                      controller: _placeField,
                      label: 'Place',
                      suggested: suggested,
                      isChanged: _place != null,
                      onChanged: _writePlace,
                    ),
                  _textField(
                    controller: _field,
                    label: words.field.label,
                    hint: switch (words.field) {
                      CardField.company => 'Who comes along?',
                      CardField.names || CardField.name => 'Who is it about?',
                      CardField.own => null,
                    },
                    suggested: words.suggested,
                    isChanged: _typed != null,
                    onChanged: _write,
                  ),
                  PillSwitch(
                    isWide: true,
                    first: const ('Post', 'Post'),
                    second: const ('Story', 'Story'),
                    isSecond: _isStory,
                    onChanged: (bool isStory) {
                      setState(() => _isStory = isStory);
                      _save();
                    },
                  ),
                  LookTiles(
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Small “Event Counter” on the card'),
                      value: _hasMark,
                      onChanged: (bool on) {
                        setState(() => _hasMark = on);
                        _save();
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _textField({
    required TextEditingController controller,
    required String label,
    String? hint,
    required String suggested,
    required bool isChanged,
    required ValueChanged<String> onChanged,
  }) =>
      TextField(
        controller: controller,
        onChanged: onChanged,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.done,
        inputFormatters: <TextInputFormatter>[
          LengthLimitingTextInputFormatter(80),
        ],
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          hintMaxLines: 2,
          floatingLabelBehavior: FloatingLabelBehavior.always,
          suffixIcon: !isChanged
              ? null
              : IconButton(
                  tooltip: 'As it was',
                  icon: const Icon(Icons.undo_rounded),
                  onPressed: () {
                    controller.text = suggested;
                    onChanged(suggested);
                  },
                ),
        ),
      );

  ShareCard _cardIn(ShareWords words, ShareStyle style, {bool? isStory}) =>
      ShareCard(
        event: widget.event,
        words: words,
        style: style,
        isStory: isStory ?? _isStory,
        hasMark: _hasMark,
        photo: _photo,
      );

  Widget _styles(BuildContext context, ShareWords words) {
    final LookStyle style = LookStyle.of(context);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints room) {
        const double space = 10;
        // Two in a row where the names of the styles need the width.
        final int inRow = isTight(context) ? 2 : 4;
        final double width =
            math.min(110, (room.maxWidth - (inRow - 1) * space) / inRow);
        return Center(
          child: SizedBox(
            width: inRow * width + (inRow - 1) * space,
            child: Wrap(
              spacing: space,
              runSpacing: space,
              children: <Widget>[
                for (final ShareStyle one in ShareStyle.of(words))
                  Semantics(
                    button: true,
                    selected: one == _style,
                    label: 'Style: ${one.label(words)}',
                    onTap: () => _choose(one),
                    excludeSemantics: true,
                    child: SizedBox(
                      width: width,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _choose(one),
                        child: Column(
                          spacing: 4,
                          children: <Widget>[
                            Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                    width: 2.5,
                                    // A white card has an edge as well.
                                    color: one == _style
                                        ? style.accent
                                        : style.line),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: AspectRatio(
                                  aspectRatio: 1080 / 1350,
                                  child: RepaintBoundary(
                                    child: FittedBox(
                                        child: _cardIn(words, one,
                                            isStory: false)),
                                  ),
                                ),
                              ),
                            ),
                            Text(one.label(words),
                                textAlign: TextAlign.center,
                                style: style.body(
                                    textStyle: TextStyle(
                                        fontSize: 13,
                                        color: style.ink,
                                        fontWeight: one == _style
                                            ? FontWeight.w700
                                            : FontWeight.w500))),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
