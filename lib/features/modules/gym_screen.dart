import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/action_feedback.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/responsive.dart';
import '../../data/phase3.dart';
import '../../data/providers.dart';
import '../../data/repositories/phase3_repository.dart';

/// "10 × 20 kg", or "10 rep" for a set without weight (bodyweight).
String _setLabel(int reps, double weight) => weight <= 0 ? '$reps rep · không tạ' : '$reps × ${_kg(weight)} kg';

String _kg(double v) => (v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1)).replaceAll('.', ',');

final _workoutsProvider = StreamProvider<List<Workout>>((ref) => ref.watch(gymRepositoryProvider).watchWorkouts());

/// Gym log: workouts with sets, PR detection, records, rest timer.
class GymScreen extends ConsumerStatefulWidget {
  const GymScreen({super.key});

  @override
  ConsumerState<GymScreen> createState() => _GymScreenState();
}

class _GymScreenState extends ConsumerState<GymScreen> {
  bool _records = false;

  Future<void> _addSet(BuildContext context, Workout w, List<GymSet> history) async {
    final ex = TextEditingController(text: w.sets.lastOrNull?.exercise ?? '');
    final reps = TextEditingController(text: '${w.sets.lastOrNull?.reps ?? 8}');
    final kg = TextEditingController(text: w.sets.lastOrNull == null ? '' : _kg(w.sets.last.weight));
    final names = {for (final s in history) s.exercise}.toList();
    var listening = false; // the field builder runs on every rebuild
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) {
          // Stay open and say what is missing: before, an empty name or rep
          // count closed the dialog and silently dropped the set (video _10).
          final missing = ex.text.trim().isEmpty
              ? 'Nhập tên bài tập'
              : (int.tryParse(reps.text) ?? 0) <= 0
              ? 'Nhập số rep'
              : null;
          return AlertDialog(
            title: const Text('Thêm set'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Autocomplete<String>(
                  initialValue: ex.value,
                  optionsBuilder: (v) => names.where((n) => n.toLowerCase().contains(v.text.toLowerCase())),
                  onSelected: (v) => ex.text = v,
                  fieldViewBuilder: (context, ctl, focus, _) {
                    if (!listening) {
                      listening = true;
                      ctl.addListener(() {
                        if (ex.text != ctl.text) setState(() => ex.text = ctl.text);
                      });
                    }
                    return TextField(
                      controller: ctl,
                      focusNode: focus,
                      autofocus: ex.text.isEmpty,
                      decoration: const InputDecoration(labelText: 'Bài tập'),
                    );
                  },
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: reps,
                        onChanged: (_) => setState(() {}),
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: const InputDecoration(labelText: 'Số rep'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: kg,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Mức tạ',
                          suffixText: 'kg',
                          hintText: 'bỏ trống = không tạ',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Không')),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(88, 44)),
                onPressed: missing == null ? () => Navigator.pop(context, true) : null,
                child: Text(missing ?? 'Thêm'),
              ),
            ],
          );
        },
      ),
    );
    final r = int.tryParse(reps.text) ?? 0;
    if (ok != true || ex.text.trim().isEmpty || r <= 0) return;
    final weight = double.tryParse(kg.text.replaceAll(',', '.')) ?? 0;
    final set = GymSet(exercise: ex.text, reps: r, weight: weight, day: w.day);
    final pr = history.isNotEmpty && GymStats.isPr(set, history);
    await ref.read(gymRepositoryProvider).addSet(w.id, exercise: ex.text, reps: r, weight: weight);
    if (!context.mounted) return;
    // Confirm where it went: the new set lands at the end of today's list.
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            pr ? '🏆 Kỷ lục mới cho ${ex.text.trim()}!' : 'Đã thêm set ${ex.text.trim()} · ${_setLabel(r, weight)}',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final workouts = ref.watch(_workoutsProvider).value ?? const <Workout>[];
    final all = GymRepository.flatten(workouts);
    final repo = ref.read(gymRepositoryProvider);
    final todayW = workouts.where((w) => w.day == today()).firstOrNull;

    return Scaffold(
      appBar: AppBar(title: const Text('Gym')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          if (todayW == null) await repo.addWorkout(today());
        },
        icon: Icon(todayW == null ? Icons.add_rounded : Icons.check_rounded),
        label: Text(todayW == null ? 'Buổi tập hôm nay' : 'Đang tập hôm nay'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        children: [
          const _RestTimer(),
          const SizedBox(height: 12),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('Buổi tập')),
              ButtonSegment(value: true, label: Text('Kỷ lục')),
            ],
            selected: {_records},
            onSelectionChanged: (v) => setState(() => _records = v.first),
          ),
          const SizedBox(height: 12),
          if (_records) ...[
            if (all.isEmpty)
              const EmptyState(
                icon: Icons.emoji_events_outlined,
                title: 'Chưa có kỷ lục',
                message: 'Ghi vài set để thấy mức tạ tốt nhất.',
              ),
            for (final r in GymStats.records(all)) ...[
              AppCard(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(r.exercise, style: AppText.bodyMedium.copyWith(color: c.text)),
                          Text(
                            '${r.sets} set · 1RM ước tính ${_kg(r.bestOneRepMax)} kg (${formatDayLabel(r.day)})',
                            style: AppText.caption.copyWith(color: c.textMuted),
                          ),
                        ],
                      ),
                    ),
                    Text('${_kg(r.bestWeight)} kg', style: AppText.title.copyWith(color: c.text)),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ] else ...[
            if (workouts.isEmpty)
              const EmptyState(
                icon: Icons.fitness_center_rounded,
                title: 'Chưa có buổi tập',
                message: 'Bấm "Buổi tập hôm nay" rồi thêm từng set.',
              ),
            for (final w in workouts) ...[
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(formatDayWithDate(w.day), style: AppText.bodyMedium.copyWith(color: c.text)),
                              Text(
                                '${w.sets.length} set · tổng ${_kg(w.sets.fold<double>(0, (s, x) => s + x.weight * x.reps))} kg',
                                style: AppText.caption.copyWith(color: c.textMuted),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuButton<String>(
                          tooltip: 'Thêm',
                          onSelected: (_) => ActionFeedback.of(context).run(
                            title: 'Xoá buổi tập?',
                            message: '${formatDayWithDate(w.day)} · ${w.sets.length} set',
                            confirmLabel: 'Xoá',
                            destructive: true,
                            action: () => repo.deleteWorkout(w.id),
                            doneMessage: 'Đã xoá buổi tập',
                          ),
                          itemBuilder: (_) => const [PopupMenuItem(value: 'delete', child: Text('Xoá buổi tập'))],
                        ),
                      ],
                    ),
                    for (final s in w.sets)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            Expanded(
                              child: LabelValue(
                                label: Text(s.exercise, style: AppText.body.copyWith(color: c.text)),
                                value: Text(_setLabel(s.reps, s.weight), style: AppText.label.copyWith(color: c.text)),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Xoá set',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => ActionFeedback.of(context).run(
                                title: 'Xoá set này?',
                                message: '${s.exercise} · ${_setLabel(s.reps, s.weight)}',
                                confirmLabel: 'Xoá',
                                destructive: true,
                                action: () => repo.deleteSet(s.id),
                                doneMessage: 'Đã xoá set',
                              ),
                              icon: Icon(Icons.close_rounded, size: 16, color: c.textMuted),
                            ),
                          ],
                        ),
                      ),
                    TextButton.icon(
                      onPressed: () => _addSet(context, w, all),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Thêm set'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ],
        ],
      ),
    );
  }
}

