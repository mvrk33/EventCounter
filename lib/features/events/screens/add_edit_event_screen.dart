import 'dart:async';

import 'package:flex_color_picker/flex_color_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../../core/user_context_provider.dart';
import '../../../shared/widgets/liquid_glass.dart';
import '../../../core/constants.dart';
import '../../notifications/notification_service.dart';
import '../../../shared/utils/date_helpers.dart';
import '../models/event_model.dart';
import '../models/suggestion_result.dart';
import '../providers/events_provider.dart';
import '../utils/suggestion_engine.dart';

class AddEditEventScreen extends ConsumerStatefulWidget {
  const AddEditEventScreen({this.existing, super.key});
  final EventModel? existing;

  @override
  ConsumerState<AddEditEventScreen> createState() => _AddEditEventScreenState();
}

class _AddEditEventScreenState extends ConsumerState<AddEditEventScreen> {
  late final TextEditingController _titleController;
  late final TextEditingController _notesController;

  /// A task that is typed but not yet added to the list.
  final TextEditingController _taskController = TextEditingController();
  late DateTime _date;
  late String _category;
  late int _color;
  late String _emoji;
  late List<int> _reminderDays;
  late EventCountUnit _countUnit;
  late EventRecurrence _recurrence;

  /// For repeating events that have started, see [EventModel.modeFor].
  late bool _countUp;
  late bool _liveNotification;

  // New Smart Fields
  late String? _mood;
  late List<String> _checklist;
  late Set<String> _checklistDone;

  /// Tasks that go with the last accepted suggestion.
  List<String> _offeredItems = const <String>[];
  late bool _requiresTravel;
  late String? _visualTheme;
  late Duration? _duration;

  SuggestionResult? _pendingSuggestion;
  bool _advancedOpen = false;
  bool _suggestionDismissed = false;
  bool _userHasCustomised = false;
  bool _bannerExpanded = false;

  /// What the user has set, which a suggestion must not undo.
  final Set<_Choice> _chosen = <_Choice>{};
  bool _notificationPermissionChecked = false;
  bool _hasNotificationPermission = true;

  /// Debounce timer for the suggestion engine.
  Timer? _debounce;

  /// The controller also reports when only the cursor moves.
  late String _lastTitle;

  static const List<String> _emojiRow = <String>[
    '🎂',
    '🎉',
    '✈️',
    '💪',
    '🏆',
    '❤️',
    '🌟',
    '🗓️',
    '🎯',
    '🚀',
    '🩺',
    '💼',
    '🎓',
    '🥳',
  ];

  @override
  void initState() {
    super.initState();
    final EventModel? e = widget.existing;
    _titleController = TextEditingController(text: e?.title ?? '');
    _notesController = TextEditingController(text: e?.notes ?? '');
    final DateTime now = DateTime.now();
    _date = e?.date ?? DateTime(now.year, now.month, now.day + 1);
    _category = e?.category ?? 'Other';
    _color = e?.color ?? const Color(0xFF5E6AD2).toARGB32();
    _emoji = e?.emoji ?? '🗓️';
    _reminderDays = List<int>.from(e?.reminderDays ?? <int>[0, 1]);
    _countUnit = e?.countUnit ?? EventCountUnit.days;
    _recurrence = e?.recurrence ?? EventRecurrence.once;
    _countUp = e != null &&
        e.recurrence != EventRecurrence.once &&
        e.mode == EventMode.countup;
    _liveNotification = e?.liveNotification ?? false;

    _mood = e?.mood;
    _checklist = List<String>.from(e?.checklist ?? <String>[]);
    _checklistDone = <String>{...?e?.checklistDone};
    _requiresTravel = e?.requiresTravel ?? false;
    _visualTheme = e?.visualTheme;
    _duration = e?.duration;

    if (e != null) {
      _chosen.addAll(<_Choice>[
        if (e.recurrence != EventRecurrence.once) _Choice.repeat,
        if (e.reminderDays.isNotEmpty) _Choice.reminders,
        if (e.mood != null) _Choice.mood,
        if (e.duration != null) _Choice.duration,
      ]);
    }

    // Reset suggestion flags to allow fresh suggestions on edit
    _userHasCustomised = false;
    _suggestionDismissed = false;

    _contentsAtStart = _contents();
    _lastTitle = _titleController.text;
    _titleController.addListener(_onTitleChanged);
    _refreshNotificationPermissionState();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _titleController.dispose();
    _notesController.dispose();
    _taskController.dispose();
    super.dispose();
  }

