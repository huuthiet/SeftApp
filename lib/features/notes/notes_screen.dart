import 'dart:async';

import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/responsive.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../core/utils/text.dart';
import '../../core/widgets/action_feedback.dart';
import '../../core/widgets/primitives.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/repositories/note_repository.dart';
import '../../data/repositories/task_repository.dart';

/// Notes list: pinned first, search, swipe to delete (undo).
class NotesScreen extends ConsumerStatefulWidget {
  const NotesScreen({super.key});

  @override
  ConsumerState<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends ConsumerState<NotesScreen> {
  String _query = '';
  String? _tag;

  /// Swiped-away rows, hidden until the DB stream catches up.
  final Set<int> _hidden = {};

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final all = (ref.watch(notesProvider).value ?? const <Note>[]).where((n) => !_hidden.contains(n.id)).toList();
    final q = foldVi(_query.trim());
    final tags = {for (final n in all) ...n.tags}.toList()..sort();
    final notes = all.where((n) => q.isEmpty || foldVi(n.body).contains(q)).where((n) => _tag == null || n.tags.contains(_tag)).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Ghi chú')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/note/new'),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Ghi chú mới'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        children: [
          if (all.isNotEmpty) ...[
            TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                fillColor: c.surface,
                hintText: 'Tìm trong ghi chú',
                prefixIcon: Icon(Icons.search_rounded, color: c.textMuted),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (tags.isNotEmpty) ...[
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in tags)
                  ChoicePill(
                    label: '#$t',
                    selected: _tag == t,
                    onTap: () => setState(() => _tag = _tag == t ? null : t),
                  ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          if (notes.isEmpty)
            all.isEmpty
                ? const EmptyState(
                    icon: Icons.menu_book_outlined,
                    title: 'Chưa có ghi chú nào',
                    message: 'Gõ "note: …" trong Thêm nhanh, hoặc bấm "Ghi chú mới".',
                  )
                : EmptyState(icon: Icons.search_off_rounded, title: 'Không có ghi chú khớp "$_query"', compact: true),
          for (final n in notes) ...[
            Dismissible(
              key: ValueKey('note-${n.id}'),
              direction: DismissDirection.endToStart,
              confirmDismiss: (_) => NoteActions.confirmDelete(context, n.title),
              background: Container(
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                decoration: BoxDecoration(color: c.dangerSoft, borderRadius: BorderRadius.circular(AppRadius.md)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.delete_outline_rounded, color: c.danger),
                    const SizedBox(width: 6),
                    Text('Xoá', style: AppText.label.copyWith(color: c.danger)),
                  ],
                ),
              ),
              onDismissed: (_) async {
                setState(() => _hidden.add(n.id));
                await NoteActions.delete(
                  context,
                  ref.read(noteRepositoryProvider),
                  n.id,
                  onRestored: () => mounted ? setState(() => _hidden.remove(n.id)) : null,
                );
              },
              child: _NoteCard(note: n, onTap: () => context.push('/note/${n.id}')),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

class _NoteCard extends StatelessWidget {
  const _NoteCard({required this.note, required this.onTap});
  final Note note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  note.title.isEmpty ? '(Trống)' : note.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.bodyMedium.copyWith(color: c.text),
                ),
                if (note.preview.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    note.preview,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.body.copyWith(color: c.textMuted),
                  ),
                ],
                const SizedBox(height: 6),
                Text(_stamp(note.updatedAt), style: AppText.caption.copyWith(color: c.textMuted)),
              ],
            ),
          ),
          if (note.pinned) ...[
            const SizedBox(width: 8),
            Semantics(
              label: 'Đã ghim',
              child: Icon(Icons.push_pin_rounded, size: 18, color: c.primary),
            ),
          ],
        ],
      ),
    );
  }

  static String _stamp(DateTime d) => '${formatDayLabel(d)} · ${formatTime(d)}';
}

abstract final class NoteActions {
  static Future<bool> confirmDelete(BuildContext context, String title) => ActionFeedback.of(context).confirm(
        title: 'Xoá ghi chú?',
        message: title.isEmpty ? null : '"$title"',
        confirmLabel: 'Xoá',
        destructive: true,
      );

  /// Deletes (already confirmed), then a "done" popup with undo.
  static Future<void> delete(BuildContext context, NoteRepository repo, int id, {VoidCallback? onRestored}) async {
    final fb = ActionFeedback.of(context);
    final row = await repo.delete(id);
    if (row == null) return;
    fb.done(
      'Đã xoá ghi chú',
      icon: Icons.delete_outline_rounded,
      onUndo: () async {
        await repo.restore(row);
        onRestored?.call();
      },
    );
  }
}

/// Full-screen editor. Saves as you type; an emptied note is deleted on leave.
class NoteEditScreen extends ConsumerStatefulWidget {
  const NoteEditScreen({super.key, this.id});
  final int? id;

  @override
  ConsumerState<NoteEditScreen> createState() => _NoteEditScreenState();
}

class _NoteEditScreenState extends ConsumerState<NoteEditScreen> {
  final _controller = TextEditingController();
  late final NoteRepository _repo;
  late final TaskRepository _tasks;
  int? _id;
  Note? _note;
  bool _loading = true;

