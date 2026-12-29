import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants.dart';
import '../../../shared/utils/date_helpers.dart';
import '../../events/models/event_model.dart';
import '../../events/providers/filtered_events_provider.dart';
import '../../events/utils/event_emoji_bank.dart';
import '../../folders/folder_index.dart';
import '../../folders/models/folder.dart';
import '../../folders/providers/folders_provider.dart';
import '../look.dart';
import '../look_board.dart';
import '../look_views.dart';
import 'event_form_page.dart';
import 'event_page.dart';
import 'folder_texts.dart';
import 'look_fields.dart';
import 'look_parts.dart';

/// Makes a folder, or edits [existing]. Gives a new one back.
class FolderFormPage extends ConsumerStatefulWidget {
  const FolderFormPage({super.key, this.existing, this.kind});

  final Folder? existing;

  /// What a new one is for, if that is known already.
  final FolderKind? kind;

  @override
  ConsumerState<FolderFormPage> createState() => _FolderFormPageState();
}

class _FolderFormPageState extends ConsumerState<FolderFormPage> {
  final ScrollController _scroll = ScrollController();
  final GlobalKey _nameKey = GlobalKey();
  late final TextEditingController _name = TextEditingController();
  late FolderKind _kind =
      widget.existing?.kind ?? widget.kind ?? FolderKind.own;
  late String _emoji;
  late int _color;
  late List<String> _categories;
  bool _hidesNames = false;

  /// What the user picked is not replaced by another kind.
  final Set<String> _touched = <String>{};
  bool _showsAllCategories = false;
  bool _saving = false;
  String? _error;

  /// The form as it was opened, for telling whether something was changed.
  late final String _untouched;

  String get _contents =>
      <Object>[_name.text.trim(), _emoji, _color, _categories, _hidesNames]
          .join('\n');

  @override
  void initState() {
    super.initState();
    if (widget.existing case final Folder folder) {
      _name.text = folder.name;
      _emoji = folder.emoji;
      _color = folder.color;
      _categories = folder.categories;
      _hidesNames = folder.hideNames;
    } else {
      _suggest();
    }
    _untouched = _contents;
  }

  @override
  void dispose() {
    _scroll.dispose();
    _name.dispose();
    super.dispose();
  }

  /// Fills in what fits [_kind].
  void _suggest() {
    final FolderIndex index = ref.read(folderIndexProvider);
    if (!_touched.contains('name')) {
      _name.text = _kind == FolderKind.own ? '' : _kind.title;
    }
    if (!_touched.contains('emoji')) _emoji = _kind.emoji;
    if (!_touched.contains('color')) _color = nearestLookColor(_kind.color);
    if (!_touched.contains('categories')) {
      _categories = <String>[
        for (final String category in _kind.categories)
          if (index.collectorOf(category) == null) category,
      ];
    }
  }

  /// The other folder that has [category] already.
  Folder? _owner(FolderIndex index, String category) {
    final Folder? collector = index.collectorOf(category);
    return collector?.id == widget.existing?.id ? null : collector;
  }

  void _toggleCategory(String category) => setState(() {
        _touched.add('categories');
        _categories = _categories.contains(category)
            ? <String>[
                for (final String other in _categories)
                  if (other != category) other,
              ]
            : <String>[..._categories, category];
      });

  Future<void> _close() async {
    if (_saving) return;
    if (_contents != _untouched &&
        !await confirmDiscard(
            context,
            widget.existing == null
                ? 'Discard this folder?'
                : 'Discard your changes?')) {
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _save() async {
    if (_saving) return;
    final String name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Give it a name first, like "Dog".');
      await showField(_scroll, _nameKey);
      return;
    }
    setState(() => _saving = true);
    final FoldersNotifier folders = ref.read(foldersProvider.notifier);
    final Folder? existing = widget.existing;
    Folder? made;
    try {
      if (existing == null) {
        made = await folders.createFolder(
            kind: _kind,
            name: name,
            emoji: _emoji,
            color: _color,
            categories: _categories,
            hideNames: _hidesNames);
      } else {
        // Only what was changed: a sync may have brought the rest meanwhile.
        final bool isSaved = await folders.editFolder(
          existing.id,
          name: name == existing.name ? null : name,
          emoji: _emoji == existing.emoji ? null : _emoji,
          color: _color == existing.color ? null : _color,
          categories: _touched.contains('categories') ? _categories : null,
          hideNames: _hidesNames == existing.hideNames ? null : _hidesNames,
        );
        if (!isSaved) {
          if (!mounted) return;
          setState(() => _saving = false);
          sayNotSaved(context, 'folder', isGone: !folders.has(existing.id));
          return;
        }
      }
    } catch (e) {
      debugPrint('Saving the folder failed: $e');
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Could not save the folder. Please try again.')));
      }
      return;
    }
    if (mounted) Navigator.of(context).pop(made);
  }

