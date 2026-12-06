import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/action_feedback.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/responsive.dart';
import '../../data/db/database.dart';
import '../../data/providers.dart';

final _booksProvider = StreamProvider<List<BookRow>>((ref) => ref.watch(bookRepositoryProvider).watchAll());

const _statusLabels = {'reading': 'Đang đọc', 'want': 'Muốn đọc', 'done': 'Đã đọc'};

/// Reading list: want / reading / done, page progress, rating, notes.
class BooksScreen extends ConsumerStatefulWidget {
  const BooksScreen({super.key});

  @override
  ConsumerState<BooksScreen> createState() => _BooksScreenState();
}

class _BooksScreenState extends ConsumerState<BooksScreen> {
  String _tab = 'reading';

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final all = ref.watch(_booksProvider).value ?? const <BookRow>[];
    final list = all.where((b) => b.status == _tab).toList();
    final year = DateTime.now().year;
    final doneThisYear = all.where((b) => b.status == 'done' && b.finishedAt?.year == year).length;

    return Scaffold(
      appBar: AppBar(title: const Text('Đọc sách')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showBookSheet(context, status: _tab),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Thêm sách'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        children: [
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: [
              for (final e in _statusLabels.entries)
                ButtonSegment(value: e.key, label: Text('${e.value} (${all.where((b) => b.status == e.key).length})')),
            ],
            selected: {_tab},
            onSelectionChanged: (v) => setState(() => _tab = v.first),
          ),
          const SizedBox(height: 8),
          Text('Năm $year đã đọc xong $doneThisYear cuốn', style: AppText.caption.copyWith(color: c.textMuted)),
          const SizedBox(height: 12),
          if (list.isEmpty)
            EmptyState(
              icon: Icons.menu_book_outlined,
              title: 'Chưa có sách "${_statusLabels[_tab]!.toLowerCase()}"',
              message: _tab == 'reading' ? 'Thêm sách và cập nhật số trang đang đọc.' : null,
            ),
          for (final b in list) ...[_BookCard(book: b), const SizedBox(height: 8)],
          const SizedBox(height: 8),
          Text('Mẹo: tạo mục tiêu "Đọc 12 cuốn" kiểu Việc với tag #sách, hoặc thói quen "Đọc sách" để có chuỗi ngày.',
              style: AppText.caption.copyWith(color: c.textMuted)),
        ],
      ),
    );
  }
}

class _BookCard extends ConsumerWidget {
  const _BookCard({required this.book});
  final BookRow book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final b = book;
    final ratio = b.pages == null || b.pages == 0 ? null : (b.currentPage / b.pages!).clamp(0.0, 1.0);
    return AppCard(
      onTap: () => showBookSheet(context, book: b),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(b.title, style: AppText.bodyMedium.copyWith(color: c.text)),
        if (b.author.isNotEmpty) Text(b.author, style: AppText.caption.copyWith(color: c.textMuted)),
        if (b.status == 'reading' && ratio != null) ...[
          const SizedBox(height: 8),
          AppProgressBar(value: ratio),
          const SizedBox(height: 4),
          LabelValue(
            label: Text('Trang ${b.currentPage}/${b.pages} · ${(ratio * 100).round()}%', style: AppText.caption.copyWith(color: c.textMuted)),
            value: TextButton(onPressed: () => _updatePage(context, ref, b), child: const Text('Cập nhật trang')),
          ),
        ],
        if (b.status == 'done') ...[
          const SizedBox(height: 4),
          Row(children: [
            for (var i = 1; i <= 5; i++)
              Icon(i <= (b.rating ?? 0) ? Icons.star_rounded : Icons.star_border_rounded, size: 18, color: c.warning),
            const SizedBox(width: 8),
            if (b.finishedAt != null) Text('Xong ${formatDayInSentence(b.finishedAt!)}', style: AppText.caption.copyWith(color: c.textMuted)),
          ]),
        ],
      ]),
    );
  }

  static Future<void> _updatePage(BuildContext context, WidgetRef ref, BookRow b) async {
    final ctl = TextEditingController(text: '${b.currentPage}');
    final p = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Đang ở trang'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(suffixText: b.pages == null ? null : '/ ${b.pages}'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(context, int.tryParse(ctl.text)), child: const Text('Lưu')),
        ],
      ),
    );
    if (p != null) await ref.read(bookRepositoryProvider).setPage(b, p);
  }
}

