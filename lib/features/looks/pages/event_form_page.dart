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
import 'look_home.dart';

/// Colours that work in every look, with white text on them.
const List<int> eventColors = <int>[
  0xFFC42F45, 0xFFB24A00, 0xFF8A5A00, 0xFF2F7A36, //
  0xFF0A6F6A, 0xFF0B6078, 0xFF1C5FB8, 0xFF1E2A78,
  0xFF6A45B0, 0xFFA8327D, 0xFF6B4A3F, 0xFF4A5468,
];

/// Creates an event, or edits [existing]: name and date first, the rest folded.
class EventFormPage extends ConsumerStatefulWidget {
  const EventFormPage({super.key, this.existing});

  final EventModel? existing;

  @override
  ConsumerState<EventFormPage> createState() => _EventFormPageState();
}

class _EventFormPageState extends ConsumerState<EventFormPage> {
  static const List<int> _reminderChoices = <int>[0, 1, 3, 7, 14, 30];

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
  List<String> _offeredItems = const <String>[];

  /// On offer besides [_reminderChoices], whether they are chosen or not.
  late final Set<int> _ownReminders;
  bool _showsReminders = false;
  bool _showsMore = false;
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
    _countUp = existing != null &&
        existing.recurrence != EventRecurrence.once &&
        existing.mode == EventMode.countup;
    _untouched = _event;
    if (existing != null) {
      _touched.addAll(<String>[
        'emoji', 'color', 'category', 'repeat', 'date', 'reminders', //
      ]);
    }
  }

  @override
  void dispose() {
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

  void _onTitle(String title) {
    final SuggestionResult? s = SuggestionEngine.analyze(title);
    // "Parents visit" is not about rent, and does not come back every month.
    final SuggestionResult? sure = s != null && s.isWholeWord ? s : null;
    setState(() {
      _error = null;
      _offeredItems = s?.suggestedChecklist ?? const <String>[];
      final EventModel plain = _start;
      if (!_touched.contains('emoji')) {
        _draft = _draft.copyWith(emoji: s?.emoji ?? plain.emoji);
        _emoji.text = _draft.emoji;
      }
      if (!_touched.contains('color')) {
        _draft = _draft.copyWith(color: _nearest(s?.primaryColor));
      }
      if (!_touched.contains('category')) {
        _draft = _draft.copyWith(category: s?.primaryCategory ?? 'Other');
      }
      if (!_touched.contains('repeat')) {
        _draft = _draft.copyWith(
            recurrence: sure?.suggestedRecurrence ?? EventRecurrence.once);
      }
      if (!_touched.contains('reminders')) {
        final List<int> days = <int>{
          ...plain.reminderDays,
          ...?sure?.suggestedReminderDays,
        }.toList()
          ..sort();
        _draft = _draft.copyWith(reminderDays: days);
      }
      if (!_touched.contains('date')) {
        _draft = _draft.copyWith(
            date: DateHelpers.normalizeDay(s?.suggestedDate ?? _start.date));
      }
    });
  }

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
    final RegExp noSymbol = RegExp(
        r'^[\p{L}\p{N}\p{P}\p{Z}\s][^\uFE0F\u20E3]*$',
        unicode: true);
    final String emoji = added.lastWhere((String c) => !noSymbol.hasMatch(c),
        orElse: () => _draft.emoji);
    _emoji.value = TextEditingValue(
        text: emoji, selection: TextSelection.collapsed(offset: emoji.length));
    _change('emoji', _draft.copyWith(emoji: emoji));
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
    if (mounted) Navigator.of(context).pop();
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
      } on PlatformException catch (e) {
        debugPrint('Asking for notifications failed: $e');
      }
    }
    const String hint = 'Notifications are off, so reminders will not appear. '
        'Turn them on under Settings > Reminders.';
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
        messenger.showSnackBar(const SnackBar(content: Text(hint)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final LookViews? views = ref.watch(lookProvider).views;
    if (views == null) return const SizedBox.shrink();
    // The count and the quick dates change with the day.
    ref.watch(todayProvider);
    final EventModel event = _event;
    final Color color = views.pageColor(context, LookPage.form, event: event);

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
                LookSection(
                  title: 'Name',
                  child: TextField(
                    controller: _title,
                    autofocus: widget.existing == null,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: _onTitle,
                    decoration: InputDecoration(
                      hintText: 'What are you counting to?',
                      hintMaxLines: 3,
                      errorText: _error,
                      errorMaxLines: 3,
                    ),
                  ),
                ),
                LookSection(title: 'When', child: _when(event)),
                LookSection(title: 'Repeat', child: _repeat(event)),
                _Fold(
                  title: 'Reminders',
                  summary: reminderText(event.reminderDays),
                  isOpen: _showsReminders,
                  onTap: () =>
                      setState(() => _showsReminders = !_showsReminders),
                  child: _reminders(event),
                ),
                _Fold(
                  title: 'More options',
                  summary: _summary(event),
                  isOpen: _showsMore,
                  onTap: () => setState(() => _showsMore = !_showsMore),
                  child: _more(event),
                ),
              ],
            ),
          ),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(widget.existing == null ? 'Save event' : 'Save'),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// What is set under "More options", as the category may be a guess.
  String _summary(EventModel event) {
    final int open = event.checklist
        .where((String item) => !event.checklistDone.contains(item))
        .length;
    final String text = <String?>[
      if (event.category != 'Other') event.category,
      if (event.countUnit != EventCountUnit.days)
        'counts in ${event.countUnit.name}',
      durationText(event.duration),
      if (event.requiresTravel) 'travel needed',
      moodText(event.mood)?.toLowerCase(),
      if (open > 0) '$open to do',
      if (event.notes.isNotEmpty) 'notes',
    ].nonNulls.join(', ');
    return text.isEmpty
        ? 'Look, to do list, notes'
        : '${text[0].toUpperCase()}${text.substring(1)}';
  }

  Widget _choice(String label, bool selected, VoidCallback onTap) =>
      LookChoice(label: label, selected: selected, onTap: onTap);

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

  Widget _reminders(EventModel event) {
    final List<int> days = <int>{
      ..._reminderChoices,
      ..._ownReminders,
      ...event.reminderDays,
    }.toList()
      ..sort();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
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

  Widget _more(EventModel event) {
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
    // An own category has no emojis of its own.
    final List<String> emojis = EventEmojiBank.alternatives(
        AppConstants.predefinedCategories.contains(event.category)
            ? event.category
            : 'Other');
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
          for (final String emoji in emojis.take(6))
            _emojiChoice(emoji, event.emoji == emoji),
        ]),
        const SizedBox(height: 14),
        const Text('Colour'),
        const SizedBox(height: 6),
        Wrap(spacing: 4, runSpacing: 4, children: <Widget>[
          for (final int color in <int>{
            ...eventColors,
            _start.color,
            event.color,
          })
            Semantics(
              button: true,
              selected: color == event.color,
              label: eventColors.contains(color)
                  ? 'Colour ${eventColors.indexOf(color) + 1}'
                  : 'Own colour',
              child: InkResponse(
                onTap: () => _change('color', _draft.copyWith(color: color)),
                child: SizedBox.square(
                  dimension: 48,
                  child: Center(
                    child: CircleAvatar(
                      radius: 18,
                      backgroundColor: Color(color),
                      child: color == event.color
                          ? const Icon(Icons.check_rounded, color: Colors.white)
                          : null,
                    ),
                  ),
                ),
              ),
            ),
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
          onChanged: (String? category) => _change(
              'category', _draft.copyWith(category: category ?? 'Other')),
        ),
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
        const SizedBox(height: 14),
        const Text('To do list'),
        for (final (int i, String item) in event.checklist.indexed)
          Row(children: <Widget>[
            Expanded(child: Text(item)),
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
        if (_offeredItems
            .any((String item) => !event.checklist.contains(item))) ...<Widget>[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _change(
              'checklist',
              _draft.copyWith(
                  checklist:
                      <String>{...event.checklist, ..._offeredItems}.toList()),
            ),
            icon: const Icon(Icons.playlist_add_rounded),
            label: Text('Add ${_offeredItems.join(', ')}',
                textAlign: TextAlign.center),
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
        const SizedBox(height: 14),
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

  Widget _emojiChoice(String emoji, bool selected) {
    final LookStyle style = LookStyle.of(context);
    return Semantics(
      button: true,
      selected: selected,
      child: InkResponse(
        onTap: () {
          _emoji.text = emoji;
          _change('emoji', _draft.copyWith(emoji: emoji));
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
    );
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
          side: style.outline == BorderSide.none
              ? BorderSide(color: selected ? style.accent : style.line)
              : style.outline,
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

class _Fold extends StatelessWidget {
  const _Fold({
    required this.title,
    required this.summary,
    required this.isOpen,
    required this.onTap,
    required this.child,
  });

  final String title;
  final String summary;
  final bool isOpen;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 14),
      decoration: style.cardBox,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Semantics(
              expanded: isOpen,
              child: ListTile(
                title: Text(title,
                    style: style.heading(
                        textStyle: TextStyle(fontSize: 18, color: style.ink))),
                subtitle: Text(summary,
                    style: style.body(
                        textStyle: TextStyle(fontSize: 15, color: style.dim))),
                trailing: Icon(isOpen
                    ? Icons.expand_less_rounded
                    : Icons.expand_more_rounded),
                onTap: onTap,
              ),
            ),
            if (isOpen)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: child,
              ),
          ],
        ),
      ),
    );
  }
}
