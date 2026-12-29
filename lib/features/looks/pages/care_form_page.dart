import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../care/care_status.dart';
import '../../care/care_suggestions.dart';
import '../../care/care_words.dart';
import '../../care/models/care_task.dart';
import '../../care/providers/care_reminders_provider.dart';
import '../../care/providers/care_provider.dart';
import '../../care/services/care_reminders.dart';
import '../../folders/models/folder.dart';
import '../../folders/providers/folders_provider.dart';
import '../../notifications/notification_service.dart';
import '../look.dart';
import '../look_views.dart';
import '../views/quiet_parts.dart';
import 'care_actions.dart';
import 'care_parts.dart';
import 'event_form_page.dart';
import 'event_page.dart';
import 'look_fields.dart';
import 'look_parts.dart';

/// Whether the phone shows notifications at all. Null while it is not known.
final AutoDisposeFutureProvider<bool> _notifiesProvider =
    FutureProvider.autoDispose<bool>((Ref ref) {
  final AppLifecycleListener listener =
      AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(listener.dispose);
  return ref.read(notificationServiceProvider).hasNotificationPermission();
});

/// Makes a reminder, or edits [existing]: name, rhythm and time first, the rest
/// folded.
class CareFormPage extends ConsumerStatefulWidget {
  const CareFormPage({super.key, this.existing, this.folder});

  final CareTask? existing;

  /// Where a new one is put.
  final Folder? folder;

  @override
  ConsumerState<CareFormPage> createState() => _CareFormPageState();
}

class _CareFormPageState extends ConsumerState<CareFormPage> {
  final ScrollController _scroll = ScrollController();
  final GlobalKey _nameKey = GlobalKey();
  final GlobalKey _rhythmKey = GlobalKey();
  late final TextEditingController _title =
      TextEditingController(text: widget.existing?.title);
  late final TextEditingController _notes =
      TextEditingController(text: widget.existing?.notes);
  late final TextEditingController _everyText =
      TextEditingController(text: '$_every');

  late String _emoji = widget.existing?.emoji ?? '🔔';
  late int _color = widget.existing?.color ??
      nearestLookColor(widget.folder?.color ?? 0xFF43A047);
  late String _folderId = widget.existing?.folderId ?? widget.folder?.id ?? '';
  late int _every = widget.existing?.every ?? 1;
  late CareUnit _unit = widget.existing?.unit ?? CareUnit.days;

  /// What was chosen, also while the rhythm does not allow it: whoever only
  /// tries another one gets it back. See [_from] and [_times].
  late CareFrom _chosenFrom = widget.existing?.from ?? CareFrom.plan;
  late List<int> _chosenTimes = widget.existing?.times ?? const <int>[];

  /// The first day, or the first moment for hours. Null if nothing was chosen.
  DateTime? _start;

  /// Whether [_start] was chosen as "Now", for one that is there already.
  bool _startsNow = false;
  late DateTime? _until = widget.existing?.until;
  late bool _remind = widget.existing?.remind ?? true;
  late CareAgain _again = widget.existing?.again ?? CareAgain.daily;

  /// Whether that changes with the times. Not if the user chose something else,
  /// now or when the reminder was made.
  late bool _againFollows;

  /// Whether the number of days, weeks and so on is shown.
  late bool _showsEvery = _every != 1 || !_simple.containsKey(_unit);

  /// What the user picked is never replaced by a suggestion.
  final Set<String> _touched = <String>{};
  bool _showsStart = false;
  bool _showsReminders = false;
  bool _showsLook = false;
  bool _saving = false;
  String? _error;
  String? _everyError;

  /// The form as it was opened, for telling whether something was changed.
  late final String _untouched;

  static const Map<CareUnit, String> _simple = <CareUnit, String>{
    CareUnit.days: 'Every day',
    CareUnit.weeks: 'Every week',
    CareUnit.months: 'Every month',
  };

  String get _contents => <Object?>[
        _title.text.trim(), _notes.text.trim(), _everyText.text, //
        _emoji, _color, _folderId, _every, _unit, _from, _times, _start, //
        _until, _remind, _again,
      ].join('\n');

  @override
  void initState() {
    super.initState();
    _againFollows = _again == _usualAgain;
    _untouched = _contents;
  }