Future<void> showBookSheet(BuildContext context, {BookRow? book, String status = 'want'}) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _BookSheet(book: book, status: status),
    );

class _BookSheet extends ConsumerStatefulWidget {
  const _BookSheet({this.book, required this.status});
  final BookRow? book;
  final String status;

  @override
  ConsumerState<_BookSheet> createState() => _BookSheetState();
}

class _BookSheetState extends ConsumerState<_BookSheet> {
  late final _title = TextEditingController(text: widget.book?.title);
  late final _author = TextEditingController(text: widget.book?.author);
  late final _pages = TextEditingController(text: widget.book?.pages?.toString());
  late final _note = TextEditingController(text: widget.book?.note);
  late String _status = widget.book?.status ?? widget.status;
  late int? _rating = widget.book?.rating;

  Future<void> _save() async {
    final repo = ref.read(bookRepositoryProvider);
    final pages = int.tryParse(_pages.text);
    final b = widget.book;
    if (b == null) {
      await repo.add(BooksCompanion.insert(
        title: _title.text.trim(),
        author: Value(_author.text.trim()),
        pages: Value(pages),
        status: Value(_status),
        startedAt: Value(_status == 'want' ? null : DateTime.now()),
        finishedAt: Value(_status == 'done' ? DateTime.now() : null),
        rating: Value(_rating),
        note: Value(_note.text.trim().isEmpty ? null : _note.text.trim()),
      ));
    } else {
      await repo.update(
        b.id,
        BooksCompanion(
          title: Value(_title.text.trim()),
          author: Value(_author.text.trim()),
          pages: Value(pages),
          rating: Value(_rating),
          note: Value(_note.text.trim().isEmpty ? null : _note.text.trim()),
        ),
      );
      if (_status != b.status) await repo.setStatus(b.copyWith(pages: Value(pages)), _status);
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(widget.book == null ? 'Thêm sách' : 'Sửa sách', style: AppText.title.copyWith(color: c.text))),
            if (widget.book != null)
              IconButton(
                tooltip: 'Xoá',
                onPressed: () async {
                  final fb = ActionFeedback.of(context);
                  final nav = Navigator.of(context);
                  final b = widget.book!;
                  if (!await fb.confirm(title: 'Xoá sách này?', message: '"${b.title}"', confirmLabel: 'Xoá', destructive: true)) return;
                  nav.pop();
                  await ref.read(bookRepositoryProvider).delete(b.id);
                  fb.done('Đã xoá', detail: b.title, icon: Icons.delete_outline_rounded);
                },
                icon: Icon(Icons.delete_outline_rounded, color: c.danger),
              ),
          ]),
          TextField(controller: _title, autofocus: widget.book == null, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'Tên sách')),
          TextField(controller: _author, decoration: const InputDecoration(labelText: 'Tác giả')),
          TextField(
            controller: _pages,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: 'Số trang'),
          ),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: [for (final e in _statusLabels.entries) ButtonSegment(value: e.key, label: Text(e.value))],
            selected: {_status},
            onSelectionChanged: (v) => setState(() => _status = v.first),
          ),
          if (_status == 'done') ...[
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  tooltip: '$i sao',
                  onPressed: () => setState(() => _rating = _rating == i ? null : i),
                  icon: Icon(i <= (_rating ?? 0) ? Icons.star_rounded : Icons.star_border_rounded, color: c.warning),
                ),
            ]),
          ],
          TextField(controller: _note, maxLines: null, decoration: const InputDecoration(labelText: 'Ghi chú / trích dẫn')),
          const SizedBox(height: 16),
          FilledButton(onPressed: _title.text.trim().isEmpty ? null : _save, child: const Text('Lưu')),
        ]),
      ),
    );
  }
}