  @override
  Widget build(BuildContext context) {
    final LookViews views = ref.watch(lookViewsProvider);
    final Color color = views.pageColor(context, LookPage.folder);
    final DateTime now = DateTime.now();
    final bool isNew = widget.existing == null;
    final Folder draft = Folder(
      id: widget.existing?.id ?? '',
      name: _name.text,
      emoji: _emoji,
      color: _color,
      kindName: _kind.name,
      createdAt: now,
      updatedAt: now,
    );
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
                  views.folderFormHeader(
                    context,
                    draft,
                    title: isNew ? 'New folder' : 'Edit folder',
                    close: IconButton(
                      tooltip: 'Close',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: _close,
                    ),
                  ),
                  for (final Widget part in <Widget>[
                    if (isNew)
                      LookSection(title: 'What is it for?', child: _kinds()),
                    LookSection(title: 'Name', child: _nameField()),
                    LookSection(
                        title: 'What goes in by itself', child: _collected()),
                    LookSection(
                      title: 'Notifications',
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Hide the names of reminders'),
                        subtitle: Text(
                            'They then say "A reminder from ${_name.text.trim().isEmpty ? 'the folder' : _name.text.trim()}"'),
                        value: _hidesNames,
                        onChanged: (bool on) =>
                            setState(() => _hidesNames = on),
                      ),
                    ),
                    LookSection(
                      title: 'Look',
                      isLast: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          EmojiField(
                            emoji: _emoji,
                            fitting: _fittingEmojis,
                            onPicked: (String emoji) => setState(() {
                              _touched.add('emoji');
                              _emoji = emoji;
                            }),
                          ),
                          const SizedBox(height: 14),
                          const Text('Colour'),
                          const SizedBox(height: 6),
                          ColorField(
                            color: _color,
                            onPicked: (int color) => setState(() {
                              _touched.add('color');
                              _color = color;
                            }),
                          ),
                        ],
                      ),
                    ),
                  ])
                    // Beside the camera when the phone is turned. The header
                    // draws up to the edge.
                    SafeArea(top: false, bottom: false, child: part),
                ],
              ),
            ),
          ),
          bottomNavigationBar: LookBottomBar(
            child: FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(isNew ? 'Save folder' : 'Save'),
            ),
          ),
        ),
      ),
    );
  }

  /// Those of its first category, or some for keeping things together.
  List<String> get _fittingEmojis => <String>{
        _kind.emoji,
        ...EventEmojiBank.alternatives(
            _categories.firstOrNull ?? _kind.categories.firstOrNull ?? 'Other'),
      }.take(6).toList();

  Widget _kinds() => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: <Widget>[
          for (final FolderKind kind in FolderKind.values)
            LookChoice(
              emoji: kind == FolderKind.own ? null : kind.emoji,
              label:
                  kind == FolderKind.own ? 'Something else' : kind.title,
              selected: kind == _kind,
              onTap: () => setState(() {
                _kind = kind;
                _error = null;
                _suggest();
              }),
            ),
        ],
      );

  Widget _nameField() => TextField(
        key: _nameKey,
        controller: _name,
        autofocus: widget.existing == null && widget.kind == null,
        textCapitalization: TextCapitalization.sentences,
        onChanged: (String text) => setState(() {
          _error = null;
          // Emptied, it follows the kind again.
          text.trim().isEmpty ? _touched.remove('name') : _touched.add('name');
        }),
        decoration: InputDecoration(
          hintText: 'For example: Dog',
          errorText: _error,
          errorMaxLines: 3,
        ),
      );

  /// The categories to choose from, and what choosing them does.
  Widget _collected() {
    final FolderIndex index = ref.watch(folderIndexProvider);
    final List<String> used = ref.watch(usedCategoriesProvider);
    final List<String> all = <String>{
      ...AppConstants.predefinedCategories,
      ...used,
      ..._categories,
    }.toList();
    final Set<String> usual = <String>{
      ..._kind.categories,
      ...used,
      ..._categories,
      ...?widget.existing?.categories,
    };
    final List<String> shown =
        _showsAllCategories ? all : all.where(usual.contains).toList();
    final List<String> free = <String>[
      for (final String category in shown)
        if (_owner(index, category) == null) category,
    ];
    final List<(String, Folder)> taken = <(String, Folder)>[
      for (final String category in shown)
        if (_owner(index, category) case final Folder owner) (category, owner),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(_explained(index)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (final String category in free)
              LookChoice(
                label: category,
                selected: _categories.contains(category),
                onTap: () => _toggleCategory(category),
              ),
            for (final (String category, _) in taken)
              LookChoice(label: category, selected: false, onTap: null),
            if (shown.length < all.length)
              LookChoice(
                label: 'More',
                selected: false,
                onTap: () => setState(() => _showsAllCategories = true),
              ),
          ],
        ),
        if (taken.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          Text(
            'Already in another folder: ${joined(<String>[
                  for (final (String category, Folder owner) in taken)
                    '$category (${owner.name})',
                ])}.',
            style: TextStyle(color: LookStyle.of(context).dim),
          ),
        ],
      ],
    );
  }

  /// Which events the chosen categories put into the folder.
  String _explained(FolderIndex index) {
    final List<String> categories = <String>[
      for (final String category in _categories)
        if (_owner(index, category) == null) category,
    ];
    final List<EventModel> events = <EventModel>[
      for (final DatedEvent item in ref.watch(datedEventsProvider)) item.event,
    ];
    final List<EventModel> collected = events
        .where((EventModel e) =>
            e.folderId == null && categories.contains(e.category))
        .toList();
    // Those of a folder of this kind that was deleted: they still name it.
    final bool isBack = widget.existing == null &&
        _kind != FolderKind.own &&
        ref
            .watch(foldersProvider)
            .every((Folder folder) => folder.id != _kind.firstId);
    final List<EventModel> back = !isBack
        ? const <EventModel>[]
        : events.where((EventModel e) => e.folderId == _kind.firstId).toList();
    return <String>[
      if (categories.isEmpty)
        'Choose a category, and all its events are in this folder, new '
            'ones too.'
      else
        '${categoryEvents(categories)} go in by themselves, new ones too. '
            '${collected.isEmpty ? 'There are none yet.' : 'Now: '
                '${DateHelpers.plural(collected.length, 'event')}, '
                '${someNames(collected)}.'}',
      if (back.isNotEmpty)
        'Back in from your last folder of this kind: ${someNames(back)}.',
    ].join('\n');
  }
}
