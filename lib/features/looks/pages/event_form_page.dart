import 'package:flex_color_picker/flex_color_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants.dart';
import '../../../shared/utils/date_helpers.dart';
import '../../events/models/event_model.dart';
import '../../events/models/suggestion_result.dart';
import '../../events/providers/events_provider.dart';
import '../../events/providers/filtered_events_provider.dart';
import '../../events/utils/event_emoji_bank.dart';
import '../../events/utils/suggestion_engine.dart';
import '../../events/widgets/custom_day_dialog.dart';
import '../../notifications/notification_service.dart';
import '../look.dart';
import '../look_views.dart';
import 'event_page.dart';
import 'look_parts.dart';

/// Colours that work in every look, with white text on them.
const List<int> eventColors = <int>[
  0xFFC42F45, 0xFFB24A00, 0xFF8A5A00, 0xFF2F7A36, //
  0xFF0A6F6A, 0xFF0B6078, 0xFF1C5FB8, 0xFF1E2A78,
  0xFF6A45B0, 0xFFA8327D, 0xFF6B4A3F, 0xFF4A5468,
];

/// Creates an event, or edits [existing]: name and date first, the rest folded.
class EventFormPage extends ConsumerStatefulWidget {
  const EventFormPage({super.key, this.existing, this.opensNotes = false});

  final EventModel? existing;

  /// For someone who wants to write them, as they are folded otherwise.
  final bool opensNotes;

  @override
  ConsumerState<EventFormPage> createState() => _EventFormPageState();
}

class _EventFormPageState extends ConsumerState<EventFormPage> {
  static const List<int> _reminderChoices = <int>[0, 1, 3, 7, 14, 30];

  /// For any event, below those of its category.
  static const List<String> _commonEmojis = <String>[
    '❤️', '🎂', '🎉', '✈️', '⭐', '💼', //
    '🎓', '🩺', '🏆', '💪', '🏠', '🎁',
  ];

  /// The small word before a day, which goes with it: "Dentist on Friday".
  static final RegExp _beforeDay = RegExp(
      r'\b(on|by) +(?=((next|this) +)?'
      r'(today|tomorrow|(mon|tues|wednes|thurs|fri|satur|sun)day)\b)',
      caseSensitive: false);

  /// What is left around a day that was taken out: "Party !", "Dentist," and
  /// "'s dinner".
  static final RegExp _leftovers =
      RegExp(r"(^|\s)['’]s\b|\s+(?=[,.!?])|^[\s,:–-]+|[\s,:–-]+$");

  final ScrollController _scroll = ScrollController();
  late final TextEditingController _title =
      TextEditingController(text: widget.existing?.title);
  late final TextEditingController _notes =
      TextEditingController(text: widget.existing?.notes);
  late final TextEditingController _emoji =
      TextEditingController(text: _draft.emoji);

  /// An item of the to do list that is typed but not yet added.
  final TextEditingController _item = TextEditingController();

  /// The event as it would be saved, apart from the texts.
  late EventModel _draft;
  late final EventModel _start;

  /// The event as the form shows it untouched, for telling what was changed.
  late final EventModel _untouched;
  late bool _countUp;

  /// What the user picked is never replaced by a suggestion.
  final Set<String> _touched = <String>{};

  /// What the name says about the event, if that is clear enough.
  SuggestionResult? _guess;
  bool _refusesGuesses = false;

  /// Below the name until it changes again.
  List<String> _likelyCategories = const <String>[];

  /// Whether the emoji changes with the category. Not if the user picked it,
  /// now or when the event was made.
  late bool _emojiFollows;

  /// On offer besides [_reminderChoices], whether they are chosen or not.
  late final Set<int> _ownReminders;

  /// On offer besides [eventColors], whether they are chosen or not.
  late final Set<int> _ownColors;

