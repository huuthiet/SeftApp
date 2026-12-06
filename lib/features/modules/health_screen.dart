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
import '../../data/db/database.dart';
import '../../data/providers.dart';

class _Metric {
  const _Metric(this.id, this.label, this.unit, this.icon, this.hint);
  final String id;
  final String label;
  final String unit;
  final IconData icon;
  final String hint;
}

const _metrics = [
  _Metric('weight', 'Cân nặng', 'kg', Icons.monitor_weight_outlined, 'vd 62,5'),
  _Metric('sleep', 'Giấc ngủ', 'giờ', Icons.bedtime_outlined, 'vd 7,5'),
];

String _num(double v) => (v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1)).replaceAll('.', ',');

final _healthProvider = StreamProvider.family<List<HealthEntryRow>, String>((ref, m) => ref.watch(healthRepositoryProvider).watch(m));

/// Health module: weight & sleep with trends. Water / medicine are habits.
class HealthScreen extends ConsumerStatefulWidget {
  const HealthScreen({super.key});

  @override
  ConsumerState<HealthScreen> createState() => _HealthScreenState();
}

class _HealthScreenState extends ConsumerState<HealthScreen> {
  String _metric = 'weight';

  Future<void> _log(_Metric m) async {
    final ctl = TextEditingController();
    var day = today();
    final v = await showDialog<double>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text('Ghi ${m.label.toLowerCase()}'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: ctl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              decoration: InputDecoration(hintText: m.hint, suffixText: m.unit),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () async {
                final d = await showDatePicker(context: context, initialDate: day, firstDate: DateTime(2020), lastDate: today());
                if (d != null) setLocal(() => day = d);
              },
              icon: const Icon(Icons.event_outlined, size: 18),
              label: Text(formatDayWithDate(day)),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Huỷ')),
            FilledButton(
              onPressed: () => Navigator.pop(context, double.tryParse(ctl.text.replaceAll(',', '.'))),
              child: const Text('Lưu'),
            ),
          ],
        ),
      ),
    );
    if (v != null && v > 0) await ref.read(healthRepositoryProvider).log(m.id, day, v);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final m = _metrics.firstWhere((x) => x.id == _metric);
    final entries = ref.watch(_healthProvider(_metric)).value ?? const <HealthEntryRow>[];
    final last = entries.lastOrNull;
    final from30 = addDays(today(), -29);
    final recent = entries.where((e) => !e.day.isBefore(from30)).toList();
    final avg = recent.isEmpty ? null : recent.fold<double>(0, (s, e) => s + e.value) / recent.length;
    final first = recent.firstOrNull;

    return Scaffold(
      appBar: AppBar(title: const Text('Sức khoẻ')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _log(m),
        icon: const Icon(Icons.add_rounded),
        label: Text('Ghi ${m.label.toLowerCase()}'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        children: [
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: [for (final x in _metrics) ButtonSegment(value: x.id, icon: Icon(x.icon), label: Text(x.label))],
            selected: {_metric},
            onSelectionChanged: (v) => setState(() => _metric = v.first),
          ),
          const SizedBox(height: 12),
          if (entries.isEmpty)
            EmptyState(icon: m.icon, title: 'Chưa có số liệu ${m.label.toLowerCase()}', message: 'Ghi mỗi ngày (hoặc vài lần mỗi tuần) để thấy xu hướng.')
          else ...[
            AdaptiveGrid(minTileWidth: 130, children: [
              _Tile(label: 'Gần nhất', value: '${_num(last!.value)} ${m.unit}', note: formatDayLabel(last.day)),
              _Tile(label: 'TB 30 ngày', value: avg == null ? '—' : '${_num(avg)} ${m.unit}', note: '${recent.length} lần ghi'),
              if (first != null && recent.length > 1)
                _Tile(
                  label: 'Thay đổi 30 ngày',
                  value: '${last.value >= first.value ? '+' : '−'}${_num((last.value - first.value).abs())} ${m.unit}',
                  note: 'từ ${formatDayLabel(first.day)}',
                ),
            ]),
            const SizedBox(height: 12),
            AppCard(child: ValueLineChart(points: [for (final e in entries.length > 60 ? entries.sublist(entries.length - 60) : entries) (e.day, e.value)], unit: m.unit)),
            const SizedBox(height: 16),
            const SectionHeader(title: 'Lịch sử'),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: [
                for (final e in entries.reversed.take(30))
                  ListTile(
                    dense: true,
                    title: Text(formatDayWithDate(e.day), style: AppText.body.copyWith(color: c.text)),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text('${_num(e.value)} ${m.unit}', style: AppText.bodyMedium.copyWith(color: c.text)),
                      IconButton(
                        tooltip: 'Xoá',
                        onPressed: () => ActionFeedback.of(context).run(
                          title: 'Xoá số đo này?',
                          message: '${formatDayWithDate(e.day)} · ${_num(e.value)} ${m.unit}',
                          confirmLabel: 'Xoá',
                          destructive: true,
                          action: () => ref.read(healthRepositoryProvider).delete(e.id),
                          doneMessage: 'Đã xoá',
                        ),
                        icon: Icon(Icons.close_rounded, size: 18, color: c.textMuted),
                      ),
                    ]),
                  ),
              ]),
            ),
          ],
          const SizedBox(height: 8),
          Text('Uống nước, uống thuốc… nên tạo thành thói quen để được nhắc và tính chuỗi.',
              style: AppText.caption.copyWith(color: c.textMuted)),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.label, required this.value, this.note});
  final String label;
  final String value;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: AppText.caption.copyWith(color: c.textMuted)),
        Text(value, style: AppText.title.copyWith(color: c.text)),
        if (note != null) Text(note!, style: AppText.caption.copyWith(color: c.textMuted)),
      ]),
    );
  }
}

