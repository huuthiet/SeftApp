import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/responsive.dart';
import '../../data/db/database.dart';
import '../../data/models.dart';
import '../../data/phase3.dart';
import '../../data/providers.dart';
import '../../data/repositories/phase3_repository.dart';

final _vehiclesProvider = StreamProvider<List<VehicleRow>>((ref) => ref.watch(vehicleRepositoryProvider).watchVehicles());
final _logsProvider = StreamProvider.family<List<VehicleLogRow>, int>((ref, id) => ref.watch(vehicleRepositoryProvider).watchLogs(id));

/// Vehicle costs: fuel / service / other. Each log also records an expense.
class VehicleScreen extends ConsumerStatefulWidget {
  const VehicleScreen({super.key});

  @override
  ConsumerState<VehicleScreen> createState() => _VehicleScreenState();
}

class _VehicleScreenState extends ConsumerState<VehicleScreen> {
  int? _vehicleId;

  Future<void> _addVehicle() async {
    final ctl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Thêm xe'),
        content: TextField(controller: ctl, autofocus: true, decoration: const InputDecoration(hintText: 'vd: Vision, Xe ô tô')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(context, ctl.text.trim()), child: const Text('Thêm')),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) {
      final id = await ref.read(vehicleRepositoryProvider).addVehicle(name);
      setState(() => _vehicleId = id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final vehicles = ref.watch(_vehiclesProvider).value ?? const <VehicleRow>[];
    final v = vehicles.where((x) => x.id == _vehicleId).firstOrNull ?? vehicles.firstOrNull;
    final logs = v == null ? const <VehicleLogRow>[] : (ref.watch(_logsProvider(v.id)).value ?? const <VehicleLogRow>[]);
    final stats = FuelStats.of(VehicleRepository.fuelLogs(logs));
    final yearCost = logs.where((l) => l.day.year == DateTime.now().year).fold<int>(0, (s, l) => s + l.cost);
    final lastOdo = logs.where((l) => l.odometer != null).map((l) => l.odometer!).fold<int?>(null, (m, x) => m == null || x > m ? x : m);
    final dueService = logs.where((l) => l.kind == 'service').firstOrNull;

    return Scaffold(
      appBar: AppBar(title: const Text('Xe')),
      floatingActionButton: v == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                builder: (_) => _LogSheet(vehicle: v, lastOdometer: lastOdo),
              ),
              icon: const Icon(Icons.local_gas_station_outlined),
              label: const Text('Ghi chi phí'),
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        children: [
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final x in vehicles)
              ChoiceChip(label: Text(x.name), selected: x.id == v?.id, onSelected: (_) => setState(() => _vehicleId = x.id)),
            ActionChip(avatar: const Icon(Icons.add_rounded, size: 16), label: const Text('Xe'), onPressed: _addVehicle),
          ]),
          const SizedBox(height: 12),
          if (v == null)
            EmptyState(
              icon: Icons.two_wheeler_rounded,
              title: 'Chưa có xe',
              message: 'Thêm xe để ghi đổ xăng, bảo dưỡng — mỗi lần ghi tự thành một khoản chi "Đi lại".',
              actionLabel: 'Thêm xe',
              onAction: _addVehicle,
            )
          else ...[
            AdaptiveGrid(minTileWidth: 130, children: [
              _Tile(label: 'Chi năm nay', value: formatVnd(yearCost)),
              _Tile(
                label: 'Tiêu hao',
                value: stats.litersPer100km == null ? '—' : '${stats.litersPer100km!.toStringAsFixed(1).replaceAll('.', ',')} L/100km',
                note: stats.costPerKm == null ? 'Cần ≥ 2 lần đổ xăng có số km' : '${formatVnd(stats.costPerKm!.round())}/km',
              ),
              _Tile(label: 'Số km', value: lastOdo == null ? '—' : '$lastOdo km', note: dueService == null ? null : 'Bảo dưỡng gần nhất ${formatDayInSentence(dueService.day)}'),
            ]),
            const SizedBox(height: 16),
            const SectionHeader(title: 'Lịch sử'),
            if (logs.isEmpty) const EmptyState(compact: true, icon: Icons.receipt_long_outlined, title: 'Chưa ghi lần nào'),
            if (logs.isNotEmpty)
              AppCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(children: [
                  for (final l in logs)
                    ListTile(
                      leading: Icon(
                        switch (l.kind) { 'fuel' => Icons.local_gas_station_outlined, 'service' => Icons.build_outlined, _ => Icons.receipt_outlined },
                        color: c.primary,
                      ),
                      title: Text(VehicleRepository.kindLabels[l.kind] ?? l.kind, style: AppText.body.copyWith(color: c.text)),
                      subtitle: Text(
                        [
                          formatDayLabel(l.day),
                          if (l.odometer != null) '${l.odometer} km',
                          if (l.liters != null) '${l.liters!.toStringAsFixed(1).replaceAll('.', ',')} L',
                          if (l.note != null && l.note!.isNotEmpty) l.note!,
                        ].join(' · '),
                        style: AppText.caption.copyWith(color: c.textMuted),
                      ),
                      trailing: Text(formatVnd(l.cost), style: AppText.label.copyWith(color: c.text)),
                      onLongPress: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: const Text('Xoá lần ghi này?'),
                            content: const Text('Khoản chi đã ghi vào Tài chính cũng bị xoá.'),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Huỷ')),
                              FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Xoá')),
                            ],
                          ),
                        );
                        if (ok == true) await ref.read(vehicleRepositoryProvider).deleteLog(l);
                      },
                    ),
                ]),
              ),
            const SizedBox(height: 8),
            Text('Nhấn giữ để xoá. Đổ đầy bình mỗi lần và ghi số km để tính tiêu hao chính xác.',
                style: AppText.caption.copyWith(color: c.textMuted)),
          ],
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
        Text(value, style: AppText.headline.copyWith(color: c.text)),
        if (note != null) Text(note!, style: AppText.caption.copyWith(color: c.textMuted)),
      ]),
    );
  }
}