  /// The permission may be changed in the settings of the phone.
  late final AppLifecycleListener _listener;
  bool _isAllowed = true;
  bool _showsReminders = false;
  late bool _showsNotes = widget.opensNotes;
  bool _showsDetails = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final DateTime now = DateTime.now();
    final EventModel? existing = widget.existing;
    _draft = existing ??
        EventModel(
          id: '',
          title: '',
          date: DateTime(now.year, now.month, now.day + 7),
          category: 'Other',
          color: eventColors[7],
          emoji: '⭐',
          notes: '',
          mode: EventMode.countdown,
          reminderDays: const <int>[0, 1],
          countUnit: EventCountUnit.days,
          createdAt: now,
          updatedAt: now,
        );
    _start = _draft;
    _ownReminders = _start.reminderDays.toSet();
    _ownColors = <int>{_start.color};
    _emojiFollows = <String>{'⭐', EventEmojiBank.primary(_start.category)}
        .contains(_start.emoji);
    _countUp = existing != null &&
        existing.recurrence != EventRecurrence.once &&
        existing.mode == EventMode.countup;
    _untouched = _event;
    if (existing != null) {
      _touched.addAll(<String>[
        'emoji', 'color', 'category', 'repeat', 'date', 'reminders', //
      ]);
    }
    _listener = AppLifecycleListener(onResume: _checkPermission);
    _checkPermission();
  }

  @override
  void dispose() {
    _listener.dispose();
    _scroll.dispose();
    _title.dispose();
    _notes.dispose();
    _emoji.dispose();
    _item.dispose();
    super.dispose();
  }

  void _change(String field, EventModel draft) => setState(() {
        _touched.add(field);
        _draft = draft;
      });

  EventModel get _event => _draft.copyWith(
        title: _title.text.trim(),
        notes: _notes.text.trim(),
        mode: EventModel.modeFor(_draft.date, _draft.recurrence,
            countUp: _countUp),
        checklistDone: _draft.checklistDone
            .where(_draft.checklist.contains)
            .toList(growable: false),
      );

  bool get _isChanged {
    if (_item.text.trim().isNotEmpty) return true;
    String contents(EventModel e) => (e
            .copyWith(
              reminderDays: e.reminderDays.toList()..sort(),
              checklist: e.checklist.toList()..sort(),
              checklistDone: e.checklistDone.toList()..sort(),
            )
            .toJson()
          ..remove(EventFields.updatedAt))
        .toString();
    return contents(_event) != contents(_untouched);
  }

  void _addItem() {
    final String item = _item.text.trim();
    if (item.isEmpty) return;
    _item.clear();
    // Items are told apart by their text.
    if (_draft.checklist.contains(item)) return;
    _change('checklist',
        _draft.copyWith(checklist: <String>[..._draft.checklist, item]));
  }

  void _toggleItem(String item) {
    final List<String> done = _draft.checklistDone.toList();
    if (!done.remove(item)) done.add(item);
    _change('checklist', _draft.copyWith(checklistDone: done));
  }

  void _onTitle(String title) {
    SuggestionResult? s = _refusesGuesses
        ? null
        : SuggestionEngine.analyze(title.replaceAll(_beforeDay, ''));
    // Nobody is asked here, so half a word is not enough.
    if (s != null && !s.isWholeWord) s = null;
    setState(() {
      _error = null;
      _fillIn(s);
      if (_touched.contains('date')) return;
      // A date from the name stays when its words are taken out of the name.
      if (s?.suggestedDate case final DateTime date) {
        _draft = _draft.copyWith(date: DateHelpers.normalizeDay(date));
        _datedName = s!.cleanedTitle ?? '';
      } else if (!_isAboutDatedName(title)) {
        _draft = _draft.copyWith(date: _start.date);
        _datedName = null;
      }
    });
  }

  /// The name whose date words set the date, without them.
  String? _datedName;

  /// Whether [title] is still about the same: "Dentist with Mum" after "Dentist
  /// tomorrow", but not "Paris trip".
  bool _isAboutDatedName(String title) {
    final String now = title.trim().toLowerCase();
    final String? then = _datedName?.toLowerCase();
    if (then == null || now.isEmpty) return false;
    Set<String> words(String name) =>
        name.split(RegExp(r'[^\p{L}\p{N}]+', unicode: true)).toSet()
          ..remove('');
    return then.startsWith(now) ||
        now.startsWith(then) ||
        words(then).intersection(words(now)).isNotEmpty;
  }

  /// Sets what [s] says, or the usual values, where the user has not chosen.
  void _fillIn(SuggestionResult? s) {
    _guess = s;
    _likelyCategories = _categoriesFor(s);
    if (!_touched.contains('color')) {
      _draft = _draft.copyWith(color: _nearest(s?.primaryColor));
    }
    if (!_touched.contains('category')) {
      _draft = _draft.copyWith(category: s?.primaryCategory ?? 'Other');
      // Once the category is chosen, its emoji stays too.
      if (!_touched.contains('emoji')) _setEmoji(s?.emoji ?? _start.emoji);
    }
    if (!_touched.contains('repeat')) {
      _draft = _draft.copyWith(
          recurrence: s?.suggestedRecurrence ?? EventRecurrence.once);
    }
    if (!_touched.contains('reminders')) {
      final List<int> days = <int>{
        ..._start.reminderDays,
        ...?s?.suggestedReminderDays,
      }.toList()
        ..sort();
      _draft = _draft.copyWith(reminderDays: days);
    }
  }

  void _setEmoji(String emoji) {
    _draft = _draft.copyWith(emoji: emoji);
    _emoji.text = emoji;
  }

  /// Takes back what was guessed, and leaves the name alone from now on.
  void _refuseGuesses() => setState(() {
        if (!_touched.contains('date') && _guess?.suggestedDate != null) {
          _draft = _draft.copyWith(date: _start.date);
        }
        _refusesGuesses = true;
        _fillIn(null);
      });

  static final RegExp _weekday = RegExp(
      r'\b(mon|tues|wednes|thurs|fri|satur|sun)day\b',
      caseSensitive: false);

  /// What is left of "Trip until Sunday", "Dentist (Friday)" and the like.
  static final RegExp _isBroken = RegExp(
      r'(^|\s)(from|to|until|till|before|after|since|every|each|the|and|or|on|by|'
      r'of|for|with|at|in|[-–&+])$|\bfrom to\b|\(\s*\)|,\s*,',
      caseSensitive: false);

  /// The name without the words for its date. Null if it has none, if the event
  /// has another date than they say, or if the rest is no name.
  String? get _nameWithoutDate {
    final DateTime? date = _guess?.suggestedDate;
    if (date == null || !DateHelpers.sameDay(date, _draft.date)) return null;
    final String? name =
        _guess?.cleanedTitle?.replaceAll(_leftovers, '').trim();
    return name == null ||
            name.isEmpty ||
            name == _title.text.trim() ||
            _isBroken.hasMatch(name) ||
            _weekday.allMatches(_title.text).length > 1
        ? null
        : name;
  }

  void _setName(String name) {
    _title.value = TextEditingValue(
        text: name, selection: TextSelection.collapsed(offset: name.length));
    _onTitle(name);
  }

  /// The categories that fit the name. For an event that is renamed, its own
  /// comes first and stays until another is tapped.
  List<String> _categoriesFor(SuggestionResult? s) {
    final EventModel? existing = widget.existing;
    final bool isSettled = existing == null
        ? _touched.contains('category')
        : _title.text.trim() == existing.title.trim() ||
            s?.primaryCategory == existing.category;
    if (s == null || isSettled) return const <String>[];
    return <String>{
      if (existing != null) existing.category,
      s.primaryCategory,
      ...s.disambiguationOptions,
      ...s.secondaryLabels,
    }.take(3).toList();
  }

  void _chooseCategory(String category) => setState(() {
        _touched.add('category');
        if (category == _draft.category) return;
        _draft = _draft.copyWith(category: category);
        if (!_emojiFollows) return;
        _setEmoji(category == widget.existing?.category
            ? _start.emoji
            : EventEmojiBank.primary(category));
      });

  /// The colour of the form that comes closest to a suggested one.
  static int _nearest(int? color) {
    if (color == null) return eventColors[7];
    final Color wanted = Color(color);
    double distance(int other) {
      final Color c = Color(other);
      double square(double x) => x * x;
      return square(c.r - wanted.r) +
          square(c.g - wanted.g) +
          square(c.b - wanted.b);
    }

    return eventColors
        .reduce((int a, int b) => distance(a) <= distance(b) ? a : b);
  }

  /// Keeps one symbol: a new one replaces the old, and words are no symbol.
  void _onEmoji(String text) {
    if (text.trim().isEmpty) return;
    // The new one may stand before the old one.
    final List<String> added = text.characters.toList();
    _draft.emoji.characters.forEach(added.remove);
    // Digits such as 1️⃣ are symbols because of the marks that follow them.
    final RegExp noSymbol =
        RegExp(r'^[\p{L}\p{N}\p{P}\p{Z}\s][^\uFE0F\u20E3]*$', unicode: true);
    final String emoji = added.lastWhere((String c) => !noSymbol.hasMatch(c),
        orElse: () => _draft.emoji);
    _emoji.value = TextEditingValue(
        text: emoji, selection: TextSelection.collapsed(offset: emoji.length));
    _pickEmoji(emoji);
  }

  void _pickEmoji(String emoji) {
    _emojiFollows = false;
    _change('emoji', _draft.copyWith(emoji: emoji));
  }

  Future<void> _pickColor() async {
    final Color picked = await showColorPickerDialog(
      context,
      Color(_draft.color),
      // Large enough for a finger.
      width: 48,
      height: 48,
    );
    final int color = picked.toARGB32();
    // The old one if the dialog was cancelled.
    if (!mounted || color == _draft.color) return;
    _ownColors.add(color);
    _change('color', _draft.copyWith(color: color));
  }

  Future<void> _pickDate() async {
    // An imported event may lie outside these.
    final DateTime first = DateTime(1900);
    final DateTime last = DateTime(2100);
    final DateTime date = _draft.date;
    final DateTime? picked = await showDatePicker(
      context: context,
      firstDate: date.isBefore(first) ? date : first,
      lastDate: date.isAfter(last) ? date : last,
      initialDate: date,
    );
    if (picked != null) _change('date', _draft.copyWith(date: picked));
  }

  Future<void> _checkPermission() async {
    try {
      final bool isAllowed = await ref
          .read(notificationServiceProvider)
          .hasNotificationPermission();
      if (mounted) setState(() => _isAllowed = isAllowed);
    } catch (e) {
      // The form also works without knowing it.
      debugPrint('The permission for notifications is not known: $e');
    }
  }

  Future<void> _askForPermission() async {
    try {
      await ref.read(notificationServiceProvider).requestPermissions();
    } catch (e) {
      debugPrint('Asking for notifications failed: $e');
    }
    if (!mounted) return;
    await _checkPermission();
    // Those of the other events were skipped until now.
    if (mounted && _isAllowed) {
      await ref.read(eventsProvider.notifier).refreshReminders();
    }
  }

  Future<void> _pickReminder() async {
    final int? day = await showCustomDayDialog(context);
    if (day == null) return;
    _ownReminders.add(day);
    _change(
        'reminders',
        _draft.copyWith(
            reminderDays: <int>{..._draft.reminderDays, day}.toList()));
  }

  Future<void> _pickDuration() async {
    final Duration? duration = _draft.duration;
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      helpText: 'Select duration',
      // The clock needs more room than a small phone has when it is turned.
      initialEntryMode: MediaQuery.sizeOf(context).height < 400
          ? TimePickerEntryMode.input
          : TimePickerEntryMode.dial,
      initialTime: TimeOfDay(
        // An imported event may last longer than a day.
        hour: (duration?.inHours ?? 1).clamp(0, 23),
        minute: (duration?.inMinutes ?? 0) % 60,
      ),
      // It is no time of the day, so there is no morning and afternoon. Larger
      // numbers would overlap on the clock and push the buttons out.
      builder: (BuildContext context, Widget? child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          alwaysUse24HourFormat: true,
          textScaler:
              MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.2),
        ),
        child: child!,
      ),
    );
    if (picked == null) return;
    final Duration length =
        Duration(hours: picked.hour, minutes: picked.minute);
    _change(
        'duration',
        _draft.copyWith(
            duration: () => length > Duration.zero ? length : null));
  }

  /// The choice is about the day and repetition shown with it, so these stay.
  void _showSinceFirst(bool countUp) => setState(() {
        _touched.addAll(<String>['repeat', 'date']);
        _countUp = countUp;
      });

  Future<void> _close() async {
    if (_saving) return;
    if (_isChanged) {
      final bool? discard = await showDialog<bool>(
        context: context,
        builder: (BuildContext dialogContext) => AlertDialog(
          title: Text(widget.existing == null
              ? 'Discard this event?'
              : 'Discard your changes?'),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Keep editing'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Discard'),
            ),
          ],
        ),
      );
      if (discard != true) return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_title.text.trim().isEmpty) {
      setState(() => _error = 'Give it a name first, like "Paris trip".');
      // The message is at the top, next to the name.
      _scroll.jumpTo(0);
      return;
    }
    _addItem();
    final EventModel event = _event;
    setState(() => _saving = true);
    try {
      await _store(event);
    } catch (e) {
      debugPrint('Saving the event failed: $e');
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Could not save the event. Please try again.')));
      }
      return;
    }
    // Says that it was saved, and where to find it.
    if (mounted) Navigator.of(context).pop(event.category);
  }

  Future<void> _store(EventModel event) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final EventsNotifier events = ref.read(eventsProvider.notifier);
    final bool hasTab =
        ref.read(lookViewsProvider).pages.contains(LookPage.reminders);
    final EventModel? before = widget.existing;
    final bool wantsNotifications = before == null
        ? event.reminderDays.isNotEmpty || event.liveNotification
        : (event.liveNotification && !before.liveNotification) ||
            event.reminderDays
                .any((int day) => !before.reminderDays.contains(day));
    bool allowed = true;
    if (wantsNotifications) {
      final NotificationService notifications =
          ref.read(notificationServiceProvider);
      try {
        if (!await notifications.hasNotificationPermission()) {
          allowed = false;
          allowed = await notifications.requestPermissions(openSettings: false);
        }
        // For the form, which stays open if saving fails.
        _isAllowed = allowed;
      } on Exception catch (e) {
        debugPrint('Asking for notifications failed: $e');
      }
    }
    final String hint = 'Notifications are off, so reminders will not appear. '
        'Turn them on under ${hasTab ? '' : 'Settings > '}Reminders.';
    if (before == null) {
      await events.addEvent(
        title: event.title,
        date: event.date,
        category: event.category,
        color: event.color,
        emoji: event.emoji,
        notes: event.notes,
        reminderDays: event.reminderDays,
        countUnit: event.countUnit,
        recurrence: event.recurrence,
        countUp: _countUp,
        liveNotification: event.liveNotification,
        mood: event.mood,
        checklist: event.checklist,
        checklistDone: event.checklistDone,
        requiresTravel: event.requiresTravel,
        duration: event.duration,
      );
      messenger.showSnackBar(SnackBar(
          content: Text('${event.title}: ${EventCount.of(event).sentence}'
              '${allowed ? '' : '. $hint'}')));
    } else {
      // The stored mode can be older than the date: a countdown that is over.
      await events.saveEdits(_untouched.copyWith(mode: before.mode), event);
      if (!allowed) {
        messenger.showSnackBar(SnackBar(content: Text(hint)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final LookViews views = ref.watch(lookViewsProvider);
    // The count and the quick dates change with the day.
    ref.watch(todayProvider);
    final EventModel event = _event;
    final LookStyle style = LookStyle.of(context);
    final Color color = views.pageColor(context, LookPage.form, event: event);
    final bool isSilent = !_isAllowed &&
        (event.reminderDays.isNotEmpty || event.liveNotification);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, _) {
        if (!didPop) _close();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: barStyleOn(color),
        child: Scaffold(
          backgroundColor: color,
          // While it is saved, nothing may be changed or opened any more.
          body: AbsorbPointer(
              absorbing: _saving,
              child: StatusBarStrip(
                color: views.barColor(context),
                child: ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.only(bottom: 16),
                  children: <Widget>[
                    views.formHeader(
                      context,
                      event,
                      close: IconButton(
                        tooltip: 'Close',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: _close,
                      ),
                    ),
                    for (final Widget part in <Widget>[
                      LookSection(title: 'Name', child: _name(event)),
                      LookSection(title: 'When', child: _when(event)),
                      LookSection(title: 'Repeat', child: _repeat(event)),
                      _Fold(
                        title: 'Reminders',
                        summary: <String>[
                          reminderText(event.reminderDays),
                          if (event.liveNotification)
                            'Shown in your notifications',
                        ].join('\n'),
                        warning: isSilent ? 'Notifications are off' : null,
                        isOpen: _showsReminders,
                        onTap: () =>
                            setState(() => _showsReminders = !_showsReminders),
                        child: _reminders(event, isSilent: isSilent),
                      ),
                      _Fold(
                        title: 'Notes and to do list',
                        summary: _notesSummary(event),
                        isOpen: _showsNotes,
                        onTap: () => setState(() => _showsNotes = !_showsNotes),
                        child: _notesAndItems(event),
                      ),
                      _Fold(
                        title: 'Look and details',
                        summary: _detailsSummary(event),
                        isOpen: _showsDetails,
                        onTap: () =>
                            setState(() => _showsDetails = !_showsDetails),
                        child: _details(event),
                      ),
                    ])
                      // Beside the camera when the phone is turned. The header
                      // draws up to the edge.
                      SafeArea(top: false, bottom: false, child: part),
                  ],
                ),
              )),
          bottomNavigationBar: DecoratedBox(
              decoration: BoxDecoration(
                // Without cards, nothing else ends the page above the button.
                border: style.box == null ? null : Border(top: style.edge),
              ),
              child: SafeArea(
                child: LookWidth(
                    child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                  child: FilledButton(
                    onPressed: _saving ? null : _save,
                    child:
                        Text(widget.existing == null ? 'Save event' : 'Save'),
                  ),
                )),
              )),
        ),
      ),
    );
  }

  /// What is set in a closed part of the form, or what it is for.
  String _summary(List<String?> set, String otherwise) {
    final String text = set.nonNulls.join(', ');
    return text.isEmpty
        ? otherwise
        : '${text[0].toUpperCase()}${text.substring(1)}';
  }

  String _notesSummary(EventModel event) {
    final int open = event.checklist
        .where((String item) => !event.checklistDone.contains(item))
        .length;
    return _summary(<String?>[
      if (open > 0)
        '$open to do'
      else if (event.checklist.isNotEmpty)
        'all done',
      if (event.notes.isNotEmpty) 'notes',
    ], 'What to prepare or remember');
  }

  /// The category may be a guess, so it is said here too.
  String _detailsSummary(EventModel event) => _summary(<String?>[
        if (event.category != 'Other') event.category,
        durationText(event.duration),
        if (event.requiresTravel) 'travel needed',
        moodText(event.mood)?.toLowerCase(),
      ], 'Emoji, colour, category');

  Widget _choice(String label, bool selected, VoidCallback onTap) =>
      LookChoice(label: label, selected: selected, onTap: onTap);

  Widget _name(EventModel event) {
    final String? name = _nameWithoutDate;
    // Another one may have been chosen further down.
    final bool showsCategories = _likelyCategories.contains(event.category);
    final bool isEmpty = _title.text.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        TextField(
          controller: _title,
          autofocus: widget.existing == null,
          textCapitalization: TextCapitalization.sentences,
          onChanged: _onTitle,
          decoration: InputDecoration(
            // Behind a name it would only take up room.
            hintText: isEmpty ? 'What are you counting to?' : null,
            hintMaxLines: 3,
            errorText: _error,
            errorMaxLines: 3,
            suffixIcon: isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear the name',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => _setName(''),
                  ),
          ),
        ),
        if (name != null) ...<Widget>[
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: () => _setName(name),
            child: Text('Use "$name" as the name', textAlign: TextAlign.center),
          ),
        ],
        if (showsCategories) ...<Widget>[
          const SizedBox(height: 12),
          Text(_touched.contains('category')
              ? 'Category'
              : 'Category, guessed from the name'),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final String category in _likelyCategories)
                _choice(category, category == event.category,
                    () => _chooseCategory(category)),
              TextButton(
                onPressed: _refuseGuesses,
                child: const Text('Do not guess'),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _when(EventModel event) {
    final DateTime now = DateTime.now();
    final DateTime lastOfNext = DateTime(now.year, now.month + 2, 0);
    final Map<String, DateTime> quick = <String, DateTime>{
      'Tomorrow': DateTime(now.year, now.month, now.day + 1),
      'In a week': DateTime(now.year, now.month, now.day + 7),
      'In a month': DateTime(now.year, now.month + 1,
          now.day > lastOfNext.day ? lastOfNext.day : now.day),
    };
    final bool isQuick =
        quick.values.any((DateTime d) => DateHelpers.sameDay(d, event.date));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
          for (final MapEntry<String, DateTime> d in quick.entries)
            _choice(d.key, DateHelpers.sameDay(d.value, event.date),
                () => _change('date', _draft.copyWith(date: d.value))),
          _choice('Pick a date', !isQuick, _pickDate),
        ]),
        const SizedBox(height: 10),
        Text('${longDate(event.date)}, ${EventCount.of(event).sentence}'),
        const SizedBox(height: 14),
        const Text('Count in'),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
          for (final (String label, EventCountUnit unit)
              in const <(String, EventCountUnit)>[
            ('Days', EventCountUnit.days),
            ('Months', EventCountUnit.months),
            ('Years', EventCountUnit.years),
          ])
            _choice(label, event.countUnit == unit,
                () => _change('unit', _draft.copyWith(countUnit: unit))),
        ]),
      ],
    );
  }

  Widget _repeat(EventModel event) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
          for (final (String label, EventRecurrence r)
              in const <(String, EventRecurrence)>[
            ('Once', EventRecurrence.once),
            ('Weekly', EventRecurrence.weekly),
            ('Monthly', EventRecurrence.monthly),
            ('Yearly', EventRecurrence.yearly),
          ])
            _choice(label, event.recurrence == r,
                () => _change('repeat', _draft.copyWith(recurrence: r))),
        ]),
        if (event.recurrence != EventRecurrence.once &&
            !event.date.isAfter(DateTime.now())) ...<Widget>[
          const SizedBox(height: 14),
          const Text('Show'),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
            _choice('Days until the next one', !_countUp,
                () => _showSinceFirst(false)),
            _choice('Days since the first one', _countUp,
                () => _showSinceFirst(true)),
          ]),
        ],
      ],
    );
  }

  Widget _reminders(EventModel event, {required bool isSilent}) {
    final List<int> days = <int>{
      ..._reminderChoices,
      ..._ownReminders,
      ...event.reminderDays,
    }.toList()
      ..sort();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (isSilent) ...<Widget>[
          const _Warning('Notifications are off, so nothing will appear.'),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _askForPermission,
            child: const Text('Turn on notifications',
                textAlign: TextAlign.center),
          ),
          const SizedBox(height: 14),
        ],
        Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
          for (final int day in days)
            _choice(
              day == 0
                  ? 'On the day'
                  : '${DateHelpers.plural(day, 'day')} before',
              event.reminderDays.contains(day),
              () => _change(
                'reminders',
                _draft.copyWith(reminderDays: <int>[
                  for (final int other in event.reminderDays)
                    if (other != day) other,
                  if (!event.reminderDays.contains(day)) day,
                ]),
              ),
            ),
          _choice('Other', false, _pickReminder),
        ]),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Keep in my notifications'),
          subtitle: const Text('Shows the date and progress all the time'),
          value: event.liveNotification,
          onChanged: (bool on) =>
              _change('live', _draft.copyWith(liveNotification: on)),
        ),
      ],
    );
  }

  Widget _notesAndItems(EventModel event) {
    final List<String> offered = <String>[
      for (final String item in _guess?.suggestedChecklist ?? const <String>[])
        if (!event.checklist.contains(item)) item,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextField(
          controller: _notes,
          minLines: 2,
          maxLines: 6,
          textCapitalization: TextCapitalization.sentences,
          // Named in the summary.
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(labelText: 'Notes'),
        ),
        const SizedBox(height: 14),
        const Text('To do list'),
        for (final (int i, String item) in event.checklist.indexed)
          Row(children: <Widget>[
            Expanded(
              child: LookCheckRow(
                text: item,
                done: event.checklistDone.contains(item),
                onTap: () => _toggleItem(item),
              ),
            ),
            IconButton(
              tooltip: 'Remove $item',
              icon: const Icon(Icons.close_rounded),
              onPressed: () {
                final List<String> left = event.checklist.toList()..removeAt(i);
                _change(
                  'checklist',
                  _draft.copyWith(
                    checklist: left,
                    // Or it would be done already if it is added again.
                    checklistDone:
                        event.checklistDone.where(left.contains).toList(),
                  ),
                );
              },
            ),
          ]),
        if (offered.isNotEmpty) ...<Widget>[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _change(
              'checklist',
              _draft.copyWith(
                  checklist: <String>[...event.checklist, ...offered]),
            ),
            icon: const Icon(Icons.playlist_add_rounded),
            label:
                Text('Add ${offered.join(', ')}', textAlign: TextAlign.center),
          ),
        ],
        const SizedBox(height: 8),
        TextField(
          controller: _item,
          textCapitalization: TextCapitalization.sentences,
          onSubmitted: (_) => _addItem(),
          decoration: InputDecoration(
            hintText: 'Add an item',
            hintMaxLines: 3,
            suffixIcon: IconButton(
              tooltip: 'Add',
              icon: const Icon(Icons.add_rounded),
              onPressed: _addItem,
            ),
          ),
        ),
      ],
    );
  }

  /// Offers what usually goes with such a name and is not set yet.
  Widget? _detailsOffer(EventModel event) {
    final SuggestionResult? s = _guess;
    if (s == null) return null;
    final Duration? duration =
        !_touched.contains('duration') && durationText(event.duration) == null
            ? s.suggestedDuration
            : null;
    final String? mood =
        !_touched.contains('mood') && moodText(event.mood) == null
            ? s.suggestedMood
            : null;
    final bool travel = !_touched.contains('travel') &&
        !event.requiresTravel &&
        s.requiresTravel;
    final String text = <String?>[
      durationText(duration),
      moodText(mood)?.toLowerCase(),
      if (travel) 'travel needed',
    ].nonNulls.join(', ');
    if (text.isEmpty) return null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: OutlinedButton.icon(
        onPressed: () => setState(() {
          _draft = _draft.copyWith(
            duration: duration == null ? null : () => duration,
            mood: mood == null ? null : () => mood,
            requiresTravel: travel ? true : null,
          );
        }),
        icon: const Icon(Icons.add_rounded),
        label: Text('Set $text', textAlign: TextAlign.center),
      ),
    );
  }

  Widget _details(EventModel event) {
    final List<String> categories = <String>{
      ...AppConstants.predefinedCategories,
      _start.category,
      event.category,
    }.toList();
    final String? ownMood = _start.mood;
    final Set<String?> moods = <String?>{
      null, 'High Energy', 'Low Energy', //
      if (ownMood != null && ownMood.isNotEmpty) ownMood,
    };
    final String? duration = durationText(event.duration);
    final Widget? offer = _detailsOffer(event);
    // An own category has no emojis of its own.
    final List<String> emojis = EventEmojiBank.alternatives(
            AppConstants.predefinedCategories.contains(event.category)
                ? event.category
                : 'Other')
        .take(6)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextField(
          controller: _emoji,
          decoration: const InputDecoration(labelText: 'Emoji'),
          onChanged: _onEmoji,
        ),
        const SizedBox(height: 6),
        Wrap(children: <Widget>[
          for (final String emoji in emojis)
            _emojiChoice(emoji, event.emoji == emoji),
        ]),
        const SizedBox(height: 6),
        Wrap(children: <Widget>[
          for (final String emoji in _commonEmojis)
            if (!emojis.contains(emoji))
              _emojiChoice(emoji, event.emoji == emoji),
        ]),
        const SizedBox(height: 14),
        const Text('Colour'),
        const SizedBox(height: 6),
        Wrap(spacing: 4, runSpacing: 4, children: <Widget>[
          for (final (int i, int color) in eventColors.indexed)
            _colorChoice(color, 'Colour ${i + 1}', color == event.color),
          for (final (int i, int color)
              in _ownColors.where((int c) => !eventColors.contains(c)).indexed)
            _colorChoice(color, i == 0 ? 'Own colour' : 'Own colour ${i + 1}',
                color == event.color),
          _choice('Other colour', false, _pickColor),
        ]),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          initialValue: event.category,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Category'),
          items: <DropdownMenuItem<String>>[
            for (final String category in categories)
              DropdownMenuItem<String>(value: category, child: Text(category)),
          ],
          onChanged: (String? category) => _chooseCategory(category ?? 'Other'),
        ),
        const SizedBox(height: 14),
        if (offer != null) offer,
        const Text('Duration'),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
          _choice('Not set', duration == null,
              () => _change('duration', _draft.copyWith(duration: () => null))),
          _choice(duration ?? 'Choose', duration != null, _pickDuration),
        ]),
        const SizedBox(height: 14),
        const Text('Mood'),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
          for (final String? mood in moods)
            _choice(moodText(mood) ?? mood ?? 'None', event.mood == mood,
                () => _change('mood', _draft.copyWith(mood: () => mood))),
        ]),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Travel needed'),
          value: event.requiresTravel,
          onChanged: (bool on) =>
              _change('travel', _draft.copyWith(requiresTravel: on)),
        ),
      ],
    );
  }

  /// In a look with one left edge, a choice begins there and not the space
  /// around it.
  Widget _atEdge({required double space, required Widget child}) =>
      LookStyle.of(context).sideSpace == null
          ? child
          : Transform.translate(offset: Offset(-space, 0), child: child);

  Widget _colorChoice(int value, String label, bool selected) {
    final Color color = Color(value);
    return _atEdge(
        space: 6,
        child: Semantics(
          button: true,
          selected: selected,
          label: label,
          child: InkResponse(
            onTap: () => _change('color', _draft.copyWith(color: value)),
            child: SizedBox.square(
              dimension: 48,
              child: Center(
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    // Or a colour like that of the card could not be seen.
                    border: Border.all(
                        color: readableOn(LookStyle.of(context).card, color)),
                  ),
                  child: selected
                      ? Icon(Icons.check_rounded, color: inkOn(color))
                      : null,
                ),
              ),
            ),
          ),
        ));
  }

  Widget _emojiChoice(String emoji, bool selected) {
    final LookStyle style = LookStyle.of(context);
    return _atEdge(
        space: 8,
        child: Semantics(
          button: true,
          selected: selected,
          child: InkResponse(
            onTap: () {
              _emoji.text = emoji;
              _pickEmoji(emoji);
            },
            child: Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: selected
                  ? BoxDecoration(
                      color: style.soft,
                      shape: BoxShape.circle,
                      border: Border.all(color: style.accent, width: 2),
                    )
                  : null,
              child: Text(emoji,
                  textScaler: TextScaler.noScaling,
                  style: const TextStyle(fontSize: 24)),
            ),
          ),
        ));
  }
}

