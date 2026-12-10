import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/navigation.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/dates.dart';
import '../../core/widgets/action_feedback.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/responsive.dart';
import '../../data/db/database.dart';
import '../../data/phase3.dart';
import '../../data/providers.dart';
import '../../data/repositories/phase3_repository.dart';

final _decksProvider = StreamProvider<List<DeckInfo>>((ref) => ref.watch(flashcardRepositoryProvider).watchDecks(today()));
final _cardsProvider = StreamProvider.family<List<CardRow>, int>((ref, id) => ref.watch(flashcardRepositoryProvider).watchCards(id));

Future<String?> _askText(BuildContext context, String title, {String initial = '', String hint = ''}) {
  final ctl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(controller: ctl, autofocus: true, decoration: InputDecoration(hintText: hint)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Huỷ')),
        FilledButton(onPressed: () => Navigator.pop(context, ctl.text.trim()), child: const Text('Lưu')),
      ],
    ),
  );
}

/// Decks with due counts.
class FlashcardsScreen extends ConsumerWidget {
  const FlashcardsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final decks = ref.watch(_decksProvider).value ?? const <DeckInfo>[];
    final repo = ref.read(flashcardRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Flashcard')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final name = await _askText(context, 'Bộ thẻ mới', hint: 'vd: Từ vựng IELTS');
          if (name != null && name.isNotEmpty) await repo.addDeck(name);
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('Bộ thẻ'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        children: [
          if (decks.isEmpty)
            const EmptyState(
              icon: Icons.style_outlined,
              title: 'Chưa có bộ thẻ',
              message: 'Tạo bộ thẻ, thêm mặt trước / mặt sau rồi ôn mỗi ngày. Thẻ nhớ tốt sẽ được hỏi thưa dần.',
            ),
          for (final d in decks) ...[
            AppCard(
              onTap: () => context.push('/m/flashcards/${d.id}'),
              child: Row(children: [
                IconBadge(icon: Icons.style_outlined, color: c.primary, background: c.primarySoft, size: 38),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(d.name, style: AppText.bodyMedium.copyWith(color: c.text)),
                    Text('${d.total} thẻ', style: AppText.caption.copyWith(color: c.textMuted)),
                  ]),
                ),
                if (d.due > 0)
                  FilledButton(
                    // The theme makes filled buttons full-width; not inside a Row.
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                    onPressed: () => context.push('/m/flashcards/${d.id}/review'),
                    child: Text('Ôn ${d.due}'),
                  )
                else
                  Text('Xong hôm nay', style: AppText.caption.copyWith(color: c.success)),
              ]),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

/// Cards of a deck: add / edit / delete.
class DeckScreen extends ConsumerWidget {
  const DeckScreen({super.key, required this.id});
  final int id;

  /// [draft] reopens an unfinished card with what was typed.
  Future<void> _edit(BuildContext context, WidgetRef ref, [CardRow? card, (String, String)? draft]) async {
    final front = TextEditingController(text: draft?.$1 ?? card?.front);
    final back = TextEditingController(text: draft?.$2 ?? card?.back);
    final repo = ref.read(flashcardRepositoryProvider);
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(card == null ? 'Thẻ mới' : 'Sửa thẻ', style: AppText.title.copyWith(color: context.colors.text)),
          const SizedBox(height: 10),
          // Enter moves on / saves: with a multi-line keyboard there was no
          // way to finish (bug video _7).
          TextField(
            controller: front,
            autofocus: true,
            minLines: 1,
            maxLines: 4,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: 'Mặt trước (câu hỏi)'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: back,
            minLines: 1,
            maxLines: 4,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => Navigator.pop(context, true),
            decoration: const InputDecoration(labelText: 'Mặt sau (đáp án)'),
          ),
          const SizedBox(height: 14),
          Row(children: [
            if (card != null)
              TextButton(
                onPressed: () async {
                  final fb = ActionFeedback.of(context);
                  final nav = Navigator.of(context);
                  if (!await fb.confirm(title: 'Xoá thẻ này?', message: '"${card.front}"', confirmLabel: 'Xoá', destructive: true)) return;
                  nav.pop(false);
                  await repo.deleteCard(card.id);
                  fb.done('Đã xoá thẻ', icon: Icons.delete_outline_rounded);
                },
                child: const Text('Xoá'),
              ),
            const Spacer(),
            // The theme's minimumSize is full width (Size.fromHeight): inside
            // a Row that is an infinite width and the button was not drawn.
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(120, 50)),
              onPressed: () => Navigator.pop(context, true),
              child: Text(card == null ? 'Thêm' : 'Lưu'),
            ),
          ]),
        ]),
      ),
    );
    if (ok == false) return; // deleted
    final filled = front.text.trim().isNotEmpty && back.text.trim().isNotEmpty;
    if (!filled) {
      // Dismissed (or "Thêm") with something typed but incomplete: say so and
      // let the user go back to it instead of silently losing it.
      final typed = front.text.trim().isNotEmpty || back.text.trim().isNotEmpty;
      if (typed && context.mounted && (card == null || ok == true)) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: Text(front.text.trim().isEmpty ? 'Thẻ chưa có câu hỏi, chưa lưu' : 'Thẻ chưa có đáp án, chưa lưu'),
            action: SnackBarAction(
              label: 'Viết tiếp',
              onPressed: () => _edit(context, ref, card, (front.text, back.text)),
            ),
          ));
      }
      return;
    }
    // Both sides filled: a tap outside the sheet saves too (bug video _7:
    // the card was lost).
    if (card == null) {
      await repo.addCard(id, front.text, back.text);
      if (!context.mounted) return;
      if (ok == true) {
        await _edit(context, ref); // "Thêm": keep adding
      } else {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text('Đã lưu thẻ "${front.text.trim()}"')));
      }
    } else {
      await repo.editCard(card.id, front.text, back.text);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final deck = (ref.watch(_decksProvider).value ?? const <DeckInfo>[]).where((d) => d.id == id).firstOrNull;
    final cards = ref.watch(_cardsProvider(id)).value ?? const <CardRow>[];
    final repo = ref.read(flashcardRepositoryProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(deck?.name ?? 'Bộ thẻ'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Thêm',
            onSelected: (v) async {
              if (v == 'rename') {
                final name = await _askText(context, 'Đổi tên bộ thẻ', initial: deck?.name ?? '');
                if (name != null && name.isNotEmpty) await repo.renameDeck(id, name);
              } else {
                final fb = ActionFeedback.of(context);
                final router = GoRouter.of(context);
                final ok = await fb.confirm(
                  title: 'Xoá bộ thẻ?',
                  message: '"${deck?.name ?? ''}" và toàn bộ thẻ trong bộ sẽ bị xoá vĩnh viễn',
                  confirmLabel: 'Xoá',
                  destructive: true,
                );
                if (!ok) return;
                router.popOr('/m/flashcards');
                await repo.deleteDeck(id);
                fb.done('Đã xoá bộ thẻ', detail: deck?.name, icon: Icons.delete_outline_rounded);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'rename', child: Text('Đổi tên')),
              PopupMenuItem(value: 'delete', child: Text('Xoá bộ thẻ')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Thẻ'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        children: [
          if ((deck?.due ?? 0) > 0) ...[
            FilledButton.icon(
              onPressed: () => context.push('/m/flashcards/$id/review'),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text('Ôn ${deck!.due} thẻ đến hạn'),
            ),
            const SizedBox(height: 12),
          ],
          if (cards.isEmpty) const EmptyState(icon: Icons.note_add_outlined, title: 'Bộ thẻ trống', message: 'Bấm "+ Thẻ" để thêm.'),
          if (cards.isNotEmpty)
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: [
                for (final card in cards)
                  ListTile(
                    title: Text(card.front, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.body.copyWith(color: c.text)),
                    subtitle: Text(card.back, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption.copyWith(color: c.textMuted)),
                    trailing: Text(
                      card.reps == 0 ? 'Mới' : (card.due.isAfter(today()) ? SrsState.intervalLabel(card.due.difference(today()).inDays) : 'Đến hạn'),
                      style: AppText.caption.copyWith(color: c.textMuted),
                    ),
                    onTap: () => _edit(context, ref, card),
                  ),
              ]),
            ),
        ],
      ),
    );
  }
}

