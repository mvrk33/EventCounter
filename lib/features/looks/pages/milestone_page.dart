import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../../shared/widgets/fluent_picture.dart';
import '../../events/models/event_model.dart';
import '../../events/providers/events_provider.dart';
import '../../events/providers/filtered_events_provider.dart';
import '../../events/utils/calm.dart';
import '../../events/utils/milestones.dart';
import '../../events/widgets/event_widget_dialog.dart';
import '../../money/money_link.dart';
import '../../money/money_provider.dart';
import '../../money/money_sheet.dart';
import '../../notifications/notification_service.dart';
import '../../notifications/notifications_allowed.dart';
import '../../share/share_card.dart';
import '../../share/share_page.dart';
import '../../share/share_parts.dart';
import '../../share/share_photo.dart';
import '../../share/share_store.dart';
import '../../share/share_words.dart';
import '../../special/fancy.dart';
import '../look_board.dart';
import '../look_views.dart';
import 'event_form_page.dart';
import 'event_page.dart';
import 'look_parts.dart';

/// One milestone, reached or still to come: its card in all styles, the others
/// beside it, and what can be done with it.
class MilestonePage extends ConsumerStatefulWidget {
  const MilestonePage(
      {super.key,
      required this.eventId,
      required this.label,
      this.store = const ShareStore(),
      this.pick = pickPhotos,
      this.share = sharePicture});

  /// Of the event that is saved.
  final String eventId;

  /// "1000 days", see Milestone. The page begins with it.
  final String label;
  final ShareStore store;
  final PicksPhotos pick;
  final SharesPicture share;

  static String routeOf(String eventId, String label) =>
      'milestone/$eventId/$label';

  @override
  ConsumerState<MilestonePage> createState() => _MilestonePageState();
}

