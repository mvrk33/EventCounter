import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../events/models/event_model.dart';
import '../../events/providers/filtered_events_provider.dart';
import '../../looks/look_views.dart';
import '../../looks/pages/event_page.dart';
import '../../looks/pages/look_fields.dart';
import '../../looks/views/quiet_parts.dart';
import '../../money/money_provider.dart';
import '../../money/money_sheet.dart';
import '../day_facts.dart';
import '../great_day_events.dart';
import '../great_day_words.dart';
import '../widgets/special_parts.dart';

/// Indian trains can be booked this many days before.
const int _trainDays = 60;

/// What is proposed for a visit on [visit], or at any time of [day]: what to do
/// and until when.
List<(String item, String hint)> visitChecklist(GreatDay day, DateTime today,
    {DateTime? visit}) {
  final DateTime start = visit ?? day.start;
  final DateTime train =
      DateTime(start.year, start.month, start.day - _trainDays);
  // Rooms near the water go first.
  final DateTime room = DateTime(start.year, start.month - 3);
  return <(String, String)>[
    ('Choose the days', visit == null ? whenOf(day) : longDate(visit)),
    (
      'Book the train',
      train.isAfter(today)
          ? 'from ${DateFormat('d MMMM').format(train)}'
          : 'can be booked now'
    ),
    (
      'Find a place to stay',
      room.isAfter(today)
          ? 'before ${DateFormat('MMMM').format(room)}'
          : 'soon, rooms go fast'
    ),
    ('Ask the family', ''),
  ];
}

/// How long before [start] to be reminded: those that are still ahead.
List<(int days, String label)> visitReminders(DateTime start, DateTime today) =>
    <(int, String)>[
      for (final (int, String) one in const <(int, String)>[
        (180, '6 months before'),
        (60, '2 months before'),
        (7, 'A week before'),
        (1, 'The day before'),
      ])
        if (DateHelpers.daysBetween(today, start) > one.$1) one,
    ];

/// Proposes a checklist and early reminders for a visit, and saves them with the
/// event.
class PlanVisitPage extends ConsumerStatefulWidget {
  const PlanVisitPage(this.day, {super.key});

  final GreatDay day;

  @override
  ConsumerState<PlanVisitPage> createState() => _PlanVisitPageState();
}

class _PlanVisitPageState extends ConsumerState<PlanVisitPage> {
  /// The event, if there is one already: the page shows what it has.
  late final EventModel? _old = ref.read(addedDaysProvider).of(widget.day);

  /// The day the user goes, or null for all days of it.
  late DateTime? _visit = switch (_old) {
    final EventModel old
        when old.recurrence == EventRecurrence.once &&
            old.lastDay == null &&
            (lastDayOf(widget.day).isAfter(widget.day.start) ||
                !DateHelpers.sameDay(old.date, widget.day.start)) =>
      DateHelpers.normalizeDay(old.date),
    _ => null,
  };
  DateTime get _start => _visit ?? widget.day.start;

  List<(String, String)> get _items =>
      visitChecklist(widget.day, ref.read(todayProvider), visit: _visit);
  List<(int, String)> get _reminders =>
      visitReminders(_start, ref.read(todayProvider));
  late final Set<String> _chosen = <String>{
    for (final (String item, _) in _items)
      if (!_isPlanned || _old!.checklist.contains(item)) item,
  };

  /// Whether this page has been here before, and not all is to be proposed again.
  late final bool _isPlanned =
      _items.any(((String, String) one) => _old?.checklist.contains(one.$1) ?? false);
  late Set<int> _days = <int>{
    if (!_isPlanned) ..._usualDays(),
    for (final (int days, _) in _reminders)
      if (_old?.reminderDays.contains(days) ?? false) days,
  };
  Set<int> _usualDays() => <int>{
        for (final (int days, _) in _reminders)
          if (days > 1) days,
      };

  /// Those of the event that are not on this page stay.
  List<int> get _allReminders => <int>{
        0,
        ..._days,
        for (final int days in _old?.reminderDays ?? const <int>[])
          if (!_reminders.any(((int, String) one) => one.$1 == days)) days,
      }.toList()
        ..sort();
  List<String> get _checklist {
    final List<String> items = <String>[
      for (final (String item, _) in _items) item,
    ];
    return <String>{
      for (final String item in _old?.checklist ?? const <String>[])
        if (!items.contains(item) || _chosen.contains(item)) item,
      ...items.where(_chosen.contains),
    }.toList();
  }

  void _setVisit(DateTime? visit) => setState(() {
        _visit = visit;
        // Of another day, others are still ahead.
        _days = _usualDays();
      });