/// One review session: front -> reveal -> grade. "Lại" re-queues the card.
class ReviewCardsScreen extends ConsumerStatefulWidget {
  const ReviewCardsScreen({super.key, required this.deckId});
  final int deckId;

  @override
  ConsumerState<ReviewCardsScreen> createState() => _ReviewCardsScreenState();
}

class _ReviewCardsScreenState extends ConsumerState<ReviewCardsScreen> {
  List<CardRow>? _queue;
  int _done = 0;
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    ref.read(flashcardRepositoryProvider).due(widget.deckId, today()).then((q) {
      if (mounted) setState(() => _queue = q);
    });
  }

  Future<void> _grade(Grade g) async {
    final card = _queue!.first;
    final next = FlashcardRepository.stateOf(card).review(g, today());
    await ref.read(flashcardRepositoryProvider).saveState(card.id, next);
    setState(() {
      _queue!.removeAt(0);
      _shown = false;
      if (g == Grade.again) {
        _queue!.add(card.copyWith(ease: next.ease, intervalDays: next.intervalDays, reps: next.reps, lapses: next.lapses, due: next.due));
      } else {
        _done++;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final q = _queue;
    return Scaffold(
      appBar: AppBar(title: Text(q == null ? 'Ôn tập' : 'Ôn tập · còn ${q.length}')),
      body: q == null
          ? const SizedBox.shrink()
          : q.isEmpty
              ? EmptyState(
                  icon: Icons.celebration_outlined,
                  color: c.success,
                  title: 'Xong! Đã ôn $_done thẻ',
                  message: 'Thẻ tiếp theo sẽ đến hạn theo lịch.',
                  actionLabel: 'Về bộ thẻ',
                  onAction: () => context.pop(),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    AppCard(
                      onTap: _shown ? null : () => setState(() => _shown = true),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 220),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Text(q.first.front, textAlign: TextAlign.center, style: AppText.title.copyWith(color: c.text)),
                          const SizedBox(height: 16),
                          if (_shown) ...[
                            Divider(color: c.border),
                            const SizedBox(height: 12),
                            Text(q.first.back, textAlign: TextAlign.center, style: AppText.headline.copyWith(color: c.primary)),
                          ] else
                            Text('Chạm để xem đáp án', textAlign: TextAlign.center, style: AppText.caption.copyWith(color: c.textMuted)),
                        ]),
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (_shown)
                      AdaptiveGrid(minTileWidth: 70, children: [
                        for (final (g, label) in const [(Grade.again, 'Lại'), (Grade.hard, 'Khó'), (Grade.good, 'Tốt'), (Grade.easy, 'Dễ')])
                          OutlinedButton(
                            onPressed: () => _grade(g),
                            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 10)),
                            child: Column(mainAxisSize: MainAxisSize.min, children: [
                              Text(label, style: AppText.bodyMedium),
                              Text(
                                SrsState.intervalLabel(FlashcardRepository.stateOf(q.first).review(g, today()).intervalDays),
                                style: AppText.caption.copyWith(color: c.textMuted),
                              ),
                            ]),
                          ),
                      ])
                    else
                      FilledButton(onPressed: () => setState(() => _shown = true), child: const Text('Xem đáp án')),
                  ],
                ),
    );
  }
}
