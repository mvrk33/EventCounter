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
import '../../events/utils/milestones.dart';
import '../../events/utils/suggestion_engine.dart';
import '../../events/widgets/custom_day_dialog.dart';
import '../../folders/folder_index.dart';
import '../../folders/models/folder.dart';
import '../../folders/providers/folders_provider.dart';
import '../../notifications/notification_service.dart';
import '../look.dart';
import '../look_views.dart';
import 'event_page.dart';
import 'folder_form_page.dart';
import 'folder_parts.dart';
import 'look_fields.dart';
import 'look_parts.dart';

/// Creates an event, or edits [existing]: name and date first, the rest folded.
class EventFormPage extends ConsumerStatefulWidget {
  const EventFormPage(
      {super.key, this.existing, this.opensNotes = false, this.folder});

  final EventModel? existing;

  /// For someone who wants to write them, as they are folded otherwise.
  final bool opensNotes;

  /// Where a new event is put.
  final Folder? folder;

  @override
  ConsumerState<EventFormPage> createState() => _EventFormPageState();
}

class _EventFormPageState extends ConsumerState<EventFormPage> {
  static const List<int> _reminderChoices = <int>[0, 1, 3, 7, 14, 30];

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
  final GlobalKey _nameField = GlobalKey();
  late final TextEditingController _title =
      TextEditingController(text: widget.existing?.title);
  late final TextEditingController _notes =
      TextEditingController(text: widget.existing?.notes);