  @override
  void dispose() {
    _scroll.dispose();
    _title.dispose();
    _notes.dispose();
    _everyText.dispose();
    super.dispose();
  }

  void _change(String field, VoidCallback change) => setState(() {
        _touched.add(field);
        change();
      });

  static bool _isDaily(int? every, CareUnit? unit) =>
      every == 1 && unit == CareUnit.days;

  /// Version 1.6.0 could make one that is due the day after it was done.
  late final bool _wasDailyFromDone =
      widget.existing?.from == CareFrom.done &&
          _isDaily(widget.existing?.every, widget.existing?.unit);

  /// Hours always count from the last time, and every day is every day.
  bool get _canCount =>
      _unit != CareUnit.hours &&
      (_wasDailyFromDone || !_isDaily(_every, _unit));

  CareFrom get _from => _unit == CareUnit.hours
      ? CareFrom.done
      // What is done daily has its time by the clock.
      : _canCount
          ? _chosenFrom
          : CareFrom.plan;

  /// Several times a day only make sense by the calendar, and hours have none.
  List<int> get _times => _unit == CareUnit.hours
      ? const <int>[]
      : _from == CareFrom.done
          ? _chosenTimes.take(1).toList()
          : _chosenTimes;

  /// The reminder as it would be saved.
  CareTask _draft(DateTime now) {
    final CareTask? existing = widget.existing;
    if (existing != null) {
      return withRhythm(existing, now,
              every: _every,
              unit: _unit,
              from: _from,
              start: _start,
              times: _times)
          .copyWith(
        title: _title.text.trim(),
        paused: false,
        until: () => _until,
        remind: _remind,
        again: _again,
      );
    }
    final CareTask made = withRhythm(
        CareTask(
          id: '',
          title: _title.text.trim(),
          emoji: _emoji,
          color: _color,
          every: _every,
          unitName: _unit.name,
          fromName: _from.name,
          start: _start ?? now,
          since: now,
          until: _until,
          remind: _remind,
          againName: _again.name,
          createdAt: now,
          editedAt: now,
          updatedAt: now,
        ),
        now,
        times: _times);
    return _start == null ? withFirstTimeAhead(made, now) : made;
  }

  void _setRhythm(int every, CareUnit unit) {
    // A day has no hour from which to count, and a moment is more than a day.
    if ((_unit == CareUnit.hours) != (unit == CareUnit.hours)) {
      _start = null;
      _startsNow = false;
    }
    _every = every;
    _unit = unit;
    _everyError = null;
    if (_everyText.text != '$every') _everyText.text = '$every';
    _followTimes();
  }

  /// Something with a time cannot wait until the next day.
  CareAgain get _usualAgain => _times.isEmpty && _unit != CareUnit.hours
      ? CareAgain.daily
      : CareAgain.halfHour;

  void _followTimes() {
    if (_againFollows) _again = _usualAgain;
  }

  void _suggest(CareSuggestion s) => setState(() {
        _error = null;
        _title.value = TextEditingValue(
            text: s.title,
            selection: TextSelection.collapsed(offset: s.title.length));
        if (!_touched.contains('emoji')) _emoji = s.emoji;
        if (!_touched.contains('times')) _chosenTimes = s.times;
        if (!_touched.contains('rhythm')) {
          if (!_touched.contains('from')) _chosenFrom = s.from;
          _showsEvery = s.every != 1 || !_simple.containsKey(s.unit);
          _setRhythm(s.every, s.unit);
        }
        _followTimes();
      });