class _LogSheet extends ConsumerStatefulWidget {
  const _LogSheet({required this.vehicle, this.lastOdometer});
  final VehicleRow vehicle;
  final int? lastOdometer;

  @override
  ConsumerState<_LogSheet> createState() => _LogSheetState();
}

class _LogSheetState extends ConsumerState<_LogSheet> {
  String _kind = 'fuel';
  final _cost = TextEditingController();
  final _odo = TextEditingController();
  final _liters = TextEditingController();
  final _note = TextEditingController();
  int? _accountId;
  bool _expense = true;

  int get _amount => parseMoney(_cost.text);

  Future<void> _save() async {
    await ref.read(vehicleRepositoryProvider).addLog(
          vehicleId: widget.vehicle.id,
          kind: _kind,
          day: today(),
          cost: _amount,
          odometer: int.tryParse(_odo.text),
          liters: double.tryParse(_liters.text.replaceAll(',', '.')),
          note: _note.text.trim().isEmpty ? null : _note.text.trim(),
          accountId: _accountId,
          recordExpense: _expense,
        );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${widget.vehicle.name} · hôm nay', style: AppText.title.copyWith(color: c.text)),
          const SizedBox(height: 10),
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: [for (final e in VehicleRepository.kindLabels.entries) ButtonSegment(value: e.key, label: Text(e.value))],
            selected: {_kind},
            onSelectionChanged: (v) => setState(() => _kind = v.first),
          ),
          TextField(
            controller: _cost,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Số tiền', hintText: 'vd 80000 hoặc 80k'),
          ),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _odo,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(labelText: 'Số km (odo)', hintText: widget.lastOdometer == null ? null : '> ${widget.lastOdometer}'),
              ),
            ),
            if (_kind == 'fuel') ...[
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _liters,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Số lít'),
                ),
              ),
            ],
          ]),
          TextField(controller: _note, decoration: const InputDecoration(labelText: 'Ghi chú (thay nhớt, lốp…)')),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Ghi vào Tài chính'),
            value: _expense,
            onChanged: (v) => setState(() => _expense = v),
          ),
          if (_expense && accounts.isNotEmpty)
            DropdownButtonFormField<int?>(
              isExpanded: true,
              initialValue: _accountId,
              decoration: const InputDecoration(labelText: 'Tài khoản'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Mặc định')),
                for (final a in accounts) DropdownMenuItem(value: a.id, child: Text(a.name)),
              ],
              onChanged: (v) => setState(() => _accountId = v),
            ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _amount <= 0 ? null : _save, child: Text('Lưu ${_amount > 0 ? formatVnd(_amount) : ''}')),
        ]),
      ),
    );
  }
}
