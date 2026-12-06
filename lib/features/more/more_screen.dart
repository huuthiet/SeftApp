import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/responsive.dart';
import '../../data/phase3.dart';
import '../../data/providers.dart';
import '../../data/settings.dart';

/// Hub for everything beyond the four tabs.
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final behind = ref.watch(goalProgressProvider).where((p) => !p.goal.archived && (p.behind || p.overdue)).length;
    final notes = ref.watch(notesProvider).value?.length ?? 0;
    final settings = ref.watch(settingsProvider);
    final focusToday = FocusStats.perDay(ref.watch(focusSessionsProvider).value ?? const [], DateTime.now(), days: 1).single;
    final items = <(IconData, String, String, String?)>[
      (Icons.calendar_month_outlined, 'Lịch', '/calendar', 'Sự kiện, việc, hoá đơn'),
      (Icons.flag_outlined, 'Mục tiêu', '/goals', behind > 0 ? '$behind mục tiêu đang chậm' : 'Đo bằng thói quen, việc, tiền'),
      (Icons.auto_stories_outlined, 'Nhật ký', '/journal', 'Tâm trạng, năng lượng, biết ơn'),
      (Icons.menu_book_outlined, 'Ghi chú', '/notes', notes > 0 ? '$notes ghi chú' : 'Markdown, tag, ghim'),
      (Icons.rate_review_outlined, 'Review', '/review', 'Nhìn lại tuần / tháng'),
      (Icons.insights_outlined, 'Thống kê', '/insights', 'Tâm trạng & thói quen, năm của tôi'),
      (Icons.timer_outlined, 'Tập trung', '/focus', focusToday > 0 ? 'Hôm nay $focusToday phút' : 'Pomodoro gắn với việc'),
      if (settings.gamification)
        (Icons.emoji_events_outlined, 'Thành tích', '/achievements', 'Cấp ${ref.watch(progressionProvider).level} · huy hiệu'),
      for (final m in AppModule.values)
        if (settings.hasModule(m.id)) (moduleIcon(m), m.label, m.route, m.description),
      (Icons.settings_outlined, 'Cài đặt', '/settings', settings.modules.isEmpty ? 'Bật thêm module: gym, sách, xe…' : null),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Tất cả')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          AdaptiveGrid(minTileWidth: 150, spacing: 10, children: [
            for (final (icon, label, route, note) in items)
              AppCard(
                onTap: () => context.push(route),
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  IconBadge(icon: icon, color: c.primary, background: c.primarySoft, size: 38),
                  const SizedBox(height: 10),
                  Text(label, style: AppText.bodyMedium.copyWith(color: c.text)),
                  if (note != null) Text(note, maxLines: 2, style: AppText.caption.copyWith(color: c.textMuted)),
                ]),
              ),
          ]),
        ],
      ),
    );
  }
}

IconData moduleIcon(AppModule m) => switch (m) {
      AppModule.health => Icons.monitor_heart_outlined,
      AppModule.gym => Icons.fitness_center_rounded,
      AppModule.flashcards => Icons.style_outlined,
      AppModule.books => Icons.menu_book_rounded,
      AppModule.shopping => Icons.shopping_basket_outlined,
      AppModule.vehicle => Icons.two_wheeler_rounded,
      AppModule.split => Icons.groups_outlined,
      AppModule.jira => Icons.view_kanban_outlined,
    };