/// Rest timer between sets (60 / 90 / 120 s), vibrates when done.
class _RestTimer extends StatefulWidget {
  const _RestTimer();

  @override
  State<_RestTimer> createState() => _RestTimerState();
}

class _RestTimerState extends State<_RestTimer> {
  DateTime? _end;
  Timer? _t;

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _start(int s) {
    _t?.cancel();
    setState(() => _end = DateTime.now().add(Duration(seconds: s)));
    _t = Timer.periodic(const Duration(milliseconds: 250), (t) {
      if (!mounted) return;
      if (DateTime.now().isAfter(_end!)) {
        t.cancel();
        HapticFeedback.heavyImpact();
        setState(() => _end = null);
      } else {
        setState(() {});
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final left = _end == null ? 0 : _end!.difference(DateTime.now()).inSeconds + 1;
    return AppCard(
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.timer_outlined, color: c.primary),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  _end == null ? 'Nghỉ giữa set' : 'Nghỉ: ${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')}',
                  style: AppText.bodyMedium.copyWith(color: c.text),
                ),
              ),
            ],
          ),
          if (_end != null)
            TextButton(onPressed: () => setState(() => _end = null), child: const Text('Bỏ'))
          else
            for (final s in [60, 90, 120]) ActionChip(label: Text('${s}s'), onPressed: () => _start(s)),
        ],
      ),
    );
  }
}
