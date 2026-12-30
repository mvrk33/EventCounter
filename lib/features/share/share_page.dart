import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/utils/date_helpers.dart';
import '../events/models/event_model.dart';
import '../events/providers/filtered_events_provider.dart';
import '../events/utils/milestones.dart';
import '../looks/look_views.dart';
import '../looks/pages/look_fields.dart';
import '../looks/pages/look_parts.dart';
import '../special/fancy.dart';
import 'share_card.dart';
import 'share_parts.dart';
import 'share_photo.dart';
import 'share_store.dart';
import 'share_words.dart';

export 'share_parts.dart' show sharePicture;

/// Opens the page for a card of [event], or of its milestone if [openedAs] is
/// the id of one. [store] is that of the page below. With [special] it begins
/// with this special card.
Future<void> openShare(BuildContext context, EventModel event,
        {String? openedAs,
        ShareStore store = const ShareStore(),
        FancyKind? special}) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
        settings: RouteSettings(name: SharePage.routeOf(event.id)),
        builder: (_) => SharePage(
            event: event,
            openedAs: openedAs,
            store: store,
            special: special)));

/// Shows the card for an event, lets the user change it, and shares it.
class SharePage extends ConsumerStatefulWidget {
  const SharePage(
      {super.key,
      required this.event,
      this.openedAs,
      this.store = const ShareStore(),
      this.special,
      this.pick = pickPhotos,
      this.share = sharePicture});

  /// To see whether it is open already.
  static String routeOf(String id) => 'share/$id';

  final EventModel event;
  final String? openedAs;
  final ShareStore store;

  /// The special card that was tapped, or null for the usual style.
  final FancyKind? special;
  final PicksPhotos pick;
  final SharesPicture share;

  @override
  ConsumerState<SharePage> createState() => _SharePageState();
}