  void _onTitleChanged() {
    if (_titleController.text == _lastTitle) return;
    _lastTitle = _titleController.text;
    _debounce?.cancel();

    // In edit mode, only show suggestion if the title actually changed.
    if (widget.existing != null &&
        _titleController.text.trim() == widget.existing!.title.trim()) {
      setState(() => _pendingSuggestion = null);
      return;
    }

    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      if (_userHasCustomised || _suggestionDismissed) return;

      final SuggestionResult? result =
          SuggestionEngine.analyze(_titleController.text);
      setState(() {
        _pendingSuggestion = result;
        // ── Smart Title Cleaning (Nudge) ─────────────────────────────
        if (result?.cleanedTitle != null &&
            result?.cleanedTitle != _titleController.text.trim()) {
          // We don't auto-replace, but we'll show it in the banner
        }
      });
    });
  }

  void _acceptSuggestion() {
    final SuggestionResult? s = _pendingSuggestion;
    if (s == null) return;
    // The title may just have been changed, which would bring it up again.
    _debounce?.cancel();
    setState(() {
      _category = s.primaryCategory;
      // A suggestion fills gaps; it does not undo what was set before.
      if (!_chosen.contains(_Choice.emoji)) _emoji = s.emoji;
      if (!_chosen.contains(_Choice.color)) _color = s.primaryColor;
      if (!_chosen.contains(_Choice.repeat)) {
        _recurrence = s.suggestedRecurrence;
      }
      if (s.suggestedDate != null) {
        _date = DateHelpers.normalizeDay(s.suggestedDate!);
      }
      if (s.suggestedReminderDays.isNotEmpty &&
          !_chosen.contains(_Choice.reminders)) {
        _reminderDays = List<int>.from(s.suggestedReminderDays);
      }

      // ── Apply New Smart Fields ──────────────────────────────────
      if (!_chosen.contains(_Choice.mood)) _mood = s.suggestedMood;
      // Offered below the list, and not added without asking.
      _offeredItems = s.suggestedChecklist;
      _requiresTravel = _requiresTravel || s.requiresTravel;
      _visualTheme ??= s.suggestedVisualTheme;
      if (!_chosen.contains(_Choice.duration)) _duration = s.suggestedDuration;

      // ── Apply Cleaned Title ──────────────────────────────────────
      if (s.cleanedTitle != null) {
        // Not a change by the user, which would bring up another suggestion.
        _lastTitle = s.cleanedTitle!;
        _titleController.text = s.cleanedTitle!;
      }
      _pendingSuggestion = null;
      _bannerExpanded = false;
    });
  }

  void _dismissSuggestion() {
    setState(() {
      _pendingSuggestion = null;
      _suggestionDismissed = true;
      _bannerExpanded = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bool editing = widget.existing != null;
    final scheme = Theme.of(context).colorScheme;
    final isStressed = ref.watch(userContextProvider
        .select((UserContext c) => c.stressLevel == UserStressLevel.high));

    // ── Live Theming ────────────────────────────────────────────────
    // Use the pending suggestion's colors if available to "preview" the theme.
    final Color? themePrimary = _pendingSuggestion != null
        ? Color(_pendingSuggestion!.primaryColor)
        : null;
    final Color? themeBg = _pendingSuggestion != null
        // Blended: a see-through page would show the black window behind it.
        ? Color.alphaBlend(
            Color(_pendingSuggestion!.bgColor).withValues(alpha: 0.15),
            Theme.of(context).scaffoldBackgroundColor,
          )
        : null;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, _) {
        if (!didPop) _close();
      },
      child: AnimatedTheme(
        data: Theme.of(context).copyWith(
          colorScheme: themePrimary != null
              ? ColorScheme.fromSeed(
                  seedColor: themePrimary,
                  brightness: scheme.brightness,
                )
              : null,
        ),
        duration: const Duration(milliseconds: 500),
        child: Scaffold(
          backgroundColor: themeBg,
          body: CustomScrollView(
            slivers: [
              SliverAppBar.large(
                title: Text(
                  editing ? 'Edit Event' : 'New Event',
                  style: GoogleFonts.nunito(fontWeight: FontWeight.w900),
                ),
                leading: IconButton(
                  icon: const Icon(Icons.close_rounded),
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                centerTitle: false,
                backgroundColor: scheme.surface,
                surfaceTintColor: Colors.transparent,
                stretch: true,
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 140),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    // ── Title field with smart suggestion ──────────────────────────
                    _buildTitleField(context, scheme),
                    // ── Smart suggestion banner ────────────────────────────────────
                    AnimatedSize(
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeInOut,
                      child: _pendingSuggestion != null
                          ? _buildSuggestionBanner(context, scheme)
                          : const SizedBox.shrink(),
                    ),
                    const SizedBox(height: 16),
                    // ── Date ───────────────────────────────────────────────────────
                    _buildDateTile(context, scheme),
                    const SizedBox(height: 24),
                    if (!isStressed) ...[
                      // ── Count unit ─────────────────────────────────────────────
                      _buildCountUnitSection(context, scheme),
                      const SizedBox(height: 24),
                      // ── Recurrence ─────────────────────────────────────────────
                      _buildRecurrenceSection(context, scheme),
                      const SizedBox(height: 24),
                    ],
                    // ── Reminders ──────────────────────────────────────────────
                    _buildRemindersSection(context, scheme),
                    const SizedBox(height: 24),
                    // ── Notes ──────────────────────────────────────────────────
                    _buildNotesField(context, scheme),
                    const SizedBox(height: 24),
                    // ── Checklist ──────────────────────────────────────────────
                    _buildChecklistSection(context, scheme),
                    const SizedBox(height: 24),
                    // ── Advanced section ───────────────────────────────────────────
                    if (!isStressed) _buildAdvancedSection(context, scheme),
                  ]),
                ),
              ),
            ],
          ),
          // ── Sticky save bar ────────────────────────────────────────────────
          bottomNavigationBar: Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            decoration: BoxDecoration(
              color: scheme.surface.withValues(alpha: 0.8),
              border: Border(
                top: BorderSide(
                    color: scheme.outlineVariant.withValues(alpha: 0.3)),
              ),
            ),
            child: SafeArea(
              child: AdaptiveButton(
                onPressed: _save,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(editing ? Icons.check_rounded : Icons.add_rounded),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        editing ? 'Update Event' : 'Create Event',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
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

  // ── Widgets ──────────────────────────────────────────────────────────────

  Widget _buildTitleField(BuildContext context, ColorScheme scheme) {
    return _FormCard(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: TextField(
        controller: _titleController,
        autofocus: widget.existing == null,
        textCapitalization: TextCapitalization.sentences,
        style: GoogleFonts.nunito(fontSize: 20, fontWeight: FontWeight.w800),
        decoration: InputDecoration(
          hintText: 'Event name…',
          hintStyle: GoogleFonts.nunito(
            fontWeight: FontWeight.w600,
            color: scheme.onSurface.withValues(alpha: 0.65),
          ),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          filled: false,
          prefixIcon: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            width: 56,
            height: 56,
            margin: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(_color).withValues(alpha: 0.25),
                  Color(_color).withValues(alpha: 0.1),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: Color(_color).withValues(alpha: 0.3),
                width: 1.5,
              ),
            ),
            child: Center(
              child: Text(
                _emoji,
                // Its box has a fixed size.
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontSize: 28,
                  fontFamily: 'sans-serif',
                  color: scheme.brightness == Brightness.dark
                      ? Colors.white
                      : Colors.black87,
                ),
              ),
            ),
          ),
          suffixIcon: _titleController.text.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.clear_rounded, size: 20),
                  onPressed: () {
                    _titleController.clear();
                    setState(() => _pendingSuggestion = null);
                  },
                )
              : null,
        ),
      ),
    );
  }

  Widget _buildSuggestionBanner(BuildContext context, ColorScheme scheme) {
    final SuggestionResult s = _pendingSuggestion!;
    final Color accent = Color(s.primaryColor);
    // The one the event will have.
    final String emoji = _chosen.contains(_Choice.emoji) ? _emoji : s.emoji;

    // Confidence-based label
    final String confidenceLabel = s.isAmbiguous
        ? '🤔 Ambiguous: ${s.primaryCategory}?'
        : s.confidence >= 0.80
            ? '✨ Looks like a ${s.primaryCategory}!'
            : s.confidence >= 0.50
                ? '💡 This might be a ${s.primaryCategory}'
                : '🤔 Not sure — possibly ${s.primaryCategory}?';

    // Recurrence hint text
    final String recurrenceHint = s.suggestedRecurrence != EventRecurrence.once
        ? ' · ${s.suggestedRecurrence.label}'
        : '';

    // Date hint text
    String dateHint = '';
    if (s.suggestedDate != null) {
      final bool isToday =
          DateHelpers.sameDay(s.suggestedDate!, DateTime.now());
      final bool isTomorrow = DateHelpers.sameDay(
          s.suggestedDate!, DateTime.now().add(const Duration(days: 1)));
      if (isToday) {
        dateHint = ' · Today';
      } else if (isTomorrow) {
        dateHint = ' · Tomorrow';
      } else {
        dateHint = ' · ${DateFormat('MMM d').format(s.suggestedDate!)}';
      }
    }

    // Large text needs the full width, with the buttons below it.
    final bool largeText = MediaQuery.textScalerOf(context).scale(10) > 13;
    final Widget buttons = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBox(
          height: 40,
          child: FilledButton(
            onPressed: _acceptSuggestion,
            style: FilledButton.styleFrom(
              backgroundColor: accent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
            ),
            child: Text(
              'Apply',
              style:
                  GoogleFonts.nunito(fontSize: 13, fontWeight: FontWeight.w800),
            ),
          ),
        ),
        // Dismiss
        IconButton(
          onPressed: _dismissSuggestion,
          icon: Icon(
            Icons.close_rounded,
            size: 20,
            color: accent.withValues(alpha: 0.4),
          ),
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Semantics(
        label:
            'Smart suggestion: ${s.primaryCategory}. Tap Apply to use, or dismiss.',
        child: GestureDetector(
          onTap: () => setState(() => _bannerExpanded = !_bannerExpanded),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  accent.withValues(alpha: 0.15),
                  accent.withValues(alpha: 0.05),
                ],
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: accent.withValues(alpha: 0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                // ── Compact row ─────────────────────────────────────────
                Row(
                  children: <Widget>[
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: scheme.brightness == Brightness.dark
                            ? Colors.black.withValues(alpha: 0.2)
                            : Colors.white.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.2),
                          width: 1,
                        ),
                      ),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: Text(
                          emoji,
                          key: ValueKey<String>(emoji),
                          style: TextStyle(
                            fontSize: 24,
                            fontFamily: 'sans-serif',
                            color: scheme.brightness == Brightness.dark
                                ? Colors.white
                                : Colors.black87,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            confidenceLabel,
                            style: GoogleFonts.nunito(
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                              color: accent,
                            ),
                          ),
                          Text(
                            'Tap Apply to auto-fill$recurrenceHint$dateHint',
                            style: GoogleFonts.nunito(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: accent.withValues(alpha: 0.7),
                            ),
                          ),
                          if (s.cleanedTitle != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Title will be: "${s.cleanedTitle}"',
                              style: GoogleFonts.nunito(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: accent.withValues(alpha: 0.6),
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ],
                          if (s.suggestedMood != null ||
                              s.suggestedChecklist.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Wrap(
                              children: [
                                if (s.suggestedMood != null)
                                  _BannerHint(
                                    icon: s.suggestedMood == 'High Energy'
                                        ? Icons.bolt_rounded
                                        : Icons.self_improvement_rounded,
                                    label: s.suggestedMood!,
                                    accent: accent,
                                  ),
                                if (s.suggestedMood != null &&
                                    s.suggestedChecklist.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6),
                                    child: Text('•',
                                        style: TextStyle(
                                            color:
                                                accent.withValues(alpha: 0.4),
                                            fontSize: 12)),
                                  ),
                                if (s.suggestedChecklist.isNotEmpty)
                                  _BannerHint(
                                    icon: Icons.checklist_rounded,
                                    label:
                                        '${s.suggestedChecklist.length} tasks',
                                    accent: accent,
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (!largeText) ...<Widget>[
                      const SizedBox(width: 6),
                      buttons,
                    ],
                  ],
                ),
                if (largeText)
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: buttons,
                  ),

                // ── Expanded panel ──────────────────────────────────────
                AnimatedSize(
                  duration: const Duration(milliseconds: 240),
                  alignment: Alignment.topCenter,
                  child: _bannerExpanded
                      ? _buildBannerExpanded(context, s, accent)
                      : const SizedBox(width: double.infinity),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBannerExpanded(
      BuildContext context, SuggestionResult s, Color accent) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Divider(height: 1, thickness: 0.5),
          const SizedBox(height: 10),

          // ── Emoji alternatives ───────────────────────────────────────
          if (s.emojiAlternatives.isNotEmpty) ...<Widget>[
            Text(
              'SWAP EMOJI',
              style: GoogleFonts.nunito(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: accent.withValues(alpha: 0.6),
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: <Widget>[
                // Current selection, unless the user has picked another one
                _EmojiChip(
                  emoji: s.emoji,
                  selected: !_chosen.contains(_Choice.emoji),
                  accent: accent,
                  onTap: () => setState(() => _chosen.remove(_Choice.emoji)),
                ),
                const SizedBox(width: 6),
                // Alternatives
                ...s.emojiAlternatives.map((String e) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: _EmojiChip(
                        emoji: e,
                        selected: false,
                        accent: accent,
                        onTap: () {
                          // Swap emoji and keep banner open
                          setState(() {
                            _chosen.remove(_Choice.emoji);
                            _pendingSuggestion = s.copyWith(
                              emoji: e,
                              emojiAlternatives: <String>[
                                s.emoji,
                                ...s.emojiAlternatives
                                    .where((String x) => x != e),
                              ],
                            );
                          });
                        },
                      ),
                    )),
              ],
            ),
            const SizedBox(height: 10),
          ],

          // ── Disambiguation Options ──────────────────────────────────
          if (s.isAmbiguous && s.disambiguationOptions.isNotEmpty) ...<Widget>[
            Text(
              'DID YOU MEAN?',
              style: GoogleFonts.nunito(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: accent.withValues(alpha: 0.6),
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: s.disambiguationOptions.map((String option) {
                return GestureDetector(
                  onTap: () {
                    // Re-analyze or just switch to the option
                    setState(() {
                      _pendingSuggestion = s.copyWith(
                        primaryCategory: option,
                        confidence: 0.9, // The user chose it.
                        secondaryLabels: <String>[s.primaryCategory],
                        isAmbiguous: false,
                        disambiguationOptions: const <String>[],
                      );
                    });
                  },
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: accent.withValues(alpha: 0.5)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.help_outline_rounded,
                            size: 14, color: accent),
                        const SizedBox(width: 6),
                        Text(
                          option,
                          style: GoogleFonts.nunito(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: accent),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(growable: false),
            ),
            const SizedBox(height: 10),
          ],

          // ── Secondary labels ─────────────────────────────────────────
          if (s.secondaryLabels.isNotEmpty) ...<Widget>[
            Text(
              'ALSO LOOKS LIKE',
              style: GoogleFonts.nunito(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: accent.withValues(alpha: 0.6),
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: s.secondaryLabels.map((String label) {
                return GestureDetector(
                  onTap: () {
                    // Let user switch to a secondary category
                    setState(() {
                      _pendingSuggestion = s.copyWith(
                        primaryCategory: label,
                        secondaryLabels: <String>[s.primaryCategory],
                        isAmbiguous: false,
                        disambiguationOptions: const <String>[],
                      );
                    });
                  },
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: accent.withValues(alpha: 0.3)),
                    ),
                    child: Text(
                      label,
                      style: GoogleFonts.nunito(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: accent),
                    ),
                  ),
                );
              }).toList(growable: false),
            ),
            const SizedBox(height: 10),
          ],

          // ── Recurrence & reminder preview ───────────────────────────
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              if (s.suggestedRecurrence != EventRecurrence.once)
                _PreviewPill(
                  icon: Icons.repeat_rounded,
                  label: s.suggestedRecurrence.label,
                  accent: accent,
                ),
              if (s.suggestedReminderDays.isNotEmpty)
                _PreviewPill(
                  icon: Icons.notifications_none_rounded,
                  label: _reminderLabel(s.suggestedReminderDays),
                  accent: accent,
                ),
              if (s.suggestedDate != null)
                _PreviewPill(
                  icon: Icons.calendar_today_rounded,
                  label: DateFormat('MMM d').format(s.suggestedDate!),
                  accent: accent,
                ),
              if (s.suggestedChecklist.isNotEmpty)
                _PreviewPill(
                  icon: Icons.checklist_rounded,
                  label: '${s.suggestedChecklist.length} items',
                  accent: accent,
                ),
              if (s.requiresTravel)
                _PreviewPill(
                  icon: Icons.flight_takeoff_rounded,
                  label: 'Travel',
                  accent: accent,
                ),
              if (s.suggestedDuration != null)
                _PreviewPill(
                  icon: Icons.access_time_rounded,
                  label: '${s.suggestedDuration!.inMinutes}m',
                  accent: accent,
                ),
            ],
          ),
        ],
      ),
    );
  }

  static String _reminderLabel(List<int> days) {
    if (days.isEmpty) return 'No reminders';
    final List<String> parts = days.map((int d) {
      if (d == 0) return 'On day';
      return '${d}d before';
    }).toList();
    return parts.join(' · ');
  }

  Widget _buildDateTile(BuildContext context, ColorScheme scheme) {
    final bool isToday = DateHelpers.sameDay(_date, DateTime.now());
    final bool isTomorrow =
        DateHelpers.sameDay(_date, DateTime.now().add(const Duration(days: 1)));
    String label;
    if (isToday) {
      label = 'Today';
    } else if (isTomorrow) {
      label = 'Tomorrow';
    } else {
      label = DateFormat('EEEE, MMMM d, y').format(_date);
    }

    // Preview countdown
    final int daysLeft = DateHelpers.daysBetween(DateTime.now(), _date);
    final String preview = daysLeft > 0
        ? '$daysLeft day${daysLeft == 1 ? '' : 's'} from now'
        : daysLeft == 0
            ? 'Today!'
            : '${-daysLeft} day${-daysLeft == 1 ? '' : 's'} ago';

    return InkWell(
      onTap: _pickDate,
      borderRadius: BorderRadius.circular(28),
      child: _FormCard(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: <Widget>[
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    scheme.primary.withValues(alpha: 0.15),
                    scheme.primary.withValues(alpha: 0.05),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: scheme.primary.withValues(alpha: 0.1),
                  width: 1,
                ),
              ),
              // Repeats the date next to it, so it may stay small.
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.2,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Text(
                      '${_date.day}',
                      style: GoogleFonts.nunito(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: scheme.primary,
                        height: 1.1,
                      ),
                    ),
                    Text(
                      DateFormat('MMM').format(_date).toUpperCase(),
                      style: GoogleFonts.nunito(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: scheme.primary,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    label,
                    style: GoogleFonts.nunito(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    preview,
                    style: GoogleFonts.nunito(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface.withValues(alpha: 0.65),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.edit_calendar_rounded,
                size: 20,
                color: scheme.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCountUnitSection(BuildContext context, ColorScheme scheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const _SectionLabel(icon: Icons.timer_outlined, label: 'Count unit'),
        const SizedBox(height: 12),
        Row(
          children: EventCountUnit.values.map((EventCountUnit unit) {
            final bool selected = _countUnit == unit;
            final String name =
                unit.name[0].toUpperCase() + unit.name.substring(1);
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: GestureDetector(
                  onTap: () => setState(() => _countUnit = unit),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      color: selected ? scheme.primary : scheme.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: selected
                            ? scheme.primary
                            : scheme.outlineVariant.withValues(alpha: 0.4),
                        width: 1.5,
                      ),
                      boxShadow: selected
                          ? [
                              BoxShadow(
                                color: scheme.primary.withValues(alpha: 0.25),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              )
                            ]
                          : null,
                    ),
                    child: Text(
                      name,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.nunito(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: selected
                            ? scheme.onPrimary
                            : scheme.onSurface.withValues(alpha: 0.7),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(growable: false),
        ),
      ],
    );
  }

  Widget _buildRecurrenceSection(BuildContext context, ColorScheme scheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const _SectionLabel(icon: Icons.repeat_rounded, label: 'Repeat'),
        const SizedBox(height: 12),
        _FormCard(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: EventRecurrence.values.map((EventRecurrence r) {
              final bool selected = _recurrence == r;
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: GestureDetector(
                    onTap: () => setState(() {
                      _recurrence = r;
                      _chosen.add(_Choice.repeat);
                    }),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: selected
                            ? scheme.primary.withValues(alpha: 0.1)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: selected ? scheme.primary : Colors.transparent,
                          width: 1.5,
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            r.emoji,
                            style: TextStyle(
                              fontSize: 18,
                              fontFamily: 'sans-serif',
                              color: selected
                                  ? scheme.primary
                                  : scheme.onSurface.withValues(alpha: 0.6),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            r == EventRecurrence.once
                                ? 'Once'
                                : r == EventRecurrence.weekly
                                    ? 'Weekly'
                                    : r == EventRecurrence.monthly
                                        ? 'Monthly'
                                        : 'Yearly',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.nunito(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: selected
                                  ? scheme.primary
                                  : scheme.onSurface.withValues(alpha: 0.6),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }).toList(growable: false),
          ),
        ),
        if (_recurrence != EventRecurrence.once &&
            !_date.isAfter(DateTime.now())) ...<Widget>[
          const SizedBox(height: 12),
          SegmentedButton<bool>(
            segments: const <ButtonSegment<bool>>[
              ButtonSegment<bool>(value: false, label: Text('Until next')),
              ButtonSegment<bool>(value: true, label: Text('Since first')),
            ],
            selected: <bool>{_countUp},
            onSelectionChanged: (Set<bool> value) =>
                setState(() => _countUp = value.first),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Text(
              _countUp
                  ? 'Counts the time since the first date.'
                  : 'Counts down to the next date.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildRemindersSection(BuildContext context, ColorScheme scheme) {
    // Preset options; any custom values added by user also appear as chips.
    const List<int> presets = <int>[0, 1, 3, 7, 14, 30];
    final List<int> allChips = <int>{
      ...presets,
      ..._reminderDays.where((int d) => !presets.contains(d)),
    }.toList()
      ..sort();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const _SectionLabel(
            icon: Icons.notifications_outlined, label: 'Reminders'),
        const SizedBox(height: 12),
        _FormCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              // ── Reminder day chips ────────────────────────────────────
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: <Widget>[
                  ...allChips.map((int d) {
                    final bool sel = _reminderDays.contains(d);
                    return FilterChip(
                      label: Text(d == 0
                          ? 'On event day'
                          : '$d day${d > 1 ? 's' : ''} before'),
                      selected: sel,
                      onSelected: (bool v) => setState(() {
                        _chosen.add(_Choice.reminders);
                        if (v) {
                          _reminderDays.add(d);
                        } else {
                          _reminderDays.remove(d);
                        }
                      }),
                      selectedColor: scheme.primary.withValues(alpha: 0.15),
                      checkmarkColor: scheme.primary,
                      backgroundColor: scheme.surfaceContainerLow,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: sel
                              ? scheme.primary
                              : scheme.outlineVariant.withValues(alpha: 0.3),
                          width: 1.5,
                        ),
                      ),
                      labelStyle: GoogleFonts.nunito(
                        color: sel
                            ? scheme.primary
                            : scheme.onSurface.withValues(alpha: 0.8),
                        fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                        fontSize: 13,
                      ),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 4),
                    );
                  }),
                  // ── + Custom chip ────────────────────────────────────
                  ActionChip(
                    avatar: Icon(Icons.add_rounded,
                        size: 18, color: scheme.primary),
                    label: const Text('Custom'),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                    onPressed: () async {
                      final int? days = await _showCustomDayDialog(context);
                      if (days != null) {
                        setState(() {
                          _chosen.add(_Choice.reminders);
                          if (!_reminderDays.contains(days)) {
                            _reminderDays.add(days);
                          }
                        });
                      }
                    },
                    backgroundColor: scheme.surfaceContainerLow,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                          color: scheme.outlineVariant.withValues(alpha: 0.3),
                          width: 1.5),
                    ),
                    labelStyle: GoogleFonts.nunito(
                        color: scheme.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 13),
                  ),
                ],
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Divider(height: 1, thickness: 1),
              ),
              // ── Live notification toggle ──────────────────────────────
              Row(
                children: <Widget>[
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Colors.amber, Color(0xFFFFC107)],
                      ),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.amber.withValues(alpha: 0.3),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Icon(Icons.show_chart_rounded,
                        color: Colors.white, size: 24),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text('Live Progress',
                            style: GoogleFonts.nunito(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: scheme.onSurface,
                            )),
                        Text(
                          'Keep the date and progress in your notifications',
                          style: GoogleFonts.nunito(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface.withValues(alpha: 0.65),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch.adaptive(
                    value: _liveNotification,
                    onChanged: (bool v) =>
                        setState(() => _liveNotification = v),
                    activeThumbColor: scheme.primary,
                  ),
                ],
              ),
            ],
          ),
        ),
        if (_notificationPermissionChecked &&
            !_hasNotificationPermission) ...<Widget>[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: scheme.errorContainer.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  Icons.notifications_off_rounded,
                  size: 16,
                  color: scheme.onErrorContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Notifications are off. We will ask again when you save with reminders.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onErrorContainer,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  /// Shows a dialog asking the user for a custom number of days before the event.
  Future<int?> _showCustomDayDialog(BuildContext context) => showDialog<int>(
      context: context, builder: (_) => const _CustomDayDialog());

  Widget _buildNotesField(BuildContext context, ColorScheme scheme) {
    return _FormCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: TextField(
        controller: _notesController,
        textCapitalization: TextCapitalization.sentences,
        minLines: 2,
        maxLines: 5,
        style: GoogleFonts.nunito(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
        ),
        decoration: InputDecoration(
          hintText: 'Add notes (optional)…',
          hintStyle: GoogleFonts.nunito(
            fontWeight: FontWeight.w600,
            color: scheme.onSurface.withValues(alpha: 0.65),
          ),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          filled: false,
          prefixIcon: Padding(
            padding: const EdgeInsets.only(bottom: 40),
            child: Icon(Icons.notes_rounded,
                size: 22, color: scheme.primary.withValues(alpha: 0.6)),
          ),
          alignLabelWithHint: true,
        ),
      ),
    );
  }

  Widget _buildChecklistSection(BuildContext context, ColorScheme scheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionLabel(
            icon: Icons.checklist_rounded, label: 'Preparation Checklist'),
        const SizedBox(height: 12),
        _FormCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              if (_checklist.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'No tasks added yet.',
                    style: GoogleFonts.nunito(
                      fontSize: 14,
                      color: scheme.onSurface.withValues(alpha: 0.65),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                )
              else
                ..._checklist.asMap().entries.map((entry) {
                  final int index = entry.key;
                  final String item = entry.value;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Checkbox(
                          value: _checklistDone.contains(item),
                          semanticLabel: item,
                          onChanged: (bool? done) => setState(() {
                            if (done ?? false) {
                              _checklistDone.add(item);
                            } else {
                              _checklistDone.remove(item);
                            }
                          }),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            item,
                            style: GoogleFonts.nunito(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.remove_circle_outline_rounded,
                              size: 20),
                          tooltip: 'Remove',
                          onPressed: () => setState(() {
                            _checklist.removeAt(index);
                            _checklistDone.remove(item);
                          }),
                          color: scheme.error.withValues(alpha: 0.7),
                        ),
                      ],
                    ),
                  );
                }),
              if (_offeredItems
                  .any((String item) => !_checklist.contains(item)))
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () => setState(() => _checklist = <String>{
                          ..._checklist,
                          ..._offeredItems,
                        }.toList()),
                    icon: const Icon(Icons.playlist_add_rounded),
                    label: Text('Add ${_offeredItems.join(', ')}'),
                  ),
                ),
              const Divider(height: 24),
              _AddChecklistItemField(
                  controller: _taskController, onAdd: _addTask),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAdvancedSection(BuildContext context, ColorScheme scheme) {
    return Column(
      children: <Widget>[
        // Expand/collapse button
        InkWell(
          onTap: () => setState(() => _advancedOpen = !_advancedOpen),
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.4),
                  width: 1.5),
            ),
            child: Row(
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child:
                      Icon(Icons.tune_rounded, size: 18, color: scheme.primary),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    'Advanced options',
                    style: GoogleFonts.nunito(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: scheme.primary,
                    ),
                  ),
                ),
                Icon(
                  _advancedOpen
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  color: scheme.primary,
                ),
              ],
            ),
          ),
        ),
        // Advanced fields
        AnimatedSize(
          duration: const Duration(milliseconds: 280),
          alignment: Alignment.topCenter,
          child: _advancedOpen
              ? Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: _buildAdvancedContent(context, scheme),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }

  Widget _buildAdvancedContent(BuildContext context, ColorScheme scheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // Smart Metadata (Mood, Travel, Duration)
        const _SectionLabel(
            icon: Icons.auto_awesome_rounded, label: 'Smart Metadata'),
        const SizedBox(height: 12),
        _FormCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              // Mood
              Row(
                children: [
                  Icon(Icons.mood_rounded,
                      size: 20, color: scheme.primary.withValues(alpha: 0.6)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('Predicted Mood',
                        style: GoogleFonts.nunito(fontWeight: FontWeight.w700)),
                  ),
                  // Shrinks where large text would leave no room for it.
                  ConstrainedBox(
                    constraints: BoxConstraints(
                        maxWidth: MediaQuery.sizeOf(context).width * 0.4),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: DropdownButton<String>(
                        value: _mood,
                        hint: const Text('None'),
                        underline: const SizedBox(),
                        items:
                            ['High Energy', 'Low Energy'].map((String value) {
                          return DropdownMenuItem<String>(
                            value: value,
                            child: Text(value,
                                style: GoogleFonts.nunito(
                                    fontWeight: FontWeight.w700)),
                          );
                        }).toList(),
                        onChanged: (v) => setState(() {
                          _mood = v;
                          _chosen.add(_Choice.mood);
                        }),
                      ),
                    ),
                  ),
                  if (_mood != null)
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 16),
                      onPressed: () => setState(() {
                        _mood = null;
                        _chosen.add(_Choice.mood);
                      }),
                    ),
                ],
              ),
              const Divider(height: 24),
              // Travel
              Row(
                children: [
                  Icon(Icons.commute_rounded,
                      size: 20, color: scheme.primary.withValues(alpha: 0.6)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Requires Travel',
                            style: GoogleFonts.nunito(
                                fontWeight: FontWeight.w700)),
                        Text('Adds buffer time for transit',
                            style: GoogleFonts.nunito(
                                fontSize: 12,
                                color:
                                    scheme.onSurface.withValues(alpha: 0.65))),
                      ],
                    ),
                  ),
                  Switch.adaptive(
                    value: _requiresTravel,
                    onChanged: (v) => setState(() => _requiresTravel = v),
                    activeThumbColor: scheme.primary,
                  ),
                ],
              ),
              const Divider(height: 24),
              // Duration
              Row(
                children: [
                  Icon(Icons.timer_rounded,
                      size: 20, color: scheme.primary.withValues(alpha: 0.6)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('Est. Duration',
                        style: GoogleFonts.nunito(fontWeight: FontWeight.w700)),
                  ),
                  TextButton(
                    onPressed: () async {
                      final time = await showTimePicker(
                        context: context,
                        initialTime: TimeOfDay(
                          hour: _duration?.inHours ?? 1,
                          minute: (_duration?.inMinutes ?? 0) % 60,
                        ),
                        helpText: 'Select Duration',
                      );
                      if (time != null) {
                        setState(() {
                          _chosen.add(_Choice.duration);
                          _duration =
                              Duration(hours: time.hour, minutes: time.minute);
                        });
                      }
                    },
                    child: Text(
                      _duration == null
                          ? 'Set duration'
                          : '${_duration!.inHours}h ${_duration!.inMinutes % 60}m',
                      style: GoogleFonts.nunito(fontWeight: FontWeight.w800),
                    ),
                  ),
                  if (_duration != null)
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 16),
                      onPressed: () => setState(() {
                        _duration = null;
                        _chosen.add(_Choice.duration);
                      }),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        // Category
        const _SectionLabel(
            icon: Icons.label_outline_rounded, label: 'Category'),
        const SizedBox(height: 12),
        _FormCard(
          padding: const EdgeInsets.all(16),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            children: AppConstants.predefinedCategories.map((String c) {
              final bool selected = _category == c;
              return ChoiceChip(
                label: Text(c),
                selected: selected,
                onSelected: (_) {
                  setState(() {
                    _category = c;
                    _userHasCustomised = true;
                    _pendingSuggestion = null;
                    // Apply emoji defaults from the emoji bank for this category
                    _emoji = _categoryDefaultEmoji(c);
                  });
                },
                selectedColor: scheme.primary,
                backgroundColor: scheme.surfaceContainerLow,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: selected
                        ? scheme.primary
                        : scheme.outlineVariant.withValues(alpha: 0.3),
                    width: 1.5,
                  ),
                ),
                labelStyle: GoogleFonts.nunito(
                  color: selected
                      ? Colors.white
                      : scheme.onSurface.withValues(alpha: 0.8),
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  fontSize: 13,
                ),
              );
            }).toList(growable: false),
          ),
        ),
        const SizedBox(height: 24),
        // Emoji
        const _SectionLabel(
            icon: Icons.emoji_emotions_outlined, label: 'Emoji'),
        const SizedBox(height: 12),
        _FormCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: <Widget>[
              // Emoji quick-picker row
              SizedBox(
                height: 56,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _emojiRow.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (BuildContext ctx, int i) {
                    final String e = _emojiRow[i];
                    final bool selected = _emoji == e;
                    return GestureDetector(
                      onTap: () => setState(() {
                        _chosen.add(_Choice.emoji);
                        _emoji = e;
                      }),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: selected
                              ? Color(_color).withValues(alpha: 0.15)
                              : scheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: selected
                                ? Color(_color)
                                : scheme.outlineVariant.withValues(alpha: 0.3),
                            width: 2,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            e,
                            // Its box has a fixed size.
                            textScaler: TextScaler.noScaling,
                            style: TextStyle(
                              fontSize: 26,
                              fontFamily: 'sans-serif',
                              color: selected
                                  ? (ThemeData.estimateBrightnessForColor(
                                              Color(_color)) ==
                                          Brightness.dark
                                      ? Colors.white
                                      : Colors.black87)
                                  : scheme.onSurface.withValues(alpha: 0.7),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        // Colour
        const _SectionLabel(icon: Icons.palette_outlined, label: 'Colour'),
        const SizedBox(height: 12),
        _FormCard(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Row(
            children: <Widget>[
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Color(_color),
                      Color(_color).withValues(alpha: 0.7),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  shape: BoxShape.circle,
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                        color: Color(_color).withValues(alpha: 0.3),
                        blurRadius: 12,
                        offset: const Offset(0, 4)),
                  ],
                  border: Border.all(color: Colors.white, width: 2),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  'Event Colour',
                  style: GoogleFonts.nunito(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              FilledButton.tonal(
                onPressed: _pickColor,
                style: FilledButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
                ),
                child: Text(
                  'Change',
                  style: GoogleFonts.nunito(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── Actions ──────────────────────────────────────────────────────────────

  Future<void> _pickDate() async {
    // An imported event may lie outside these.
    final DateTime first = DateTime(1900);
    final DateTime last = DateTime(2100);
    final DateTime? value = await showDatePicker(
      context: context,
      firstDate: _date.isBefore(first) ? _date : first,
      lastDate: _date.isAfter(last) ? _date : last,
      initialDate: _date,
    );
    if (value != null) setState(() => _date = value);
  }

  Future<void> _pickColor() async {
    final Color picked = await showColorPickerDialog(context, Color(_color));
    // The old one if the dialog was cancelled.
    if (!mounted || picked.toARGB32() == _color) return;
    setState(() {
      _chosen.add(_Choice.color);
      _color = picked.toARGB32();
    });
  }

  /// Everything the user can change, to tell whether there is something to lose.
  String _contents() => <Object?>[
        _titleController.text.trim(),
        _notesController.text.trim(),
        _date,
        _category,
        _color,
        _emoji,
        (_reminderDays.toList()..sort()),
        _countUnit,
        _recurrence,
        _countUp,
        _liveNotification,
        _mood,
        _checklist,
        _taskController.text.trim(),
        (_checklistDone.toList()..sort()),
        _requiresTravel,
        _duration,
      ].join('|');
  late final String _contentsAtStart;
  bool _saving = false;

  void _addTask() {
    final String task = _taskController.text.trim();
    if (task.isEmpty) return;
    _taskController.clear();
    // Items are told apart by their text.
    if (_checklist.contains(task)) return;
    setState(() => _checklist.add(task));
  }

  Future<void> _close() async {
    // It closes by itself, and it is too late to discard anything.
    if (_saving) return;
    if (_contents() != _contentsAtStart) {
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
    final String title = _titleController.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter an event name.')),
      );
      return;
    }

    // A second tap would create the event twice.
    if (_saving) return;
    _saving = true;
    _addTask();
    try {
      await _store(title);
    } catch (e) {
      debugPrint('Saving the event failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Could not save the event. Please try again.')));
      }
      return;
    } finally {
      _saving = false;
    }
    if (!mounted) return;
    if (widget.existing == null) {
      final int days = DateHelpers.daysBetween(DateTime.now(), _date);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(days > 0
            ? '$title added, ${DateHelpers.plural(days, 'day')} to go'
            : '$title added'),
      ));
    }
    // A dialog may have been opened over the form meanwhile.
    final ModalRoute<Object?>? form = ModalRoute.of(context);
    Navigator.of(context)
      ..popUntil((Route<dynamic> route) => route == form)
      ..pop();
  }

  Future<void> _store(String title) async {
    final notifier = ref.read(eventsProvider.notifier);
    if (widget.existing == null) {
      await _requestNotificationsIfNeeded();
      await notifier.addEvent(
        title: title,
        date: _date,
        category: _category,
        color: _color,
        emoji: _emoji,
        notes: _notesController.text.trim(),
        reminderDays: _reminderDays,
        countUnit: _countUnit,
        recurrence: _recurrence,
        countUp: _countUp,
        liveNotification: _liveNotification,
        mood: _mood,
        checklist: _checklist,
        checklistDone: _checklist.where(_checklistDone.contains).toList(),
        requiresTravel: _requiresTravel,
        visualTheme: _visualTheme,
        duration: _duration,
      );
    } else {
      final EventModel before = widget.existing!;
      final bool wantsMore = (_liveNotification && !before.liveNotification) ||
          _reminderDays.any((int day) => !before.reminderDays.contains(day));
      if (wantsMore) await _requestNotificationsIfNeeded();
      await notifier.saveEdits(
        before,
        before.copyWith(
          title: title,
          date: _date,
          category: _category,
          color: _color,
          emoji: _emoji,
          notes: _notesController.text.trim(),
          reminderDays: _reminderDays,
          countUnit: _countUnit,
          recurrence: _recurrence,
          liveNotification: _liveNotification,
          mode: EventModel.modeFor(_date, _recurrence, countUp: _countUp),
          mood: () => _mood,
          checklist: _checklist,
          checklistDone: _checklist.where(_checklistDone.contains).toList(),
          requiresTravel: _requiresTravel,
          visualTheme: () => _visualTheme,
          duration: () => _duration,
        ),
      );
    }
  }

  Future<void> _refreshNotificationPermissionState() async {
    final NotificationService notificationService =
        ref.read(notificationServiceProvider);
    final bool granted = await notificationService.hasNotificationPermission();
    if (!mounted) {
      return;
    }
    setState(() {
      _notificationPermissionChecked = true;
      _hasNotificationPermission = granted;
    });
  }

  Future<void> _requestNotificationsIfNeeded() async {
    if (_reminderDays.isEmpty && !_liveNotification) {
      await _refreshNotificationPermissionState();
      return;
    }

    final NotificationService notificationService =
        ref.read(notificationServiceProvider);
    if (await notificationService.hasNotificationPermission()) {
      await _refreshNotificationPermissionState();
      return;
    }

    // Saving is no reason to leave the app for the settings of the phone.
    final bool granted =
        await notificationService.requestPermissions(openSettings: false);
    if (mounted) {
      setState(() {
        _notificationPermissionChecked = true;
        _hasNotificationPermission = granted;
      });
    }
    if (!mounted || granted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
          content: Text(
              'Notifications are still disabled. You can enable them in Alerts later.')),
    );
  }

  /// Returns a sensible default emoji for [category] without needing the
  /// emoji bank import in this file.
  static String _categoryDefaultEmoji(String category) {
    const Map<String, String> defaults = <String, String>{
      'Birthday': '🎂',
      'Anniversary': '💑',
      'Travel': '✈️',
      'Health': '🩺',
      'Fitness': '💪',
      'Work': '💼',
      'Finance': '💰',
      'Education': '🎓',
      'Personal': '⭐',
      'Milestone': '🏆',
      'Habit': '🔄',
      'Home': '🏠',
      'Vehicle': '🚗',
      'Pet': '🐾',
      'Food': '🍽️',
      'Other': '🗓️',
    };
    return defaults[category] ?? '🗓️';
  }
}

// ── Helpers ──────────────────────────────────────────────────────────────────

/// What a suggestion can fill in and the user can also set.
enum _Choice { emoji, color, repeat, reminders, mood, duration }

class _CustomDayDialog extends StatefulWidget {
  const _CustomDayDialog();

  @override
  State<_CustomDayDialog> createState() => _CustomDayDialogState();
}

class _CustomDayDialogState extends State<_CustomDayDialog> {
  /// NotificationService does not schedule reminders that are further ahead.
  static const int _maxDays = 366;

  final TextEditingController _days = TextEditingController();
  String? _error;

  void _add() {
    final int? days = int.tryParse(_days.text.trim());
    if (days == null || days < 1 || days > _maxDays) {
      setState(() => _error = 'Enter a number from 1 to $_maxDays.');
      return;
    }
    Navigator.of(context).pop(days);
  }

  @override
  void dispose() {
    _days.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Custom reminder'),
      content: TextField(
        controller: _days,
        keyboardType: TextInputType.number,
        autofocus: true,
        decoration: InputDecoration(
          hintText: 'e.g. 10',
          suffixText: 'days before',
          errorText: _error,
          errorMaxLines: 3,
          border: const OutlineInputBorder(),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _add,
          child: const Text('Add'),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 16, color: scheme.primary.withValues(alpha: 0.7)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label.toUpperCase(),
              style: GoogleFonts.nunito(
                fontSize: 12,
                fontWeight: FontWeight.w900,
                color: scheme.primary.withValues(alpha: 0.7),
                letterSpacing: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FormCard extends ConsumerWidget {
  const _FormCard({required this.child, this.padding});
  final Widget child;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isStressed = ref.watch(userContextProvider
        .select((UserContext c) => c.stressLevel == UserStressLevel.high));

    return LiquidGlassContainer(
      opacity: isStressed ? 0.12 : 0.08,
      child: Padding(
        padding: padding ?? const EdgeInsets.all(20),
        child: child,
      ),
    );
  }
}

// ── Banner helper widgets ─────────────────────────────────────────────────────

class _AddChecklistItemField extends StatelessWidget {
  const _AddChecklistItemField({required this.controller, required this.onAdd});
  final TextEditingController controller;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            style:
                GoogleFonts.nunito(fontSize: 14, fontWeight: FontWeight.w700),
            decoration: InputDecoration(
              hintText: 'Add a task...',
              hintStyle: GoogleFonts.nunito(
                  color: scheme.onSurface.withValues(alpha: 0.65)),
              isDense: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                    color: scheme.outlineVariant.withValues(alpha: 0.5)),
              ),
            ),
            onSubmitted: (_) => onAdd(),
          ),
        ),
        const SizedBox(width: 8),
        IconButton.filledTonal(
          onPressed: onAdd,
          icon: const Icon(Icons.add_rounded),
          style: IconButton.styleFrom(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
      ],
    );
  }
}

