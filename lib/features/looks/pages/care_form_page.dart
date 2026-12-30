import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../care/care_line.dart';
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
import '../../notifications/notifications_allowed.dart';
import '../look.dart';
import '../look_views.dart';
import '../views/event_row.dart';
import '../views/quiet_parts.dart';
import 'care_actions.dart';
import 'care_parts.dart';
import 'care_views.dart';
import 'event_form_page.dart';
import 'event_page.dart';
import 'folder_form_page.dart';
import 'folder_parts.dart';
import 'folder_texts.dart';
import 'look_fields.dart';
import 'look_parts.dart';

/// Makes a reminder, or edits [existing]. One line such as "flea treatment every
/// month" says most of it: its name, picture, folder and rhythm. What was found
/// is shown, and can be changed below.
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

  /// Empty for none. That of a folder which is not here is kept: it may only be
  /// on its way from another device.
  late String _folderId = widget.existing?.folderId ?? widget.folder?.id ?? '';
  late int _every = widget.existing?.every ?? 1;
  late CareUnit _unit = widget.existing?.unit ?? CareUnit.days;

  /// What was chosen, also while the rhythm does not allow it: whoever only
  /// tries another one gets it back. See [_from] and [_times].
  late CareFrom _chosenFrom = widget.existing?.from ?? CareFrom.plan;
  late List<int> _chosenTimes = widget.existing?.times ?? const <int>[];

  /// The first day, or the first moment for hours. Null if nothing was chosen.
  DateTime? _start;

  /// When a new one was done last. Then the first time is the one after it.
  DateTime? _lastDone;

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

  /// What the line says, and which fields were filled in with it. Not for one that is there
  /// already: its line is only its name.
  CareLine? _line;
  List<String> _found = const <String>[];

  /// Times from the line that could also be twelve hours earlier or later, until
  /// the user has said which it is.
  Set<int> _unsure = const <int>{};

  /// The line that was already asked about when it was saved.
  String? _askedFor;

  /// Whether the words for the rhythm belong to the name after all.
  bool _keepsWords = false;

  /// As it is saved.
  String get _name {
    final String typed = _title.text.trim();
    final CareLine? line = _line;
    if (line == null || _keepsWords) return typed;
    // Written as it was typed, if nothing was taken out of it.
    return line.title.toLowerCase() == typed.toLowerCase()
        ? asSentence(typed)
        : line.title;
  }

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
        _until, _remind, _again, _lastDone,
      ].join('\n');

  @override
  void initState() {
    super.initState();
    _againFollows = _again == _usualAgain;
    _untouched = _contents;
  }

  /// Fills in what the line says, but never over what the user has chosen. What
  /// is no longer in the line is forgotten again.
  void _read() {
    _error = null;
    if (widget.existing != null) return;
    final DateTime now = DateTime.now();
    final CareLine line = CareLine.read(_title.text, now,
        uses24Hours: MediaQuery.alwaysUse24HourFormatOf(context));
    if (_title.text.trim().isEmpty) _keepsWords = false;
    _line = line;
    final ({CareSuggestion suggestion, FolderKind? kind})? about =
        CareSuggestion.forTitle(line.title);
    final CareSuggestion? usual = about?.suggestion;
    bool isFree(String field) => !_touched.contains(field);
    final List<String> found = <String>[];

    if (isFree('emoji')) _emoji = usual?.emoji ?? '🔔';
    if (widget.folder == null && isFree('folder')) {
      final Folder? folder = CareSuggestion.folderFor(
          _title.text, about?.kind, ref.read(foldersProvider));
      _folderId = folder?.id ?? '';
      if (folder != null) found.add('folder');
      if (isFree('color')) {
        _color = nearestLookColor(folder?.color ?? 0xFF43A047);
      }
    }
    if (isFree('rhythm')) {
      final int every = line.every ?? usual?.every ?? 1;
      final CareUnit unit = line.unit ?? usual?.unit ?? CareUnit.days;
      if (line.hasRhythm) found.add('rhythm');
      _showsEvery = every != 1 || !_simple.containsKey(unit);
      _setRhythm(every, unit);
    }
    if (isFree('times')) {
      _chosenTimes = line.times ?? usual?.times ?? const <int>[];
      _unsure = line.unsureTimes;
      if (line.times != null) found.add('times');
    }
    if (isFree('from')) {
      _chosenFrom = line.isByCalendar || (line.times?.length ?? 0) > 1
          ? CareFrom.plan
          : usual?.from ?? CareFrom.plan;
    }
    if (isFree('start')) {
      _start = line.start;
      if (line.start != null) found.add('start');
    }
    if (isFree('until')) {
      _until = line.until;
      if (line.until != null) found.add('until');
    }
    _found = found;
    _followTimes();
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
        title: _name,
        paused: false,
        until: () => _until,
        remind: _remind,
        again: _again,
      );
    }
    final DateTime? lastDone = _lastDone;
    final CareTask made = withRhythm(
        CareTask(
          id: '',
          title: _name,
          emoji: _emoji,
          color: _color,
          every: _every,
          unitName: _unit.name,
          fromName: _from.name,
          start: lastDone ?? _start ?? now,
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
    if (lastDone != null) {
      return made.withEntry(CareAction.done, _slotOf(lastDone, made.times),
          now: now, doneAt: lastDone);
    }
    return _start == null ? withFirstTimeAhead(made, now) : made;
  }

  /// The name of the time that was done on [day].
  static String _slotOf(DateTime day, List<int> times) {
    String two(int number) => '$number'.padLeft(2, '0');
    final int? time = times.firstOrNull;
    return '${'${day.year}'.padLeft(4, '0')}${two(day.month)}${two(day.day)}'
        '${time == null ? '' : '${two(time ~/ 60)}${two(time % 60)}'}';
  }

  void _setRhythm(int every, CareUnit unit) {
    // A day has no hour from which to count, and a moment is more than a day.
    if ((_unit == CareUnit.hours) != (unit == CareUnit.hours)) {
      _start = null;
      _startsNow = false;
      _lastDone = null;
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
        _title.value = TextEditingValue(
            text: s.title,
            selection: TextSelection.collapsed(offset: s.title.length));
        _keepsWords = false;
        _read();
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
        _unsure = const <int>{};
        _followTimes();
      });

  /// Says for one of [_unsure] which half of the day it is in.
  void _settle(int time, int chosen) => _change('times', () {
        _chosenTimes = <int>{
          for (final int other in _chosenTimes) other == time ? chosen : other,
        }.toList()
          ..sort();
        _unsure = _unsure.difference(<int>{time});
        _followTimes();
      });

  /// Whether the line says something about when that is not in the form, and
  /// that the user has not set by hand since.
  bool get _isUnclear =>
      (_line?.unclear.isNotEmpty ?? false) && !_touched.contains('rhythm');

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
    if (_unit != CareUnit.hours) {
      return _change('start', () {
        _start = day;
        _lastDone = null;
      });
    }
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

  Future<void> _pickLastDone() async {
    hideKeyboard();
    final DateTime now = DateTime.now();
    final DateTime? day = await showDatePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: now,
      initialDate:
          _lastDone ?? DateTime(now.year, now.month, now.day - 1),
    );
    if (day == null || !mounted) return;
    _change('start', () {
      // Some time that day, but not later than now.
      final DateTime noon = DateTime(day.year, day.month, day.day, 12);
      _lastDone = noon.isAfter(now) ? now : noon;
      _start = null;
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
    final bool hasNoName = _name.isEmpty;
    if (hasNoName || _everyError != null) {
      setState(() {
        if (hasNoName) _error = 'Give it a name first, like "Cut nails".';
      });
      await showField(_scroll, hasNoName ? _nameKey : _rhythmKey);
      return;
    }
    // Asked once: it can be right as it is.
    if (_isUnclear && _askedFor != _title.text) {
      _askedFor = _title.text;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(const SnackBar(
            content: Text('Check how often and when it comes, then save '
                'again.')));
      await showField(_scroll, _rhythmKey);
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
    final String title = _name;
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
        'Turn them on in Settings, Notifications.';
    if (before == null) {
      final DateTime? lastDone = _lastDone;
      final CareTask made = await care.createTask(
        title: title,
        emoji: _emoji,
        color: _color,
        every: _every,
        unit: _unit,
        from: _from,
        folderId: _folderId,
        notes: _notes.text.trim(),
        start: lastDone ?? _start,
        times: _times,
        until: _until,
        remind: _remind,
        again: _again,
      );
      if (lastDone != null) {
        await care.done(made.id,
            slot: _slotOf(lastDone, made.times), at: lastDone);
      }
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
                    _nameField(),
                    if (_name.isNotEmpty || !isNew)
                      _FoundCard(
                        emoji: _emoji,
                        color: _color,
                        name: _name.isEmpty ? 'Without a name' : _name,
                        text: _everyError == null
                            ? _nextText(draft, now, clock)
                            : 'How often is still missing',
                      ),
                    if (_name.isNotEmpty) ..._questions(clock),
                    if (_found.isNotEmpty && _name.isNotEmpty) _foundNote(),
                    _part('Folder', _folders()),
                    _part('How often', _rhythm(), key: _rhythmKey),
                    if (_unit != CareUnit.hours) _part('When', _time(clock)),
                    const SizedBox(height: 18),
                    LookFold(
                      title: 'Start, end and history',
                      summary: _startSummary(draft, now),
                      isOpen: _showsStart,
                      onTap: () => setState(() => _showsStart = !_showsStart),
                      child: _startAndEnd(draft, now, clock),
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
                      title: 'Look and notes',
                      summary: _notes.text.trim().isEmpty
                          ? 'Picture, colour and notes'
                          : 'With notes',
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
          padding: const EdgeInsets.fromLTRB(13, 6, 24, 10),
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
            ],
          ),
        ),
      );

  Widget _wrap(List<Widget> children) =>
      Wrap(spacing: 8, runSpacing: 8, children: children);

  Widget _choice(String label, bool selected, VoidCallback? onTap,
          {String? emoji}) =>
      LookChoice(label: label, emoji: emoji, selected: selected, onTap: onTap);

  /// A part of the form below its heading.
  Widget _part(String title, Widget child, {Key? key}) => LookWidth(
        key: key,
        child: Semantics(
          container: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(LookCard.side, 0, LookCard.side, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
                  child: Semantics(
                    header: true,
                    child: Text(title,
                        textScaler: quietScaler(context, 17, 28),
                        style: quietText(context, 17,
                            weight: FontWeight.w700, height: 1.25)),
                  ),
                ),
                child,
              ],
            ),
          ),
        ),
      );

  Widget _nameField() {
    final String name = _title.text.trim();
    final bool isNew = widget.existing == null;
    final List<CareSuggestion> suggestions =
        CareSuggestion.of(widget.folder);
    final LookStyle style = LookStyle.of(context);
    return LookWidth(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: LookCard.side),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Semantics(
              label: isNew ? 'Name and rhythm' : 'Name',
              child: TextField(
                key: _nameKey,
                controller: _title,
                autofocus: isNew,
                textCapitalization: TextCapitalization.sentences,
                style: quietText(context, 18.5, weight: FontWeight.w600),
                minLines: 1,
                maxLines: 3,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(_read),
                decoration: InputDecoration(
                  hintText: isNew
                      ? 'Flea treatment every month'
                      : 'What should not be forgotten?',
                  hintMaxLines: 3,
                  errorText: _error,
                  errorMaxLines: 3,
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(style.buttonRadius),
                    borderSide: BorderSide(color: style.accent, width: 2),
                  ),
                ),
              ),
            ),
            // Out of the way as soon as something else is typed.
            if (isNew &&
                (name.isEmpty ||
                    suggestions
                        .any((CareSuggestion s) => s.title == name))) ...<Widget>[
              const SizedBox(height: 10),
              _wrap(<Widget>[
                for (final CareSuggestion s in suggestions)
                  _choice(s.title, s.title == name, () => _suggest(s),
                      emoji: s.emoji),
              ]),
            ],
          ],
        ),
      ),
    );
  }

  /// What the line left open: people take medicine by it, so nothing is guessed
  /// in silence.
  List<Widget> _questions(CareClock clock) {
    final CareLine? line = _line;
    if (line == null) return const <Widget>[];
    Widget note(String text, {bool isWarning = false, List<Widget>? choices}) =>
        LookWidth(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Semantics(
                  liveRegion: isWarning,
                  child: Text(text,
                      style: quietText(context, 15,
                          weight: isWarning || choices != null
                              ? FontWeight.w600
                              : FontWeight.w400,
                          height: 1.35,
                          color: isWarning
                              ? lateColour(context)
                              : choices != null
                                  ? LookStyle.of(context).ink
                                  : LookStyle.of(context).dim)),
                ),
                if (choices != null) ...<Widget>[
                  const SizedBox(height: 8),
                  _wrap(choices),
                ],
              ],
            ),
          ),
        );
    final List<int> times = _times;
    // The usual time of a medicine is as much of a guess as "at night".
    final bool guessesTimes = !_touched.contains('times') &&
        (_unit == CareUnit.hours
            ? line.guessesTimes && !_touched.contains('start')
            : times.isNotEmpty && (line.guessesTimes || line.times == null));
    return <Widget>[
      if (_isUnclear)
        for (final MapEntry<String, CareDoubt> open in line.unclear.entries)
          note(
              switch (open.value) {
                CareDoubt.days => 'One reminder cannot follow “${open.key}”. '
                    'Choose how often below, or make a reminder for each day.',
                CareDoubt.needed => '“${open.key}” has no fixed time. Choose '
                    'below how often it should remind you.',
                CareDoubt.words => '“${open.key}” was not understood. Check '
                    'below how often and when it comes.',
              },
              isWarning: true),
      if (_unit != CareUnit.hours)
        for (final int time in times)
          if (_unsure.contains(time))
            note(time % 720 < 60 ? 'Noon or midnight?' : 'Morning or evening?',
                choices: <Widget>[
              for (final int either in <int>[time % 720, time % 720 + 720])
                _choice(clock(either), either == time,
                    () => _settle(time, either)),
            ]),
      if (guessesTimes)
        note(_unit == CareUnit.hours
            ? 'No exact time was named. 8 in the morning is only a suggestion.'
            : 'No exact time was named. ${careTimes(times, clock)} '
                '${times.length == 1 ? 'is' : 'are'} only a suggestion, which '
                'you can change below.'),
      if (line.guessesRhythm && !_touched.contains('rhythm') && _until == null)
        note('A reminder comes again: this one ${switch (_unit) {
          CareUnit.weeks => 'every week',
          CareUnit.months => 'every month',
          _ => 'every year',
        }}. For only one time, choose an end below.'),
    ];
  }

  /// Which of it was found in the line, and a way to leave the line alone.
  Widget _foundNote() {
    // Not what the user has changed since.
    final List<String> found = <String>[
      for (final String field in _found)
        if (!_touched.contains(field))
          switch (field) {
            'times' => 'time',
            'start' => 'first day',
            'until' => 'end',
            _ => field,
          },
    ];
    final bool tookWords = !_keepsWords &&
        _line!.title.toLowerCase() != _title.text.trim().toLowerCase();
    return LookWidth(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (found.isNotEmpty)
              Text(
                '${asSentence(joined(found))} ${found.length == 1 ? 'was' : 'were'} found '
                'in what you typed.',
                style: quietText(context, 14,
                    height: 1.35, color: LookStyle.of(context).dim)),
            if (tookWords)
              TextButton(
                style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    textStyle: quietText(context, 14, weight: FontWeight.w600)),
                onPressed: () => setState(() => _keepsWords = true),
                child: const Text('Keep all words in the name'),
              ),
          ],
        ),
      ),
    );
  }

  /// All folders with their pictures, one for none, and one that makes another.
  Widget _folders() {
    final List<Folder> folders = ref.watch(foldersProvider);
    final Folder? chosen = _folder;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        const double gap = 8;
        final double least = 78 * textScaleOf(context).clamp(1, 2);
        final int columns = ((box.maxWidth + gap) ~/ (least + gap)).clamp(2, 6);
        final double width = (box.maxWidth - gap * (columns - 1)) / columns;
        void choose(String id) => _change('folder', () => _folderId = id);
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: <Widget>[
            for (final Folder folder in folders)
              _FolderTile(
                width: width,
                label: folder.name,
                picture: QuietEmoji(folder.emoji, size: 28),
                selected: folder.id == chosen?.id,
                onTap: () => choose(folder.id),
              ),
            _FolderTile(
              width: width,
              label: 'No folder',
              picture: Icon(Icons.folder_off_outlined,
                  size: 26, color: LookStyle.of(context).dim),
              selected: chosen == null,
              onTap: () => choose(''),
            ),
            _FolderTile(
              width: width,
              label: 'New',
              spoken: newFolderLabel,
              picture: Icon(Icons.add_rounded,
                  size: 26, color: LookStyle.of(context).ink),
              selected: false,
              isOutline: true,
              onTap: _addFolder,
            ),
          ],
        );
      },
    );
  }

  Future<void> _addFolder() async {
    hideKeyboard();
    final Folder? made = await Navigator.of(context).push<Folder>(
        MaterialPageRoute<Folder>(builder: (_) => const FolderFormPage()));
    if (made != null && mounted) {
      _change('folder', () => _folderId = made.id);
    }
  }

  Widget _rhythm() {
    final List<CareUnit> simple = _simple.keys.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        LookSegments(
          labels: <(String, String)>[
            for (final CareUnit unit in simple)
              (
                asSentence(unit.name.substring(0, unit.name.length - 1)),
                _simple[unit]!
              ),
            ('Other', 'Every so many hours, days, weeks, months or years'),
          ],
          chosen: _showsEvery ? simple.length : simple.indexOf(_unit),
          onChosen: (int i) => _change('rhythm', () {
            if (i < simple.length) {
              _showsEvery = false;
              _setRhythm(1, simple[i]);
            } else if (!_showsEvery) {
              _showsEvery = true;
              _setRhythm(_every == 1 ? 2 : _every, _unit);
            }
          }),
        ),
        if (_showsEvery) ...<Widget>[
          const SizedBox(height: 12),
          _everyField(),
          if (_everyError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
              child: Text('Choose a number of 1 or more.',
                  style: quietText(context, 15,
                      weight: FontWeight.w600,
                      height: 1.35,
                      color: lateColour(context))),
            ),
        ],
      ],
    );
  }

  /// "Every month, first today". Nobody has to work it out from the rhythm.
  String _nextText(CareTask draft, DateTime now, CareClock clock) {
    // When it goes on, what was due meanwhile does not count.
    if (widget.existing?.paused ?? false) {
      return 'Paused. Nothing is due until you resume it.';
    }
    final CareStatus next = careStatus(draft, now);
    return next.slot == null
        ? 'It ends before the first time.'
        : careInShort(draft, next, now, clock,
            isNew: widget.existing == null && _lastDone == null);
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

  /// The times of day that need only one tap.
  static const List<int> _usualTimes = <int>[8 * 60, 20 * 60];

  Widget _time(CareClock clock) {
    final List<int> times = _times;
    final int usual =
        times.length == 1 ? _usualTimes.indexOf(times.single) : -1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        LookSegments(
          labels: <(String, String)>[
            ('Any time', 'Any time'),
            for (final int time in _usualTimes) (clock(time), clock(time)),
            ('Choose', 'Choose a time'),
          ],
          chosen: times.isEmpty
              ? 0
              : usual >= 0
                  ? usual + 1
                  : _usualTimes.length + 1,
          onChosen: (int i) => i == 0
              ? _setTimes(const <int>[])
              : i <= _usualTimes.length
                  ? _setTimes(<int>[_usualTimes[i - 1]])
                  // Another one instead of the only one.
                  : _pickTime(times.length == 1 ? times.single : null),
        ),
        if (times.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          _wrap(<Widget>[
            if (usual < 0)
              for (final int time in times)
                _TimeChoice(
                  label: clock(time),
                  onTap: () => _pickTime(time),
                  onRemove: () => _setTimes(<int>[
                    for (final int other in times)
                      if (other != time) other,
                  ]),
                ),
            // After the last time, there is only one next time.
            if (_from == CareFrom.plan)
              _choice('Another time', false, _pickTime),
          ]),
        ],
      ],
    );
  }

  /// "Starts today, then 3 weeks after it was done".
  String _startSummary(CareTask draft, DateTime now) {
    final DateTime? until = _until;
    return <String>[
      if (_lastDone case final DateTime lastDone)
        'Last done ${_dayText(lastDone, now)}'
      else if (widget.existing == null)
        'Starts ${_dayText(_firstDay(draft, now), now)}'
      else
        'Started ${_dayText(draft.start, now)}',
      if (_canCount) _from == CareFrom.done ? _afterDone : _byCalendar(draft),
      if (until != null) 'ends ${_dayText(until, now)}',
    ].join(', ');
  }

  /// What comes on the last day of each month begins on a 31st that can be over.
  DateTime _firstDay(CareTask draft, DateTime now) =>
      widget.existing == null && DateHelpers.daysBetween(draft.start, now) > 0
          ? careStatus(draft, now).slot?.at ?? draft.start
          : draft.start;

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

  Widget _startAndEnd(CareTask draft, DateTime now, CareClock clock) {
    final DateTime today = DateTime(now.year, now.month, now.day);
    // Counted from the last time, the start of old is long over: what can be
    // moved is the next time.
    final bool isNext = widget.existing != null &&
        (_from == CareFrom.done || _unit == CareUnit.hours);
    final DateTime shown = (widget.existing == null ? null : _start) ??
        (isNext ? careStatus(draft, now).slot?.at : null) ??
        _firstDay(draft, now);
    final DateTime tomorrow =
        DateTime(today.year, today.month, today.day + 1);
    // Whoever has just done it wants to start one time later.
    final DateTime later = _canCount
        ? careSlotAfterDone(draft.copyWith(times: const <int>[]), now).at
        : tomorrow;
    // One that was done already goes on from there.
    bool isDay(DateTime day) =>
        _lastDone == null && DateHelpers.sameDay(shown, day);
    void setStart(DateTime day) => _change('start', () {
          _start = day;
          _lastDone = null;
        });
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
                'Today', isDay(today), () => setStart(today)),
            _choice(_canCount ? 'In $_spanText' : 'Tomorrow', isDay(later),
                () => setStart(later)),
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
                  : _lastDone == null && !isDay(today) && !isDay(later),
              () => _pickStart(shown)),
        ]),
        if (widget.existing == null && _unit != CareUnit.hours) ...<Widget>[
          const SizedBox(height: 16),
          const Text('Done before?'),
          const SizedBox(height: 6),
          _wrap(<Widget>[
            _choice('Not yet', _lastDone == null,
                () => _change('start', () => _lastDone = null)),
            _choice(
                _lastDone == null
                    ? 'Last time'
                    : 'Last time: ${shortDate(_lastDone!)}',
                _lastDone != null,
                _pickLastDone),
          ]),
        ],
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
        if (widget.existing case final CareTask existing) ...<Widget>[
          const SizedBox(height: 14),
          const Text('History'),
          const SizedBox(height: 6),
          _HistoryText(existing, now: now, clock: clock),
        ],
      ],
    );
  }

  /// Why reminders do not come as they should, if that is so.
  String? _warning() {
    if (!_remind) return null;
    if (ref.watch(notificationsAllowedProvider).valueOrNull == false) {
      return 'Notifications are off';
    }
    if (!ref.watch(careRemindersActiveProvider)) return 'Off on this phone';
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
            if (!ref.watch(careRemindersActiveProvider))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: <Widget>[
                    const Text('Reminders are off on this phone.'),
                    OutlinedButton(
                      onPressed: () async {
                        final PhoneSwitch all =
                            ref.read(notificationsOnProvider.notifier);
                        await ref
                            .read(careRemindersOnProvider.notifier)
                            .set(true);
                        await all.set(true);
                      },
                      child: const Text('Turn them on'),
                    ),
                  ],
                ),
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

  Widget _look() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // The name of the field stands on its edge.
        const SizedBox(height: 6),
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

