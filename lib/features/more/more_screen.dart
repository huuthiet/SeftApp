import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/responsive.dart';
import '../../data/providers.dart';

/// Hub for everything beyond the four tabs.
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final behind = ref.watch(goalProgressProvider).where((p) => !p.goal.archived && (p.behind || p.overdue)).length;
    final notes = ref.watch(notesProvider).value?.length ?? 0;
    final items = <(IconData, String, String, String?)>[
      (Icons.calendar_month_outlined, 'Lịch', '/calendar', 'Sự kiện, việc, hoá đơn'),
      (Icons.flag_outlined, 'Mục tiêu', '/goals', behind > 0 ? '$behind mục tiêu đang chậm' : 'Đo bằng thói quen, việc, tiền'),
      (Icons.auto_stories_outlined, 'Nhật ký', '/journal', 'Tâm trạng, năng lượng, biết ơn'),
      (Icons.menu_book_outlined, 'Ghi chú', '/notes', notes > 0 ? '$notes ghi chú' : 'Markdown, tag, ghim'),
      (Icons.rate_review_outlined, 'Review', '/review', 'Nhìn lại tuần / tháng'),
      (Icons.insights_outlined, 'Thống kê', '/insights', 'Tâm trạng & thói quen, năm của tôi'),
      (Icons.settings_outlined, 'Cài đặt', '/settings', null),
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