/// One series over time: 2px line, 8px dots, min/max labels only.
class ValueLineChart extends StatelessWidget {
  const ValueLineChart({super.key, required this.points, required this.unit});
  final List<(DateTime, double)> points;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (points.length < 2) {
      return SizedBox(height: 60, child: Center(child: Text('Cần ít nhất 2 lần ghi để vẽ xu hướng', style: AppText.caption.copyWith(color: c.textMuted))));
    }
    final lo = points.map((p) => p.$2).reduce((a, b) => a < b ? a : b);
    final hi = points.map((p) => p.$2).reduce((a, b) => a > b ? a : b);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Cao nhất ${_num(hi)} · thấp nhất ${_num(lo)} $unit', style: AppText.caption.copyWith(color: c.textMuted)),
      const SizedBox(height: 8),
      Semantics(
        label: 'Biểu đồ ${points.length} lần ghi, từ ${_num(points.first.$2)} đến ${_num(points.last.$2)} $unit',
        child: CustomPaint(
          size: const Size(double.infinity, 120),
          painter: _LinePainter(points: points, lo: lo, hi: hi, line: c.primary, grid: c.border, surface: c.surface),
        ),
      ),
      const SizedBox(height: 4),
      Row(children: [
        Text(formatDayLabel(points.first.$1), style: AppText.caption.copyWith(color: c.textMuted)),
        const Spacer(),
        Text(formatDayLabel(points.last.$1), style: AppText.caption.copyWith(color: c.textMuted)),
      ]),
    ]);
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter({required this.points, required this.lo, required this.hi, required this.line, required this.grid, required this.surface});
  final List<(DateTime, double)> points;
  final double lo, hi;
  final Color line, grid, surface;

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 8.0;
    final t0 = points.first.$1.millisecondsSinceEpoch.toDouble();
    final span = (points.last.$1.millisecondsSinceEpoch - t0).toDouble();
    final range = hi - lo == 0 ? 1 : hi - lo;
    Offset at((DateTime, double) p) => Offset(
          span == 0 ? size.width / 2 : (p.$1.millisecondsSinceEpoch - t0) / span * size.width,
          pad + (size.height - 2 * pad) * (1 - (p.$2 - lo) / range),
        );
    final g = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (final y in [pad, size.height / 2, size.height - pad]) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), g);
    }
    final path = Path()..moveTo(at(points.first).dx, at(points.first).dy);
    for (final p in points.skip(1)) {
      path.lineTo(at(p).dx, at(p).dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
    for (final p in points) {
      canvas.drawCircle(at(p), 6, Paint()..color = surface);
      canvas.drawCircle(at(p), 4, Paint()..color = line);
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.points != points || old.line != line;
}