/// What the reminder will be: its picture, name and rhythm.
class _FoundCard extends StatelessWidget {
  const _FoundCard({
    required this.emoji,
    required this.color,
    required this.name,
    required this.text,
  });

  final String emoji;
  final int color;
  final String name;
  final String text;

  @override
  Widget build(BuildContext context) {
    final Widget words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 1,
      children: <Widget>[
        Text(name,
            textScaler: quietScaler(context, 16.5, 34),
            style: quietText(context, 16.5,
                weight: FontWeight.w700, height: 1.25)),
        Text(text,
            style: quietText(context, 14.5,
                height: 1.35, color: LookStyle.of(context).dim)),
      ],
    );
    final Widget picture = PictureTile(emoji, color: color);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: LookCard(children: <Widget>[
        MergeSemantics(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: isTight(context)
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: <Widget>[picture, words],
                  )
                : Row(
                    spacing: 13,
                    children: <Widget>[picture, Expanded(child: words)],
                  ),
          ),
        ),
      ]),
    );
  }
}

/// A folder to choose, with its picture above its name.
class _FolderTile extends StatelessWidget {
  const _FolderTile({
    required this.width,
    required this.label,
    this.spoken,
    required this.picture,
    required this.selected,
    this.isOutline = false,
    required this.onTap,
  });