class _EmojiChip extends StatelessWidget {
  const _EmojiChip({
    required this.emoji,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final String emoji;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.2)
              : accent.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? accent : accent.withValues(alpha: 0.2),
            width: selected ? 2 : 1,
          ),
        ),
        child: Center(
          child: Text(
            emoji,
            // Its box has a fixed size.
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              fontSize: 20,
              fontFamily: 'sans-serif',
              color: selected
                  ? (ThemeData.estimateBrightnessForColor(accent) ==
                          Brightness.dark
                      ? Colors.white
                      : Colors.black87)
                  : (Theme.of(context).brightness == Brightness.dark
                      ? Colors.white70
                      : Colors.black54),
            ),
          ),
        ),
      ),
    );
  }
}

class _BannerHint extends StatelessWidget {
  const _BannerHint({
    required this.icon,
    required this.label,
    required this.accent,
  });

  final IconData icon;
  final String label;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(icon, size: 12, color: accent.withValues(alpha: 0.6)),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            style: GoogleFonts.nunito(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: accent.withValues(alpha: 0.6),
            ),
          ),
        ),
      ],
    );
  }
}

class _PreviewPill extends StatelessWidget {
  const _PreviewPill({
    required this.icon,
    required this.label,
    required this.accent,
  });

  final IconData icon;
  final String label;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: accent.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 12, color: accent.withValues(alpha: 0.8)),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: GoogleFonts.nunito(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: accent.withValues(alpha: 0.85),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