  /// Existing notes open rendered; tap "Sửa" (or the text) to edit.
  late bool _editing = widget.id == null;
  bool _dirty = false;
  bool _deleted = false;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _repo = ref.read(noteRepositoryProvider);
    _tasks = ref.read(taskRepositoryProvider);
    _id = widget.id;
    _load();
  }

  Future<void> _load() async {
    if (_id != null) {
      _note = await _repo.byId(_id!);
      _controller.text = _note?.body ?? '';
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    if (!_deleted) _persist(leaving: true);
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String _) {
    _dirty = true;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), _persist);
  }

  /// Saves run one after another so a debounced save and a leave-save
  /// never both insert the same new note.
  Future<void> _queue = Future.value();

  Future<void> _persist({bool leaving = false}) => _queue = _queue.then((_) => _save(leaving: leaving));

  Future<void> _save({required bool leaving}) async {
    final body = _controller.text.trim();
    if (body.isEmpty) {
      // Leaving an emptied note removes it; a brand-new empty one is never saved.
      if (leaving && _id != null) await _repo.delete(_id!);
      return;
    }
    if (!_dirty) return;
    _dirty = false;
    if (_id == null) {
      _id = await _repo.add(body);
    } else {
      await _repo.update(_id!, body);
    }
  }

  Future<void> _togglePin() async {
    await _persist();
    if (_id == null) return;
    final pinned = !(_note?.pinned ?? false);
    await _repo.setPinned(_id!, pinned);
    _note = await _repo.byId(_id!);
    if (mounted) setState(() {});
  }

  Future<void> _toTask() async {
    final body = _controller.text.trim();
    if (body.isEmpty) return;
    final lines = body.split('\n');
    final rest = lines.skip(1).join('\n').trim();
    await _tasks.add(title: lines.first.trim(), note: rest.isEmpty ? null : rest);
    if (_id != null) await _repo.delete(_id!);
    _deleted = true;
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã chuyển thành việc trong Inbox')));
    context.pop();
  }

  Future<void> _delete() async {
    if (_id == null && _controller.text.trim().isEmpty) {
      _deleted = true;
      context.pop();
      return;
    }
    final title = Note(id: 0, body: _controller.text, createdAt: DateTime.now(), updatedAt: DateTime.now()).title;
    if (!await NoteActions.confirmDelete(context, title)) return;
    _debounce?.cancel();
    _deleted = true;
    if (_id != null) {
      await _persist();
      if (!mounted) return;
      final id = _id!;
      context.pop();
      await NoteActions.delete(context, _repo, id);
    } else if (mounted) {
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final pinned = _note?.pinned ?? false;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.id == null ? 'Ghi chú mới' : 'Ghi chú'),
        actions: [
          IconButton(
            tooltip: _editing ? 'Xem' : 'Sửa',
            icon: Icon(_editing ? Icons.visibility_outlined : Icons.edit_outlined),
            onPressed: () => setState(() => _editing = !_editing),
          ),
          IconButton(
            tooltip: pinned ? 'Bỏ ghim' : 'Ghim lên đầu',
            icon: Icon(pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined),
            onPressed: _togglePin,
          ),
          PopupMenuButton<String>(
            tooltip: 'Thêm',
            onSelected: (v) => v == 'task' ? _toTask() : _delete(),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'task', child: Text('Chuyển thành việc')),
              PopupMenuItem(value: 'delete', child: Text('Xoá ghi chú')),
            ],
          ),
        ],
      ),
      body: _loading
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_note != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        'Tạo ${formatDayInSentence(_note!.createdAt)} · ${formatTime(_note!.createdAt)}',
                        style: AppText.caption.copyWith(color: c.textMuted),
                      ),
                    ),
                  if (!_editing)
                    Expanded(
                      child: GestureDetector(
                        onDoubleTap: () => setState(() => _editing = true),
                        child: _controller.text.trim().isEmpty
                            ? Text('Trống — bấm ✎ để viết', style: AppText.body.copyWith(color: c.textMuted))
                            : Markdown(
                                data: _controller.text,
                                padding: EdgeInsets.zero,
                                selectable: true,
                                softLineBreak: true,
                                styleSheet: MarkdownStyleSheet(
                                  p: AppText.body.copyWith(color: c.text, height: 1.5),
                                  h1: AppText.title.copyWith(color: c.text),
                                  h2: AppText.headline.copyWith(color: c.text),
                                  h3: AppText.bodyMedium.copyWith(color: c.text),
                                  listBullet: AppText.body.copyWith(color: c.text),
                                  code: AppText.body.copyWith(color: c.text, backgroundColor: c.surface2, fontFamily: 'monospace'),
                                  blockquoteDecoration: BoxDecoration(
                                    color: c.surface2,
                                    border: Border(left: BorderSide(color: c.primary, width: 3)),
                                  ),
                                ),
                              ),
                      ),
                    )
                  else
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        autofocus: true,
                        onChanged: _onChanged,
                        maxLines: null,
                        expands: true,
                        textAlignVertical: TextAlignVertical.top,
                        keyboardType: TextInputType.multiline,
                        style: AppText.body.copyWith(color: c.text, height: 1.5),
                        decoration: const InputDecoration(
                          hintText:
                              'Dòng đầu là tiêu đề…\n\nHỗ trợ Markdown: # tiêu đề, **đậm**, - danh sách, - [ ] việc. Gắn #tag để lọc.',
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