  Future<void> _pickTime([int? old]) async {
    final int usual = old ?? (_times.isEmpty ? 8 * 60 : 20 * 60);
    hideKeyboard();
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      // The clock needs more room than a small phone has when it is turned.
      initialEntryMode: MediaQuery.sizeOf(context).height < 400
          ? TimePickerEntryMode.input
          : TimePickerEntryMode.dial,
      initialTime: TimeOfDay(hour: usual ~/ 60, minute: usual % 60),
    );
    if (picked == null) return;
    _setTimes(<int>[
      for (final int time in _times)
        if (time != old) time,
      picked.hour * 60 + picked.minute,
    ]);
  }

  void _setTimes(List<int> times) => _change('times', () {
        _chosenTimes = times.toSet().toList()..sort();
        _followTimes();
      });

  Future<DateTime?> _pickDay(DateTime initial, {DateTime? first}) {
    hideKeyboard();
    return showDatePicker(
      context: context,
      firstDate: first ?? DateTime(2000),
      lastDate: DateTime(2100),
      initialDate: first != null && initial.isBefore(first) ? first : initial,
    );
  }

  Future<void> _pickStart(DateTime shown) async {
    final DateTime? day = await _pickDay(shown);
    if (day == null || !mounted) return;
    if (_unit != CareUnit.hours) return _change('start', () => _start = day);
    hideKeyboard();
    final TimeOfDay? time = await showTimePicker(
      context: context,
      initialEntryMode: MediaQuery.sizeOf(context).height < 400
          ? TimePickerEntryMode.input
          : TimePickerEntryMode.dial,
      initialTime: TimeOfDay.fromDateTime(shown),
    );
    if (time == null || !mounted) return;
    _change('start', () {
      _startsNow = false;
      _start = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    });
  }

  Future<void> _close() async {
    if (_saving) return;
    if (_contents != _untouched &&
        !await confirmDiscard(
            context,
            widget.existing == null
                ? 'Discard this reminder?'
                : 'Discard your changes?')) {
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _save() async {
    if (_saving) return;
    final bool hasNoName = _title.text.trim().isEmpty;
    if (hasNoName || _everyError != null) {
      setState(() {
        if (hasNoName) _error = 'Give it a name first, like "Cut nails".';
      });
      await showField(_scroll, hasNoName ? _nameKey : _rhythmKey);
      return;
    }
    final DateTime now = DateTime.now();
    final CareStatus next = careStatus(_draft(now), now);
    if (next.state == CareState.finished &&
        (widget.existing == null || _contents != _untouched) &&
        _touched.intersection(<String>{'until', 'start'}).isNotEmpty) {
      setState(() => _showsStart = true);
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(const SnackBar(
            content: Text('It ends before the first time. Choose a later '
                'end.')));
      return;
    }
    setState(() => _saving = true);
    final bool isSaved;
    try {
      isSaved = await _store(next, now);
    } catch (e) {
      debugPrint('Saving the reminder failed: $e');
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Could not save the reminder. Please try again.')));
      }
      return;
    }
    if (!mounted) return;
    if (!isSaved) {
      setState(() => _saving = false);
      sayNotSaved(context, 'reminder',
          isGone: !ref.read(careProvider.notifier).has(widget.existing!.id));
      return;
    }
    Navigator.of(context).pop();
  }

  /// Returns false if the reminder cannot be edited any more.
  Future<bool> _store(CareStatus next, DateTime now) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final CareClock clock = careClock(context);
    final CareNotifier care = ref.read(careProvider.notifier);
    final CareTask? before = widget.existing;
    final String title = _title.text.trim();
    bool allowed = true;
    if (_remind && (before == null || !before.remind)) {
      final NotificationService notifications =
          ref.read(notificationServiceProvider);
      try {
        allowed = await notifications.hasNotificationPermission() ||
            await notifications.requestPermissions(openSettings: false);
      } on Exception catch (e) {
        debugPrint('Asking for notifications failed: $e');
      }
    }
    const String hint = 'Notifications are off, so reminders will not appear. '
        'Turn them on under Reminders.';
    if (before == null) {
      await care.createTask(
        title: title,
        emoji: _emoji,
        color: _color,
        every: _every,
        unit: _unit,
        from: _from,
        folderId: _folderId,
        notes: _notes.text.trim(),
        start: _start,
        times: _times,
        until: _until,
        remind: _remind,
        again: _again,
      );
      messenger.showSnackBar(SnackBar(
          content: Text('$title: ${asPart(careDue(next, now, clock))}'
              '${allowed ? '' : '. $hint'}')));
      return true;
    }
    // Only what was changed: a sync may have brought the rest meanwhile.
    T? changed<T>(T now, T then) => now == then ? null : now;
    final bool isSaved = await care.editTask(
      before.id,
      title: changed(title, before.title),
      emoji: changed(_emoji, before.emoji),
      color: changed(_color, before.color),
      notes: changed(_notes.text.trim(), before.notes),
      folderId: changed(_folderId, before.folderId),
      every: changed(_every, before.every),
      unit: _unit == before.unit ? null : _unit,
      from: _from == before.from ? null : _from,
      start: _start,
      times: '$_times' == '${before.times}' ? null : _times,
      until: _until == before.until ? null : () => _until,
      remind: changed(_remind, before.remind),
      again: changed(_again, before.again),
    );
    if (isSaved && !allowed) {
      messenger.showSnackBar(const SnackBar(content: Text(hint)));
    }
    return isSaved;
  }

  @override
  Widget build(BuildContext context) {
    final LookViews views = ref.watch(lookViewsProvider);
    final Color color = views.pageColor(context, LookPage.folder);
    final bool isNew = widget.existing == null;
    final DateTime now = DateTime.now();
    final CareTask draft = _draft(now);
    final CareClock clock = careClock(context);
    final bool canRemind = ref.watch(careRemindersProvider).isSupported;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, _) {
        if (!didPop) _close();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: barStyleOn(views.barColor(context) ?? color),
        child: Scaffold(
          backgroundColor: color,
          // While it is saved, nothing may be changed any more.
          body: AbsorbPointer(
            absorbing: _saving,
            child: StatusBarStrip(
              color: views.barColor(context),
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.only(bottom: 16),
                children: <Widget>[
                  SafeArea(bottom: false, child: _header(isNew: isNew)),
                  for (final Widget part in <Widget>[
                    LookSection(title: 'Name', child: _nameField()),
                    LookSection(
                        key: _rhythmKey,
                        title: 'How often', child: _rhythm(draft, now, clock)),
                    if (_unit != CareUnit.hours)
                      LookSection(title: 'At what time', child: _time(clock)),
                    LookFold(
                      title: 'Start and end',
                      summary: _startSummary(draft, now, clock),
                      isOpen: _showsStart,
                      onTap: () => setState(() => _showsStart = !_showsStart),
                      child: _startAndEnd(draft, now),
                    ),
                    if (canRemind)
                      LookFold(
                        title: 'Notification',
                        summary: careNotifies(draft, clock),
                        warning: _warning(),
                        isOpen: _showsReminders,
                        onTap: () =>
                            setState(() => _showsReminders = !_showsReminders),
                        child: _reminders(clock),
                      ),
                    LookFold(
                      title: 'Folder, look and notes',
                      summary: _lookSummary(),
                      isOpen: _showsLook,
                      onTap: () => setState(() => _showsLook = !_showsLook),
                      child: _look(),
                    ),
                    if (_isForHealth)
                      LookWidth(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
                          child: Text(healthCaution,
                              style: quietText(context, 14,
                                  height: 1.4,
                                  color: LookStyle.of(context).dim)),
                        ),
                      ),
                  ])
                    // Beside the camera when the phone is turned.
                    SafeArea(top: false, bottom: false, child: part),
                ],
              ),
            ),
          ),
          bottomNavigationBar: LookBottomBar(
            child: FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(isNew ? 'Save reminder' : 'Save'),
            ),
          ),
        ),
      ),
    );
  }

  Folder? get _folder => ref
      .watch(foldersProvider)
      .where((Folder folder) => folder.id == _folderId)
      .firstOrNull;

  /// Not only in a folder for it: whoever takes something for a dog relies on it
  /// as well.
  bool get _isForHealth {
    final Folder? folder = _folder;
    return _emoji == '💊' ||
        (folder != null && CareSuggestion.isForHealth(folder));
  }

  Widget _header({required bool isNew}) => LookWidth(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(13, 6, 24, 6),
          child: Row(
            children: <Widget>[
              RoundGround(
                child: IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: _close,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(isNew ? 'New reminder' : 'Edit reminder',
                      style: LookStyle.of(context).heading(
                          textStyle: TextStyle(
                              fontSize: 23,
                              height: 1.2,
                              color: LookStyle.of(context).ink))),
                ),
              ),
              QuietEmoji(_emoji, size: 34),
            ],
          ),
        ),
      );

  Widget _wrap(List<Widget> children) =>
      Wrap(spacing: 8, runSpacing: 8, children: children);

  Widget _choice(String label, bool selected, VoidCallback? onTap,
          {String? emoji}) =>
      LookChoice(label: label, emoji: emoji, selected: selected, onTap: onTap);

  Widget _nameField() {
    final String name = _title.text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextField(
          key: _nameKey,
          controller: _title,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => setState(() => _error = null),
          decoration: InputDecoration(
            hintText: 'What should not be forgotten?',
            hintMaxLines: 3,
            errorText: _error,
            errorMaxLines: 3,
          ),
        ),
        if (widget.existing == null) ...<Widget>[
          const SizedBox(height: 10),
          _wrap(<Widget>[
            for (final CareSuggestion s
                in CareSuggestion.of(widget.folder))
              _choice(s.title, s.title == name, () => _suggest(s),
                  emoji: s.emoji),
          ]),
        ],
      ],
    );
  }

  Widget _rhythm(CareTask draft, DateTime now, CareClock clock) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _wrap(<Widget>[
            for (final MapEntry<CareUnit, String>(
                  key: CareUnit unit,
                  value: String label
                ) in _simple.entries)
              _choice(
                  label,
                  !_showsEvery && _every == 1 && _unit == unit,
                  () => _change('rhythm', () {
                        _showsEvery = false;
                        _setRhythm(1, unit);
                      })),
            _choice(
                'Every …',
                _showsEvery,
                () => _change('rhythm', () {
                      if (_showsEvery) return;
                      _showsEvery = true;
                      _setRhythm(_every == 1 ? 2 : _every, _unit);
                    })),
          ]),
          if (_showsEvery) ...<Widget>[
            const SizedBox(height: 14),
            _everyField(),
          ],
          const SizedBox(height: 12),
          Text(_everyError == null
              ? _nextText(draft, now, clock)
              : 'Choose a number of 1 or more.'),
        ],
      );

  /// "Next time: today, 20:00". Nobody has to work it out from the rhythm.
  String _nextText(CareTask draft, DateTime now, CareClock clock) {
    // When it goes on, what was due meanwhile does not count.
    if (widget.existing?.paused ?? false) {
      return 'Paused. Nothing is due until you resume it.';
    }
    final CareStatus next = careStatus(draft, now);
    final CareSlot? slot = next.slot;
    if (slot == null) return 'It ends before the first time.';
    final String when = asPart(careDue(next, now, clock));
    final int days = DateHelpers.daysBetween(now, slot.at);
    final String text = days > 1 ? '${longDate(slot.at)}, $when' : when;
    return '${widget.existing == null ? 'First' : 'Next'} time: $text';
  }

  Widget _everyField() {
    final LookStyle style = LookStyle.of(context);
    Widget step(IconData icon, String label, int by) => IconButton(
          tooltip: label,
          icon: Icon(icon, color: style.ink),
          onPressed: _every + by < 1 || _every + by > 999
              ? null
              : () => _change(
                  'rhythm', () => _setRhythm(_every + by, _unit)),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: <Widget>[
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            step(Icons.remove_rounded, 'Less', -1),
            SizedBox(
              width: 72 * textScaleOf(context).clamp(1, 1.5),
              child: Semantics(
                label: 'Every',
                child: TextField(
                  controller: _everyText,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(3),
                  ],
                  onChanged: (String text) => _change('rhythm', () {
                    final int every = int.tryParse(text) ?? 0;
                    if (every < 1) {
                      _everyError = '';
                    } else {
                      _setRhythm(every, _unit);
                    }
                  }),
                ),
              ),
            ),
            step(Icons.add_rounded, 'More', 1),
          ],
        ),
        _wrap(<Widget>[
          for (final CareUnit unit in CareUnit.values)
            _choice(
                _every == 1
                    ? unit.name.substring(0, unit.name.length - 1)
                    : unit.name,
                unit == _unit,
                () => _change('rhythm', () => _setRhythm(_every, unit))),
        ]),
      ],
    );
  }

  Widget _time(CareClock clock) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _wrap(<Widget>[
            _choice('Any time', _times.isEmpty, () => _setTimes(const <int>[])),
            for (final int time in _times)
              _TimeChoice(
                label: clock(time),
                onTap: () => _pickTime(time),
                onRemove: () => _setTimes(<int>[
                  for (final int other in _times)
                    if (other != time) other,
                ]),
              ),
            // After the last time, there is only one next time.
            if (_from == CareFrom.plan || _times.isEmpty)
              _choice(_times.isEmpty ? 'Choose a time' : 'Another time', false,
                  _pickTime),
          ]),
        ],
      );

  /// "Starts today, then 3 weeks after it was done".
  String _startSummary(CareTask draft, DateTime now, CareClock clock) {
    final DateTime? until = _until;
    return <String>[
      if (widget.existing == null)
        'Starts ${_dayText(draft.start, now)}'
      else
        'Started ${_dayText(draft.start, now)}',
      if (_canCount) _from == CareFrom.done ? _afterDone : _byCalendar(draft),
      if (until != null) 'ends ${_dayText(until, now)}',
    ].join(', ');
  }

  static String _dayText(DateTime day, DateTime now) =>
      switch (DateHelpers.daysBetween(now, day)) {
        0 => 'today',
        1 => 'tomorrow',
        -1 => 'yesterday',
        _ => 'on ${shortDate(day)}',
      };

  String get _spanText => DateHelpers.plural(
      _every, _unit.name.substring(0, _unit.name.length - 1));

  String get _afterDone => 'next time $_spanText after it was done';

  static String _byCalendar(CareTask draft) =>
      fixedDay(draft).isEmpty ? 'on fixed days' : 'always${fixedDay(draft)}';

  Widget _startAndEnd(CareTask draft, DateTime now) {
    final DateTime today = DateTime(now.year, now.month, now.day);
    // Counted from the last time, the start of old is long over: what can be
    // moved is the next time.
    final bool isNext = widget.existing != null &&
        (_from == CareFrom.done || _unit == CareUnit.hours);
    final DateTime shown = _start ??
        (isNext ? careStatus(draft, now).slot?.at : null) ??
        draft.start;
    final DateTime tomorrow =
        DateTime(today.year, today.month, today.day + 1);
    // Whoever has just done it wants to start one time later.
    final DateTime later = _canCount
        ? careSlotAfterDone(draft.copyWith(times: const <int>[]), now).at
        : tomorrow;
    bool isDay(DateTime day) => DateHelpers.sameDay(shown, day);
    final DateTime? until = _until;
    final DateTime firstDay = shown.isAfter(today) ? shown : today;
    final DateTime week =
        DateTime(firstDay.year, firstDay.month, firstDay.day + 6);
    final bool offersWeek = _unit == CareUnit.days || _unit == CareUnit.hours;
    final bool isWeek =
        offersWeek && until != null && DateHelpers.sameDay(until, week);
    // A new one without a start begins now. One that is there keeps its next
    // time until another is chosen.
    final bool isNow =
        _startsNow || widget.existing == null && _start == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(isNext
            ? 'Next time'
            : widget.existing == null
                ? 'First time'
                : 'First day'),
        const SizedBox(height: 6),
        _wrap(<Widget>[
          if (_unit != CareUnit.hours) ...<Widget>[
            _choice(
                'Today', isDay(today), () => _change('start', () => _start = today)),
            _choice(_canCount ? 'In $_spanText' : 'Tomorrow', isDay(later),
                () => _change('start', () => _start = later)),
          ] else
            _choice(
                'Now',
                isNow,
                () => _change('start', () {
                      _startsNow = widget.existing != null;
                      _start = _startsNow ? DateTime.now() : null;
                    })),
          _choice(
              _start != null && !isDay(today) && !isDay(later) ||
                      widget.existing != null && !isDay(today) && !isDay(later)
                  ? shortDate(shown)
                  : 'Pick a date',
              _unit == CareUnit.hours
                  ? !isNow
                  : !isDay(today) && !isDay(later),
              () => _pickStart(shown)),
        ]),
        if (_canCount) ...<Widget>[
          const SizedBox(height: 16),
          const Text('When is the time after that?'),
          RadioGroup<CareFrom>(
            groupValue: _from,
            onChanged: (CareFrom? from) => _change('from', () {
              _chosenFrom = from!;
              _followTimes();
            }),
            child: LookTiles(
              child: Column(
                children: <Widget>[
                  RadioListTile<CareFrom>(
                    contentPadding: EdgeInsets.zero,
                    value: CareFrom.done,
                    title: Text('${asSentence(_spanText)} after it was done'),
                    subtitle: const Text(
                        'If you do it late, the next time is later too.'),
                  ),
                  RadioListTile<CareFrom>(
                    contentPadding: EdgeInsets.zero,
                    value: CareFrom.plan,
                    title: Text(asSentence(
                        _byCalendar(draft.copyWith(from: CareFrom.plan)))),
                    subtitle: const Text(
                        'The days stay the same, however late you are.'),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 14),
        const Text('End'),
        const SizedBox(height: 6),
        _wrap(<Widget>[
          _choice('No end', until == null,
              () => _change('until', () => _until = null)),
          if (offersWeek)
            _choice('After 7 days', isWeek,
                () => _change('until', () => _until = week)),
          _choice(until != null && !isWeek ? shortDate(until) : 'Last day',
              until != null && !isWeek, () async {
            final DateTime? day = await _pickDay(until ?? week,
                first: DateTime(shown.year, shown.month, shown.day));
            if (day != null) _change('until', () => _until = day);
          }),
        ]),
      ],
    );
  }

  /// Why reminders do not come as they should, if that is so.
  String? _warning() {
    if (!_remind) return null;
    if (ref.watch(_notifiesProvider).valueOrNull == false) {
      return 'Notifications are off';
    }
    if (!ref.watch(careRemindersOnProvider)) return 'Off on this phone';
    return ref.watch(careExactAlarmsProvider).valueOrNull == false
        ? 'Can come an hour late'
        : null;
  }

  Widget _reminders(CareClock clock) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Show a notification'),
            subtitle: _times.isEmpty && _unit != CareUnit.hours
                ? Text('At ${clock(careDayReminder)}, as it has no time')
                : null,
            value: _remind,
            onChanged: (bool on) => _change('remind', () => _remind = on),
          ),
          if (_remind) ...<Widget>[
            const NotificationsOff(),
            if (!ref.watch(careRemindersOnProvider))
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('Reminders in folders are off on this phone. Turn '
                    'them on under Reminders.'),
              ),
            const ExactHint(),
            const SizedBox(height: 8),
            const Text('If it is not done'),
            const SizedBox(height: 6),
            _wrap(<Widget>[
              for (final (String label, CareAgain again)
                  in const <(String, CareAgain)>[
                ('Do not repeat', CareAgain.off),
                ('Once more after 30 minutes', CareAgain.halfHour),
                ('Again every day', CareAgain.daily),
              ])
                _choice(label, _again == again,
                    () => _change('again', () {
                          _again = again;
                          _againFollows = false;
                        })),
            ]),
          ],
        ],
      );

  String _lookSummary() {
    final Folder? folder = _folder;
    return <String>[
      if (folder == null) 'No folder' else 'In ${folder.name}',
      if (_notes.text.trim().isNotEmpty) 'with notes',
    ].join(', ');
  }

  Widget _look() {
    final List<Folder> folders = ref.watch(foldersProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // The name of the field stands on its edge.
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          initialValue: _folder?.id ?? '',
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Folder'),
          items: <DropdownMenuItem<String>>[
            const DropdownMenuItem<String>(value: '', child: Text('No folder')),
            for (final Folder folder in folders)
              DropdownMenuItem<String>(
                value: folder.id,
                child: EmojiText(folder.emoji, folder.name,
                    overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (String? id) =>
              _change('folder', () => _folderId = id ?? ''),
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
        EmojiField(
          emoji: _emoji,
          fitting: <String>{
            '🔔',
            for (final CareSuggestion s
                in CareSuggestion.of(_folder))
              s.emoji,
            '💊', '✂️', '🌱',
          }.take(6).toList(),
          onPicked: (String emoji) => _change('emoji', () => _emoji = emoji),
        ),
        const SizedBox(height: 14),
        const Text('Colour'),
        const SizedBox(height: 6),
        ColorField(
          color: _color,
          onPicked: (int color) => _change('color', () => _color = color),
        ),
      ],
    );
  }
}

/// A chosen time of day: a tap changes it, the cross removes it.
class _TimeChoice extends StatelessWidget {
  const _TimeChoice({
    required this.label,
    required this.onTap,
    required this.onRemove,
  });

  final String label;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return Material(
      color: style.accent,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(style.buttonRadius)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Semantics(
            container: true,
            button: true,
            selected: true,
            child: InkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.only(left: 14),
                  child: Align(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Text(label,
                        style: quietText(context, 15,
                            weight: FontWeight.w600, color: style.onAccent)),
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Remove $label',
            icon: Icon(Icons.close_rounded, size: 19, color: style.onAccent),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}