class _MilestonePageState extends ConsumerState<MilestonePage>
    with CardMaker<MilestonePage> {
  late String _label = widget.label;

  /// Whether [style] is still the one to begin with.
  bool _isNew = true;

  @override
  late final EventPhotos photos =
      EventPhotos.open(widget.eventId, store: widget.store.photos)
        ..addListener(_onPhotos);

  @override
  PicksPhotos get picks => widget.pick;

  @override
  SharesPicture get shares => widget.share;

  @override
  void dispose() {
    photos
      ..removeListener(_onPhotos)
      ..close();
    super.dispose();
  }

  void _onPhotos() => setState(() {});

  void _openEvent(EventModel event) =>
      Navigator.of(context).push(MaterialPageRoute<void>(
          settings: RouteSettings(name: EventPage.routeOf(event.id)),
          builder: (_) => EventPage(id: event.id)));

  static const List<CountIn> _units = <CountIn>[
    CountIn.days,
    CountIn.months,
    CountIn.years,
  ];

  /// The milestone in another [unit] whose day is the closest to the one that is
  /// shown.
  void _countIn(
      EventModel event, Milestone now, CountIn unit, DateTime today) {
    int away(Milestone m) => DateHelpers.daysBetween(now.day, m.day).abs();
    final List<Milestone> all = milestonesIn(event, today, unit);
    if (all.isEmpty) return;
    setState(() => _label = all
        .reduce((Milestone a, Milestone b) => away(b) < away(a) ? b : a)
        .label);
  }

  void _choose(ShareStyle? chosen) {
    setState(() => style = chosen);
    _saveStyle();
  }

  void _saveStyle() {
    if (style case final ShareStyle style) {
      unawaited(widget.store.save(
          style: style.name,
          isStory: widget.store.isStory,
          hasMark: widget.store.hasMark));
    }
  }

  @override
  void showPhotos() {
    super.showPhotos();
    _saveStyle();
  }

  /// Names, a story and the rest are on that page.
  Future<void> _change(EventModel event, Milestone milestone) async {
    await openShare(context, event,
        openedAs: milestoneEvent(event, milestone).id, store: widget.store);
    // The style and the names can be others now.
    if (mounted) setState(() => _isNew = true);
  }

  /// Only for this milestone. The event and its other milestones keep theirs.
  Future<void> _remind(EventModel event, Milestone milestone) async {
    final EventsNotifier events = ref.read(eventsProvider.notifier);
    if (_goesWithEvent(event, milestone) && _mayRemind(event, milestone)) {
      return _explainReminder(event);
    }
    if (!_mayRemind(event, milestone)) {
      return _offerReminders(event, milestone);
    }
    final bool on = !remindsOfMilestone(event, milestone);
    bool isAllowed = true;
    if (on) {
      try {
        final NotificationService notifications =
            ref.read(notificationServiceProvider);
        isAllowed = await notifications.hasNotificationPermission() ||
            await notifications.requestPermissions(openSettings: false);
      } catch (error) {
        debugPrint('Asking for notifications failed: $error');
      }
    }
    await events.setMilestoneReminder(event.id, milestone, on);
    if (!mounted) return;
    if (on) {
      say(isAllowed
          ? 'You will be reminded of ${milestone.label}, on the day at 9:00.'
          : 'Notifications are off on this phone, so the reminder will not '
              'appear.');
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('No reminder for ${milestone.label}. '
            'Your other reminders stay.'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => unawaited(
              events.setMilestoneReminder(event.id, milestone, true)),
        ),
      ));
  }

  static bool _goesWithEvent(EventModel event, Milestone milestone) =>
      isOwnDay(event, milestone) && event.reminderDays.isNotEmpty;

  /// Whatever was chosen for it alone before the event had reminders.
  static bool _reminds(EventModel event, Milestone milestone) =>
      _goesWithEvent(event, milestone) || remindsOfMilestone(event, milestone);

  /// Whether this phone shows such reminders at all.
  bool _mayRemind(EventModel event, Milestone milestone) =>
      ref.read(notificationsOnProvider) &&
      ref.read(_goesWithEvent(event, milestone)
          ? eventRemindersOnProvider
          : milestoneRemindersOnProvider);

  /// They were switched off in the settings, which only the user may change.
  Future<void> _offerReminders(EventModel event, Milestone milestone) async {
    final bool ofEvents = _goesWithEvent(event, milestone);
    final bool? on = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(!ref.read(notificationsOnProvider)
            ? 'All notifications are off'
            : ofEvents
                ? 'Reminders of events are off'
                : 'Reminders of milestones are off'),
        content: const Text('You switched them off for this phone in Settings, '
            'under Notifications.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Leave them off'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Turn them on'),
          ),
        ],
      ),
    );
    if (on != true || !mounted) return;
    final PhoneSwitch all = ref.read(notificationsOnProvider.notifier);
    await ref
        .read((ofEvents
                ? eventRemindersOnProvider
                : milestoneRemindersOnProvider)
            .notifier)
        .set(true);
    await all.set(true);
    if (mounted && !_reminds(event, milestone)) {
      await _remind(event, milestone);
    }
  }

  /// The third anniversary is the day of the event, which has its own reminders.
  Future<void> _explainReminder(EventModel event) => showDialog<void>(
        context: context,
        builder: (BuildContext context) => AlertDialog(
          title: const Text('Reminded with the event'),
          content: Text('This is the day of the event itself. '
              '${reminderText(event.reminderDays)}, every year.'),
          actions: <Widget>[
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                Navigator.of(this.context).push(MaterialPageRoute<void>(
                    builder: (_) => EventFormPage(existing: event)));
              },
              child: const Text('Change'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final LookStyle look = LookStyle.of(context);
    final DateTime today = ref.watch(todayProvider);
    ref
      ..watch(countInProvider)
      ..watch(countInOfProvider);
    final EventModel? event = ref.watch(eventsProvider.select(
        (List<EventModel> all) =>
            all.where((EventModel e) => e.id == widget.eventId).firstOrNull));
    final Milestone? milestone =
        event == null ? null : milestoneOf(event, _label);
    if (event == null || milestone == null) return _gone(event);

    final ShareStore store = widget.store;
    ShareWords wordsOf(Milestone milestone) => ShareWords.of(event,
        milestone: milestone,
        today: today,
        typed: store.wordsOf(event.id),
        typedPlace: store.placeOf(event.id));
    final ShareWords words = wordsOf(milestone);
    if (_isNew) {
      style = styleFrom(store, words);
      _isNew = false;
    }
    final List<Fancy> fancies = fanciesToShare(event, milestone);
    if (style == null && fancies.isEmpty) style = ShareStyle.own;
    // More than fit, for whoever scrolls.
    final CountIn unit = unitOf(milestone.label);
    final List<Milestone> all = milestonesIn(event, today, unit).toList();
    final List<CountIn> units = <CountIn>[
      for (final CountIn other in _units)
        if (other == unit ||
            milestonesIn(event, today, other, before: 1, after: 1).isNotEmpty)
          other,
    ];
    if (!all.any((Milestone m) => m.label == milestone.label)) {
      all
        ..add(milestone)
        ..sort((Milestone a, Milestone b) => a.day.compareTo(b.day));
    }
    final double side = look.sideSpace ?? 16;
    Widget inside(Widget part) => Padding(
        padding: EdgeInsets.symmetric(horizontal: side), child: part);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: barStyleOn(look.ground),
      child: Scaffold(
        backgroundColor: look.ground,
        appBar: CardBar(
          title: event.title,
          onTitle: () => _openEvent(event),
          action: PopupMenuButton<void>(
            tooltip: 'More',
            icon: const Icon(Icons.more_vert_rounded),
            itemBuilder: (_) => <PopupMenuEntry<void>>[
              PopupMenuItem<void>(
                onTap: () => _change(event, milestone),
                child: const Text('Names, story and more'),
              ),
              PopupMenuItem<void>(
                onTap: () => _openEvent(event),
                child: const Text('Open the event'),
              ),
            ],
          ),
        ),
        // All of it is there at once, so that the card can always be painted.
        body: SingleChildScrollView(
          padding: EdgeInsets.only(
              top: 4, bottom: 20 + MediaQuery.paddingOf(context).bottom),
          child: SafeArea(
            top: false,
            bottom: false,
            child: LookWidth(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: <Widget>[
                  // What is moved to with a finger comes before everything that
                  // can be higher or lower, so that it stays under the finger.
                  inside(SwipedCard<ShareStyle?>(
                    options: stylesOf(words, fancies),
                    chosen: style,
                    onChosen: _choose,
                    child: largeCard(event, words, fancies,
                        isStory: false,
                        hasMark: store.hasMark,
                        reached: milestone.label),
                  )),
                  inside(_when(event, milestone, today)),
                  if (all.length > 1)
                    _Others(
                      side: side,
                      chosen: milestone.label,
                      onChosen: (Milestone m) =>
                          setState(() => _label = m.label),
                      milestones: <(Milestone, bool, Widget)>[
                        for (final Milestone m in all)
                          (
                            m,
                            m.day.isBefore(today) && !isLoss(event),
                            ShareCard(
                                event: event,
                                words: wordsOf(m),
                                hasMark: store.hasMark),
                          ),
                      ],
                    ),
                  if (units.length > 1)
                    inside(ChoiceBar<CountIn>(
                      options: units,
                      label: (CountIn unit) => unit.label,
                      spoken: 'Milestones in ',
                      chosen: unit,
                      onChosen: (CountIn unit) =>
                          _countIn(event, milestone, unit, today),
                    )),
                  for (final Widget part
                      in styleChoice(words, fancies, onChosen: _choose))
                    inside(part),
                  inside(photoStrip()),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: side),
                    child: FilledButton.icon(
                      key: shareKey,
                      onPressed: isBusy ? null : shareCard,
                      icon: const Icon(Icons.share_outlined),
                      label: const Text('Share this card'),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: side),
                    child: _tiles(event, milestone, today),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// "1000 days", and below it "Saturday 2 January, in 3 days". Always two lines,
  /// or everything below would move from one milestone to the next.
  Widget _when(EventModel event, Milestone milestone, DateTime today) {
    final LookStyle look = LookStyle.of(context);
    final int left = DateHelpers.daysBetween(today, milestone.day);
    final String day = longDate(milestone.day);
    TextStyle style(FontWeight weight) => look.body(
        textStyle: TextStyle(
            fontSize: 15.5, height: 1.35, fontWeight: weight, color: look.ink));
    // Also as high where long words are made smaller.
    final double height = MediaQuery.textScalerOf(context).scale(15.5) * 1.35;
    Widget line(String text, FontWeight weight) => SizedBox(
        height: height,
        child: FittedBox(
            fit: BoxFit.scaleDown, child: Text(text, style: style(weight))));
    return Semantics(
      liveRegion: true,
      container: true,
      child: MergeSemantics(
        child: Column(
          children: <Widget>[
            line(milestone.label, FontWeight.w700),
            line(
                switch (left) {
                  < 0 when isLoss(event) => day,
                  < 0 => 'Reached on '
                      '${DateFormat('d MMMM y').format(milestone.day)}',
                  0 => 'Today',
                  1 => '$day, tomorrow',
                  _ => '$day, in ${timeTo(event, milestone)}',
                },
                FontWeight.w400),
          ],
        ),
      ),
    );
  }

  Widget _tiles(EventModel event, Milestone milestone, DateTime today) {
    final bool isAhead = milestone.day.isAfter(today);
    // Changed in the dialog.
    ref
      ..watch(notificationsOnProvider)
      ..watch(eventRemindersOnProvider)
      ..watch(milestoneRemindersOnProvider);
    final bool isReminded =
        _reminds(event, milestone) && _mayRemind(event, milestone);
    final MoneyState money = ref.watch(moneyProvider);
    final EventModel occasion = milestoneEvent(event, milestone);
    final String? planned = plannedText(occasion, event, money);
    final List<Widget> tiles = <Widget>[
      // After the day there is nothing to plan, but maybe still to pay.
      if (money.isThere &&
          (!milestone.day.isBefore(today) ||
              planned != null))
        _Tile(
          picture: goalFor(occasion, event, money) != null &&
                  budgetFor(occasion, event, money) == null
              ? 'wrapped_gift'
              : 'money_bag',
          label: planned ?? 'Plan money',
          isOn: planned != null,
          onTap: () => showMoneySheet(context, event,
              openedAs: occasion.id),
        ),
      if (isAhead)
        _Tile(
          picture: 'bell',
          label: isReminded ? 'Reminder is on' : 'Remind me',
          isOn: isReminded,
          onTap: () => _remind(event, milestone),
        ),
      _Tile(
        picture: 'spiral_calendar',
        // What was reached is not counted to any more.
        label: isAhead ? 'Add to widget' : 'Widget of the event',
        onTap: () => showDialog<void>(
          context: context,
          builder: (_) => EventWidgetDialog(
              event: event, milestone: isAhead ? milestone : null),
        ),
      ),
    ];
    if (isTight(context)) {
      return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: tiles);
    }
    return EvenHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: <Widget>[
          for (final Widget tile in tiles) Expanded(child: tile),
        ],
      ),
    );
  }

  /// The event was deleted, or has another date now.
  Widget _gone(EventModel? event) {
    final LookStyle look = LookStyle.of(context);
    return Scaffold(
      backgroundColor: look.ground,
      appBar: CardBar(title: event?.title ?? ''),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            spacing: 12,
            children: <Widget>[
              const ExcludeSemantics(
                  child: FluentPicture('spiral_calendar', 72)),
              Text(
                event == null
                    ? 'This event is no longer here.'
                    : 'This milestone is no longer here. The date of the event '
                        'may have changed.',
                textAlign: TextAlign.center,
                style: look.body(
                    textStyle: TextStyle(
                        fontSize: 16, height: 1.4, color: look.ink)),
              ),
              if (event != null)
                FilledButton(
                  onPressed: () => Navigator.of(context).pushReplacement(
                      MaterialPageRoute<void>(
                          settings:
                              RouteSettings(name: EventPage.routeOf(event.id)),
                          builder: (_) => EventPage(id: event.id))),
                  child: const Text('Open the event'),
                )
              else if (Navigator.canPop(context))
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Go back'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The milestones of an event side by side, each as its own small card.
class _Others extends StatefulWidget {
  const _Others(
      {required this.milestones,
      required this.chosen,
      required this.onChosen,
      required this.side});

  /// With whether it was reached, and its card.
  final List<(Milestone, bool, Widget)> milestones;
  final String chosen;
  final ValueChanged<Milestone> onChosen;

  /// Left and right of them, inside the part that scrolls.
  final double side;

  @override
  State<_Others> createState() => _OthersState();
}

class _OthersState extends State<_Others> {
  final ScrollController _scroll = ScrollController();
  final GlobalKey _chosenKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _showChosen(isAnimated: false);
  }

  @override
  void didUpdateWidget(_Others old) {
    super.didUpdateWidget(old);
    if (old.chosen != widget.chosen) _showChosen(isAnimated: true);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _showChosen({required bool isAnimated}) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final RenderObject? chosen =
            _chosenKey.currentContext?.findRenderObject();
        if (!mounted || chosen == null) return;
        // Only this row, not the page.
        unawaited(_scroll.position.ensureVisible(chosen,
            alignment: 0.5,
            duration: isAnimated && !MediaQuery.disableAnimationsOf(context)
                ? const Duration(milliseconds: 250)
                : Duration.zero));
      });

  @override
  Widget build(BuildContext context) {
    final LookStyle look = LookStyle.of(context);
    Widget one(Milestone milestone, bool isReached, Widget card) {
      final bool isChosen = milestone.label == widget.chosen;
      final double width = isChosen ? 76 : 62;
      return Semantics(
        key: isChosen ? _chosenKey : null,
        container: true,
        button: true,
        selected: isChosen,
        label: isReached ? '${milestone.label}, reached' : milestone.label,
        excludeSemantics: true,
        onTap: () => widget.onChosen(milestone),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => widget.onChosen(milestone),
          child: Column(
            spacing: 4,
            children: <Widget>[
              Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  Container(
                    width: width,
                    height: width * 1.25,
                    padding: EdgeInsets.all(isChosen ? 2.5 : 0),
                    decoration: BoxDecoration(
                      color: isChosen ? look.accent : null,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    foregroundDecoration: isChosen
                        ? null
                        : BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: look.line)),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(isChosen ? 9.5 : 12),
                      child: RepaintBoundary(
                          child: FittedBox(fit: BoxFit.cover, child: card)),
                    ),
                  ),
                  if (isReached)
                    Positioned(
                      right: -5,
                      top: -5,
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                            color: look.done,
                            shape: BoxShape.circle,
                            border: Border.all(color: look.ground, width: 1.5)),
                        child: Icon(Icons.check_rounded,
                            size: 13, color: look.onDone),
                      ),
                    ),
                ],
              ),
              Text(milestone.label,
                  style: look.body(
                      textStyle: TextStyle(
                          fontSize: 12,
                          height: 1.3,
                          fontWeight:
                              isChosen ? FontWeight.w700 : FontWeight.w500,
                          color: isChosen ? look.ink : look.dim))),
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (_, BoxConstraints room) => SingleChildScrollView(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        // The marks at the corners are higher.
        padding: EdgeInsets.fromLTRB(widget.side, 5, widget.side, 0),
        child: ConstrainedBox(
          constraints:
              BoxConstraints(minWidth: room.maxWidth - 2 * widget.side),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: 8,
            children: <Widget>[
              for (final (Milestone m, bool isReached, Widget card)
                  in widget.milestones)
                one(m, isReached, card),
            ],
          ),
        ),
      ),
    );
  }
}

/// Something to do, with its picture on a small card.
class _Tile extends StatelessWidget {
  const _Tile(
      {required this.picture,
      required this.label,
      this.isOn = false,
      required this.onTap});

  final String picture;
  final String label;
  final bool isOn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final LookStyle look = LookStyle.of(context);
    final bool isRow = isTight(context);
    final Widget text = Text(label,
        textAlign: isRow ? null : TextAlign.center,
        style: look.body(
            textStyle: TextStyle(
                fontSize: 13,
                height: 1.25,
                fontWeight: FontWeight.w600,
                color: look.ink)));
    final Widget image = Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        FluentPicture(picture, 32),
        if (isOn)
          Positioned(
            right: -6,
            bottom: -4,
            child: Container(
              width: 18,
              height: 18,
              decoration:
                  BoxDecoration(color: look.done, shape: BoxShape.circle),
              child: Icon(Icons.check_rounded, size: 13, color: look.onDone),
            ),
          ),
      ],
    );
    final double radius = look.cardRadius.clamp(0, 20);
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: DecoratedBox(
          decoration: look.boxOf(radius),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(radius),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
                child: isRow
                    ? Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Row(
                          spacing: 14,
                          children: <Widget>[image, Expanded(child: text)],
                        ),
                      )
                    : Column(
                        spacing: 6,
                        children: <Widget>[
                          image,
                          // Room for two lines, so that all are as high.
                          Stack(
                            alignment: Alignment.topCenter,
                            children: <Widget>[
                              const ExcludeSemantics(
                                child: Text('\n',
                                    style:
                                        TextStyle(fontSize: 13, height: 1.25)),
                              ),
                              text,
                            ],
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> openMilestone(
        BuildContext context, String eventId, String label) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => MilestonePage(eventId: eventId, label: label),
      settings: RouteSettings(name: MilestonePage.routeOf(eventId, label)),
    ));
