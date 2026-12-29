import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../folders/models/folder.dart';
import '../../folders/providers/folders_provider.dart';
import '../look_views.dart';
import 'folder_parts.dart';
import 'look_parts.dart';

/// The folders, to drag into another order.
class FolderOrderPage extends ConsumerStatefulWidget {
  const FolderOrderPage({super.key});

  @override
  ConsumerState<FolderOrderPage> createState() => _FolderOrderPageState();
}

class _FolderOrderPageState extends ConsumerState<FolderOrderPage> {
  /// Shown until the new order is saved, so that no row jumps back meanwhile.
  List<Folder>? _moved;

  Future<void> _move(List<Folder> folders, int from, int to) async {
    final List<Folder> moved = folders.toList();
    moved.insert(to, moved.removeAt(from));
    setState(() => _moved = moved);
    await ref
        .read(foldersProvider.notifier)
        .reorderFolders(<String>[for (final Folder f in moved) f.id]);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(foldersProvider, (_, __) => setState(() => _moved = null));
    final LookStyle style = LookStyle.of(context);
    final List<Folder> folders = _moved ?? ref.watch(foldersProvider);
    return Scaffold(
      appBar: const LookBar(title: 'Folder order'),
      body: ReorderableListView.builder(
        padding:
            EdgeInsets.only(bottom: 16 + MediaQuery.paddingOf(context).bottom),
        // Each row has its own, which can be seen.
        buildDefaultDragHandles: false,
        onReorderItem: (int from, int to) => _move(folders, from, to),
        itemCount: folders.length,
        itemBuilder: (_, int i) => Material(
          key: ValueKey<String>(folders[i].id),
          color: style.ground,
          child: SafeArea(
            top: false,
            bottom: false,
            child: Padding(
              padding: EdgeInsets.only(left: style.sideSpace ?? 18, right: 6),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 60),
                child: Row(
                  spacing: 12,
                  children: <Widget>[
                    FolderPicture(folders[i]),
                    Expanded(
                      child: Text(
                        folders[i].name,
                        style: style.body(
                            textStyle: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: style.ink)),
                      ),
                    ),
                    ReorderableDragStartListener(
                      index: i,
                      child: SizedBox.square(
                        dimension: 48,
                        child:
                            Icon(Icons.drag_handle_rounded, color: style.dim),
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
}