class _SharePageState extends ConsumerState<SharePage>
    with CardMaker<SharePage> {
  late final TextEditingController _field;
  late final TextEditingController _placeField;

  /// The page can stay open over midnight.
  late DateTime _today;
  late Milestone? _milestone;
  late List<Fancy> _fancies;

  void _setDay(DateTime today) {
    _today = today;
    _milestone = milestoneToShare(widget.event, widget.openedAs, today);
    _fancies = fanciesToShare(widget.event, _milestone);
  }

  /// What is on the card then follows, but nothing that the user has chosen.
  void _onDay(DateTime? _, DateTime today) {
    setState(() {
      _setDay(today);
      if (style == null && _fancies.isEmpty) style = ShareStyle.own;
      final ShareWords words = _words;
      if (_typed == null) _field.text = words.suggested;
      if (_place == null) _placeField.text = words.suggestedPlace ?? '';
    });
  }

  @override
  late final EventPhotos photos = EventPhotos.open(
      savedEventId(widget.event.id),
      store: widget.store.photos);

  @override
  PicksPhotos get picks => widget.pick;

  @override
  SharesPicture get shares => widget.share;

  String? _typed;
  String? _place;

  /// A milestone keeps its own unit until another one is chosen.
  CountIn get _countIn =>
      _chosenCountIn ??
      switch (_milestone?.label) {
        null => DateHelpers.countInFor(widget.event),
        final String label => unitOf(label),
      };
  CountIn? _chosenCountIn;
  late bool _isStory;
  late bool _hasMark;

  ShareWords _wordsIn(CountIn countIn) => ShareWords.of(widget.event,
      milestone: _milestone,
      today: _today,
      typed: _typed,
      typedPlace: _place,
      countIn: countIn);

  ShareWords get _words => _wordsIn(_countIn);

  @override
  void initState() {
    super.initState();
    _setDay(ref.read(todayProvider));
    final ShareStore store = widget.store;
    _typed = store.wordsOf(widget.event.id);
    _place = store.placeOf(widget.event.id);
    final ShareWords words = _words;
    _field = TextEditingController(text: _typed ?? words.suggested);
    _placeField =
        TextEditingController(text: _place ?? words.suggestedPlace ?? '');
    style = styleFrom(store, words);
    final int special =
        _fancies.indexWhere((Fancy fancy) => fancy.kind == widget.special);
    if (special >= 0) {
      style = null;
      fancyIndex = special;
    }
    _isStory = store.isStory;
    _hasMark = store.hasMark;
    photos.addListener(_onPhotos);
  }

  @override
  void dispose() {
    _field.dispose();
    _placeField.dispose();
    photos.removeListener(_onPhotos);
    photos.close();
    super.dispose();
  }

  void _onPhotos() => setState(() {});

  void _save() => unawaited(widget.store.save(
      style: style?.name ?? widget.store.style ?? ShareStyle.own.name,
      isStory: _isStory,
      hasMark: _hasMark));

  @override
  void showPhotos() {
    super.showPhotos();
    _save();
  }

  void _write(String text) {
    setState(() => _typed = text.trim() == _words.suggested ? null : text);
    unawaited(widget.store.setWords(widget.event.id, _typed));
  }

  void _writePlace(String text) {
    setState(() => _place = text.trim() == _words.suggestedPlace ? null : text);
    unawaited(widget.store.setPlace(widget.event.id, _place));
  }

  /// Whether the card says something else in another unit. The age on a birthday
  /// and "Today" are always the same.
  bool get _isCounted {
    if (style == null) return false;
    return CountIn.values
            .map((CountIn countIn) {
              final ShareWords words = _wordsIn(countIn);
              final CardWords said = switch (words.dots) {
                final CardDots dots
                    when style == ShareStyle.days ||
                        (style == ShareStyle.own &&
                            words.kind == CardKind.dots) =>
                  dots.words,
                _ => words.words,
              };
              return '${said.number} ${said.line}';
            })
            .toSet()
            .length >
        1;
  }

  void _choose(ShareStyle? chosen) {
    setState(() => style = chosen);
    _save();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(todayProvider, _onDay);
    final LookStyle look = LookStyle.of(context);
    final ShareWords words = _words;
    final double side = look.sideSpace ?? 16;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: barStyleOn(look.ground),
      child: Scaffold(
        backgroundColor: look.ground,
        appBar: const CardBar(title: 'Share'),
        bottomNavigationBar: LookBottomBar(
          child: SizedBox(
            key: shareKey,
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: isBusy ? null : shareCard,
              icon: const Icon(Icons.share_outlined),
              label: const Text('Share'),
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
                spacing: 12,
                children: <Widget>[
                  SwipedCard<ShareStyle?>(
                    options: stylesOf(words, _fancies),
                    chosen: style,
                    onChosen: _choose,
                    child: largeCard(widget.event, words, _fancies,
                        isStory: _isStory,
                        hasMark: _hasMark,
                        reached: _milestone?.label),
                  ),
                  if (_isCounted)
                    _part('Count in', <Widget>[
                      ChoiceBar<CountIn>(
                        options: CountIn.values,
                        label: (CountIn countIn) => countIn.label,
                        spoken: 'Count in ',
                        chosen: _countIn,
                        onChosen: (CountIn countIn) =>
                            setState(() => _chosenCountIn = countIn),
                      ),
                    ]),
                  _part('Card',
                      styleChoice(words, _fancies, onChosen: _choose)),
                  if (hasPhotoStyle)
                    photoStrip()
                  else if (photos.isEmpty && !photos.isLoading)
                    AddPhotos(onTap: isBusy ? null : pickPhotosNow),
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
                  ChoiceBar<bool>(
                    options: const <bool>[false, true],
                    label: (bool isStory) => isStory ? 'Story' : 'Post',
                    chosen: _isStory,
                    onChosen: (bool isStory) {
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

  Widget _part(String title, List<Widget> children) {
    final LookStyle look = LookStyle.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Semantics(
            header: true,
            child: Text(title,
                style: look.body(
                    textStyle: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: look.ink))),
          ),
        ),
        ...children,
      ],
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
}