  Future<void> _pickVisit() async {
    final DateTime? picked = await pickVisit(context, widget.day,
        today: ref.read(todayProvider), chosen: _visit);
    if (picked != null && mounted) _setVisit(picked);
  }
  bool _isBusy = false;

  Future<void> _save({bool withMoney = false}) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    final NavigatorState navigator = Navigator.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      final EventModel event = await saveGreatDay(
        context,
        widget.day,
        visit: _visit,
        reminderDays: _allReminders,
        checklist: _checklist,
      );
      if (withMoney && mounted) await showMoneySheet(context, event);
      if (!mounted) return;
      navigator.pushReplacement(MaterialPageRoute<void>(
          settings: RouteSettings(name: EventPage.routeOf(event.id)),
          builder: (_) => EventPage(id: event.id)));
    } catch (e) {
      debugPrint('Saving the visit failed: $e');
      messenger.showSnackBar(const SnackBar(
          content: Text('Could not save the event. Please try again.')));
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    Widget tick(String label, String hint, bool isOn, VoidCallback onTap) =>
        CheckboxListTile(
          value: isOn,
          onChanged: (_) => setState(onTap),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: const EdgeInsets.symmetric(horizontal: 8),
          title: Text(label, style: quietText(context, 15.5, height: 1.3)),
          subtitle: hint.isEmpty
              ? null
              : Text(hint,
                  style: quietText(context, 13.5,
                      height: 1.3, color: style.dim)),
        );
    Widget part(String title, String text, List<Widget> children) =>
        SpecialCard(
          padding: const EdgeInsets.fromLTRB(6, 14, 6, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Semantics(
                  header: true,
                  child: Text(title,
                      style: quietText(context, 17,
                          weight: FontWeight.w700, height: 1.3)),
                ),
              ),
              if (text.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(text,
                      style: quietText(context, 13.5,
                          height: 1.35, color: style.dim)),
                ),
              ...children,
            ],
          ),
        );
    return SpecialPage(
      title: 'Plan a visit',
      bottom: LookBottomBar(
        child: FilledButton(
          onPressed: _isBusy ? null : _save,
          child: const Text('Save'),
        ),
      ),
      slivers: <Widget>[
        specialSliver(
          Semantics(
            container: true,
            child: DecoratedBox(
              decoration: style.boxOf(20),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: SpecialRow(
                  lead: SpecialTile(widget.day.picture,
                      color: colourOf(widget.day)),
                  title: widget.day.name,
                  text: '${whenOf(widget.day)}, '
                      '${statusOf(widget.day).toLowerCase()}',
                  end: DaysLeft(widget.day, color: null),
                ),
              ),
            ),
          ),
        ),
        if (lastDayOf(widget.day).isAfter(widget.day.start))
          specialSliver(
            SpecialCard(
              onTap: _pickVisit,
              child: SpecialRow(
                lead: const SpecialTile('calendar', color: Color(0xFF1F5F8B)),
                title: 'When do you go?',
                text: _visit == null
                    ? isNow(widget.day, ref.watch(todayProvider))
                        ? 'It has begun. Choose your day to be reminded early'
                        : 'All its days. Tap to choose yours'
                    : longDate(_visit!),
                end: _visit == null
                    ? const Icon(Icons.chevron_right_rounded)
                    : IconButton(
                        tooltip: 'All its days',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => _setVisit(null),
                      ),
              ),
            ),
          ),
        specialSliver(part('Your visit', 'Made for you', <Widget>[
          for (final (String item, String hint) in _items)
            tick(
                item,
                hint,
                _chosen.contains(item),
                () => _chosen.contains(item)
                    ? _chosen.remove(item)
                    : _chosen.add(item)),
        ])),
        if (_reminders.isNotEmpty)
          specialSliver(part(
              'Remind me early', 'And on the day itself', <Widget>[
            for (final (int days, String label) in _reminders)
              tick(
                  label,
                  DateFormat('EEEE d MMMM y').format(DateTime(
                      _start.year, _start.month, _start.day - days)),
                  _days.contains(days),
                  () => _days.contains(days)
                      ? _days.remove(days)
                      : _days.add(days)),
          ])),
        if (ref.watch(moneyProvider).isThere)
          specialSliver(
            SpecialCard(
              onTap: _isBusy ? null : () => _save(withMoney: true),
              child: const SpecialRow(
                lead: FluentPicture('money_bag', 34),
                title: 'Budget in Spendlight',
                text: 'Saves the visit, and plans the money for it',
                end: Icon(Icons.chevron_right_rounded),
              ),
            ),
          ),
        const SliverToBoxAdapter(
          child: SpecialNote('The checklist and the reminders are a suggestion. '
              'Change what you like.'),
        ),
      ],
    );
  }
}