  final double width;
  final String label;

  /// For screen readers, if it is not [label].
  final String? spoken;
  final Widget picture;
  final bool selected;

  /// Only an outline, for one that is not there yet.
  final bool isOutline;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final BorderRadius radius = BorderRadius.circular(20);
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: spoken ?? label,
      excludeSemantics: true,
      onTap: onTap,
      child: Container(
        width: width,
        decoration: isOutline ? null : style.boxOf(20),
        foregroundDecoration: BoxDecoration(
          borderRadius: radius,
          border: selected
              ? Border.all(color: style.accent, width: 2)
              : isOutline
                  ? Border.all(
                      color: style.dim.withValues(alpha: 0.45), width: 1.5)
                  : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 84),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 6,
                children: <Widget>[
                  SizedBox(height: 34, child: Center(child: picture)),
                  Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: quietText(context, 13.5,
                          weight:
                              selected ? FontWeight.w700 : FontWeight.w600,
                          height: 1.25)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// When it was done last. Its own page has all of it, and can take it back.
class _HistoryText extends StatelessWidget {
  const _HistoryText(this.task, {required this.now, required this.clock});

  final CareTask task;
  final DateTime now;
  final CareClock clock;

  static const int _shown = 3;

  @override
  Widget build(BuildContext context) {
    final List<CareEntry> all = task.handled.values.toList()
      ..sort((CareEntry a, CareEntry b) => b.doneAt.compareTo(a.doneAt));
    return Text(all.isEmpty
        ? 'Not done yet'
        : <String>[
            for (final CareEntry entry in all.take(_shown))
              '${entry.action == CareAction.skipped ? 'Skipped' : 'Done'} '
                  '${careMoment(entry.doneAt, now, clock)}',
            if (all.length > _shown)
              'and ${all.length - _shown} more on its page',
          ].join('\n'));
  }
}