/// One of several choices, at least 48 high.
class LookChoice extends StatelessWidget {
  const LookChoice({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final BorderRadius radius = BorderRadius.circular(style.buttonRadius);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? style.accent : style.card,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: selected && style.outline == BorderSide.none
              ? style.edge.copyWith(color: style.accent)
              : style.edge,
        ),
        child: InkWell(
          onTap: onTap,
          customBorder: RoundedRectangleBorder(borderRadius: radius),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(
                    label,
                    style: style.body(
                      textStyle: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: selected ? style.onAccent : style.ink,
                      ),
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
}

/// A line that says what does not work.
class _Warning extends StatelessWidget {
  const _Warning(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final Color color = readableOn(
        style.card, Theme.of(context).colorScheme.error,
        contrast: 4.5);
    return Row(
      children: <Widget>[
        Icon(Icons.notifications_off_outlined, size: 20, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text,
              style: style.body(
                  textStyle: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: color))),
        ),
      ],
    );
  }
}

class _Fold extends StatelessWidget {
  const _Fold({
    required this.title,
    required this.summary,
    this.warning,
    required this.isOpen,
    required this.onTap,
    required this.child,
  });

  final String title;
  final String summary;

  /// Shown below [summary] while the fold is closed.
  final String? warning;
  final bool isOpen;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final bool isCard = style.box == null;
    return LookWidth(
        child: Container(
      margin: EdgeInsets.fromLTRB(20, 0, 20, isCard ? 14 : 0),
      decoration: style.cardBox,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Semantics(
              expanded: isOpen,
              child: ListTile(
                contentPadding: isCard ? null : EdgeInsets.zero,
                minVerticalPadding: isCard ? null : 15,
                title: Text(title,
                    style: style.heading(
                        textStyle: TextStyle(
                            fontSize: 18,
                            height: isCard ? null : 1.25,
                            color: style.ink))),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(summary,
                        style: style.body(
                            textStyle:
                                TextStyle(fontSize: 15, color: style.dim))),
                    if (warning case final String warning when !isOpen)
                      _Warning(warning),
                  ],
                ),
                trailing: Icon(isOpen
                    ? Icons.expand_less_rounded
                    : Icons.expand_more_rounded),
                onTap: onTap,
              ),
            ),
            if (isOpen)
              Padding(
                padding: EdgeInsets.fromLTRB(
                    isCard ? 16 : 0, 0, isCard ? 16 : 0, 16),
                child: DefaultTextStyle.merge(
                  // As in the parts that are always open.
                  style: isCard
                      ? null
                      : Theme.of(context)
                          .textTheme
                          .bodyLarge
                          ?.copyWith(height: 1.4),
                  child: child,
                ),
              ),
          ],
        ),
      ),
    ));
  }
}