  /// An item of the checklist that is typed but not yet added.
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
    final Folder? folder = widget.folder;
    // Most likely of the kind that is in the folder already.
    final String category =
        folder?.categories.length == 1 ? folder!.categories.single : 'Other';
    _draft = existing ??
        EventModel(
          id: '',
          title: '',
          date: DateTime(now.year, now.month, now.day + 7),
          category: category,
          color: lookColors[7],
          emoji: category == 'Other' ? '⭐' : EventEmojiBank.primary(category),
          notes: '',
          mode: EventMode.countdown,
          reminderDays: const <int>[0, 1],
          countUnit: EventCountUnit.days,
          folderId: folder?.id,
          recurrence: _usualRepeat(category),
          createdAt: now,
          updatedAt: now,
        );
    _start = _draft;
    _ownReminders = _start.reminderDays.toSet();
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
          ..remove(EventFields.updatedAt)
          // Not chosen is the same as chosen back.
          ..removeWhere((_, dynamic value) => value == null))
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
    final String text = title.replaceAll(_beforeDay, '');
    SuggestionResult? s =
        _refusesGuesses ? null : SuggestionEngine.analyze(text);
    // Nobody is asked here, so half a word is not enough.
    if (s != null && !s.isWholeWord) s = null;
    setState(() {
      _error = null;
      _fillIn(s);
      final (DateTime? date, String? rest) = _dateIn(text);
      _namedDate = date;
      _shortName = rest;
      if (_touched.contains('date')) return;
      // A date from the name stays when its words are taken out of the name.
      if (date != null) {
        _draft = _draft.copyWith(date: date);
        _dateText = text;
        _datedName = rest ?? '';
      } else if (SuggestionEngine.mentionsDate(title) ||
          !_isAboutDatedName(title)) {
        // "Trip Friday" may have become "Trip Friday or Saturday".
        _draft = _draft.copyWith(date: _start.date);
        _dateText = null;
        _datedName = null;
      }
    });
  }

  (DateTime?, String?) _dateIn(String text) => _refusesGuesses
      ? (null, null)
      : SuggestionEngine.dateIn(text,
          comesBack: _draft.recurrence == EventRecurrence.yearly);

  /// February 29 is another one for what comes back every year.
  void _followRepeat() {
    final String? text = _dateText;
    if (text == null || _touched.contains('date')) return;
    final DateTime? date = _dateIn(text).$1;
    if (date == null) return;
    if (_namedDate != null) _namedDate = date;
    _draft = _draft.copyWith(date: date);
  }

  /// The date in the name as it is now, and the name without it.
  DateTime? _namedDate;
  String? _shortName;

  /// The name that set the date, which may have been shortened since.
  String? _dateText;

  /// The name whose date words set the date, without them.
  String? _datedName;

  /// Whether [title] is still about the same: "Dentist with Mum" after "Dentist
  /// tomorrow", but not "Paris trip".
  bool _isAboutDatedName(String title) {
    final String now = title.trim().toLowerCase();
    final String? then = _datedName?.toLowerCase();
    if (then == null || then.isEmpty || now.isEmpty) return false;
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
      _draft = _draft.copyWith(
          color: s == null ? _start.color : nearestLookColor(s.primaryColor));
    }
    if (!_touched.contains('category')) {
      _draft = _draft.copyWith(category: s?.primaryCategory ?? _start.category);
      // Once the category is chosen, its emoji stays too.
      if (!_touched.contains('emoji')) _setEmoji(s?.emoji ?? _start.emoji);
    }
    if (!_touched.contains('repeat')) {
      final EventRecurrence? said = s?.suggestedRecurrence;
      _draft = _draft.copyWith(
          recurrence: said == null || said == EventRecurrence.once
              ? _usualRepeat(_draft.category)
              : said);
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

  /// Birthdays come back, also those that only have a name such as "Amma". With
  /// the year of birth they would be over otherwise.
  static EventRecurrence _usualRepeat(String category) =>
      category == 'Birthday' ? EventRecurrence.yearly : EventRecurrence.once;

  void _setEmoji(String emoji) {
    _draft = _draft.copyWith(emoji: emoji);
  }

  /// Takes back what was guessed, and leaves the name alone from now on.
  void _refuseGuesses() => setState(() {
        if (_showsNamedDate) _draft = _draft.copyWith(date: _start.date);
        _namedDate = null;
        _shortName = null;
        _dateText = null;
        _refusesGuesses = true;
        _fillIn(null);
      });

  /// Whether the event has its date from the name as it is now.
  bool get _showsNamedDate => _namedDate != null && !_touched.contains('date');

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
    final DateTime? date = _namedDate;
    if (date == null || !DateHelpers.sameDay(date, _draft.date)) return null;
    final String? name =
        _shortName?.replaceAll(_leftovers, '').trim();
    return name == null ||
            name.isEmpty ||
            name == _title.text.trim() ||
            _isBroken.hasMatch(name) ||
            SuggestionEngine.mentionsDate(name) ||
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
        if (!_touched.contains('repeat')) {
          final EventRecurrence? said = _guess?.suggestedRecurrence;
          _draft = _draft.copyWith(
              recurrence: said == null || said == EventRecurrence.once
                  ? _usualRepeat(category)
                  : said);
          _followRepeat();
        }
        if (!_emojiFollows) return;
        _setEmoji(category == widget.existing?.category
            ? _start.emoji
            : EventEmojiBank.primary(category));
      });

  void _pickEmoji(String emoji) {
    _emojiFollows = false;
    _change('emoji', _draft.copyWith(emoji: emoji));
  }

  Future<void> _pickDate() async {
    // An imported event may lie outside these.
    final DateTime first = DateTime(1900);
    final DateTime last = DateTime(2100);
    final DateTime date = _draft.date;
    hideKeyboard();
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
    hideKeyboard();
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
    hideKeyboard();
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
      final bool discard = await confirmDiscard(
          context,
          widget.existing == null
              ? 'Discard this event?'
              : 'Discard your changes?');
      if (!discard) return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_title.text.trim().isEmpty) {
      setState(() => _error = 'Give it a name first, like "Paris trip".');
      await showField(_scroll, _nameField);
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
    const String hint = 'Notifications are off, so reminders will not appear. '
        'Turn them on under Reminders.';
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
        folderId: event.folderId,
      );
      messenger.showSnackBar(SnackBar(
          content: Text('${event.title}: ${EventCount.of(event).sentence}'
              '${allowed ? '' : '. $hint'}')));
    } else {
      // The stored mode can be older than the date: a countdown that is over.
      await events.saveEdits(_untouched.copyWith(mode: before.mode), event);
      if (!allowed) {
        messenger.showSnackBar(const SnackBar(content: Text(hint)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final LookViews views = ref.watch(lookViewsProvider);
    // The count and the quick dates change with the day.
    ref.watch(todayProvider);
    final EventModel event = _event;
    final Color color = views.pageColor(context, LookPage.form, event: event);
    final Color? barColor = views.barColor(context, event: event);
    final bool isSilent = !_isAllowed &&
        (event.reminderDays.isNotEmpty || event.liveNotification);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, _) {
        if (!didPop) _close();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: barStyleOn(barColor ?? color),
        child: Scaffold(
          backgroundColor: color,
          // While it is saved, nothing may be changed or opened any more.
          body: AbsorbPointer(
              absorbing: _saving,
              child: StatusBarStrip(
                color: barColor,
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
                      LookFold(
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
                      LookFold(
                        title: 'Notes and checklist',
                        summary: _notesSummary(event),
                        isOpen: _showsNotes,
                        onTap: () => setState(() => _showsNotes = !_showsNotes),
                        child: _notesAndItems(event),
                      ),
                      LookFold(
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
          bottomNavigationBar: LookBottomBar(
            child: FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(widget.existing == null ? 'Save event' : 'Save'),
            ),
          ),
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
        if (ref.watch(folderIndexProvider).folderOf(event)
            case final Folder folder)
          'folder ${folder.name}',
      ], 'Emoji, colour, category, folder');

  Widget _choice(String label, bool selected, VoidCallback onTap) =>
      LookChoice(label: label, selected: selected, onTap: onTap);

  Widget _name(EventModel event) {
    final String? name = _nameWithoutDate;
    // Another one may have been chosen further down.
    final bool showsCategories = _likelyCategories.contains(event.category);
    final bool isEmpty = _title.text.isEmpty;
    final Widget refuse = TextButton(
      onPressed: _refuseGuesses,
      child: const Text('Do not guess'),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        TextField(
          key: _nameField,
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
        if (_showsNamedDate) ...<Widget>[
          const SizedBox(height: 10),
          // It may be the only sign of it above the keyboard.
          Text('Date from the name: ${longDate(event.date)}'),
        ],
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
              refuse,
            ],
          ),
        ] else if (_showsNamedDate)
          refuse,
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
                () => setState(() {
                      _change('repeat', _draft.copyWith(recurrence: r));
                      _followRepeat();
                    })),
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
        if (lacksFirstDay(event, DateTime.now())) ...<Widget>[
          const SizedBox(height: 10),
          Text(firstDayHint,
              style: TextStyle(color: LookStyle.of(context).dim)),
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
          const LookWarning('Notifications are off, so nothing will appear.'),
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
          subtitle: const Text('Date and progress, until the phone restarts'),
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
        const Text('Checklist'),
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
        EmojiField(emoji: event.emoji, fitting: emojis, onPicked: _pickEmoji),
        const SizedBox(height: 14),
        const Text('Colour'),
        const SizedBox(height: 6),
        ColorField(
          color: event.color,
          onPicked: (int color) =>
              _change('color', _draft.copyWith(color: color)),
        ),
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
        _folder(event),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: _addFolder,
            icon: const Icon(Icons.create_new_folder_outlined),
            label: const Text(newFolderLabel),
          ),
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

  /// Which folder the event is in, for as long as the user says nothing else
  /// that of its category.
  Widget _folder(EventModel event) {
    final FolderIndex index = ref.watch(folderIndexProvider);
    final Folder? collector = index.collectorOf(event.category);
    final bool isIn = event.folderId == null || index.folderOf(event) != null;
    // In a record, as a menu has no entry for null.
    final (String?,) value = (isIn ? event.folderId : EventModel.noFolder,);
    return DropdownButtonFormField<(String?,)>(
      initialValue: value,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Folder'),
      items: <DropdownMenuItem<(String?,)>>[
        // Without a folder for the category, this is the same as none.
        if (collector != null || isIn)
          DropdownMenuItem<(String?,)>(
            value: (null,),
            child: Text(collector == null
                ? 'No folder'
                : 'By category: ${collector.name}'),
          ),
        if (collector != null || !isIn)
          const DropdownMenuItem<(String?,)>(
              value: (EventModel.noFolder,), child: Text('No folder')),
        for (final Folder folder in ref.watch(foldersProvider))
          DropdownMenuItem<(String?,)>(
            value: (folder.id,),
            child: Text('${folder.emoji} ${folder.name}',
                overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: ((String?,)? choice) => _setFolder(choice?.$1),
    );
  }

  void _setFolder(String? id) =>
      _change('folder', _draft.copyWith(folderId: () => id));

  Future<void> _addFolder() async {
    hideKeyboard();
    final Folder? made = await Navigator.of(context).push<Folder>(
        MaterialPageRoute<Folder>(builder: (_) => const FolderFormPage()));
    if (made != null && mounted) _setFolder(made.id);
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

  /// Null if it cannot be chosen.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final BorderRadius radius = BorderRadius.circular(style.buttonRadius);
    return Semantics(
      button: true,
      enabled: onTap != null,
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
                        color: selected
                            ? style.onAccent
                            : onTap == null
                                ? style.dim
                                : style.ink,
                        decoration:
                            onTap == null ? TextDecoration.lineThrough : null,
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
class LookWarning extends StatelessWidget {
  const LookWarning(this.text, {super.key});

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

/// A part of a form that says what is set in it while it is closed.
class LookFold extends StatelessWidget {
  const LookFold({
    super.key,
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
      margin: EdgeInsets.fromLTRB(24, 0, 24, isCard ? 14 : 0),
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
                      LookWarning(warning),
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
