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

/// Level, XP and badges. Optional: turned off in Settings.
class AchievementsScreen extends ConsumerWidget {
  const AchievementsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    if (!ref.watch(settingsProvider.select((s) => s.gamification))) {
      return Scaffold(
        appBar: AppBar(title: const Text('Thành tích')),
        body: EmptyState(
          icon: Icons.emoji_events_outlined,
          title: 'Thành tích đang tắt',
          message: 'Bật lại trong Cài đặt → Thành tích.',
          actionLabel: 'Mở Cài đặt',
          onAction: () => context.push('/settings'),
        ),
      );
    }
    final p = ref.watch(progressionProvider);
    final earned = p.badges.where((b) => b.earned).toList();
    final next = p.badges.where((b) => !b.earned).toList()..sort((a, b) => b.ratio.compareTo(a.ratio));

    return Scaffold(
      appBar: AppBar(title: const Text('Thành tích')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: c.primary, borderRadius: BorderRadius.circular(AppRadius.lg)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Cấp ${p.level}', style: AppText.display.copyWith(color: c.onPrimary)),
              Text('${p.xp} XP · còn ${p.levelEnd - p.xp} XP lên cấp ${p.level + 1}',
                  style: AppText.label.copyWith(color: c.onPrimary.withValues(alpha: 0.85))),
              const SizedBox(height: 12),
              AppProgressBar(value: p.levelRatio, height: 8, color: c.onPrimary, track: c.onPrimary.withValues(alpha: 0.25)),
            ]),
          ),
          const SizedBox(height: 20),
          const SectionHeader(title: 'XP từ đâu'),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(children: [
              for (final s in p.sources)
                ListTile(
                  dense: true,
                  title: Text(s.label, style: AppText.body.copyWith(color: c.text)),
                  subtitle: Text('${s.count}', style: AppText.caption.copyWith(color: c.textMuted)),
                  trailing: Text('+${s.xp}', style: AppText.label.copyWith(color: c.text)),
                ),
            ]),
          ),
          const SizedBox(height: 6),
          Text(
            'Việc +${Progression.taskXp} · việc con +${Progression.subtaskXp} · thói quen +${Progression.habitXp}/lần · '
            'tập trung +1/5 phút · nhật ký +${Progression.journalXp}/ngày · mục tiêu +${Progression.goalXp}',
            style: AppText.caption.copyWith(color: c.textMuted),
          ),
          const SizedBox(height: 20),
          SectionHeader(title: 'Huy hiệu', count: '${earned.length}/${p.badges.length}'),
          AdaptiveGrid(minTileWidth: 150, children: [for (final b in [...earned, ...next]) _BadgeTile(badge: b)]),
        ],
      ),
    );
  }
}

class _BadgeTile extends StatelessWidget {
  const _BadgeTile({required this.badge});
  final AchievementBadge badge;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final b = badge;
    // Earned badges are tinted by tier; locked ones stay gray with progress.
    final tint = !b.earned ? c.textMuted : [c.warning, c.primary, c.success, c.danger][b.tier.clamp(0, 3)];
    final icon = switch (b.id.split('-').first) {
      'streak' => Icons.local_fire_department_rounded,
      'tasks' => Icons.task_alt_rounded,
      'focus' => Icons.timer_rounded,
      'journal' => Icons.auto_stories_rounded,
      _ => Icons.emoji_events_rounded,
    };
    return Semantics(
      label: '${b.title}: ${b.earned ? 'đã đạt' : '${b.current} trên ${b.target}'}',
      child: AppCard(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, color: tint, size: 26),
            const Spacer(),
            if (b.earned) Icon(Icons.verified_rounded, size: 18, color: c.success),
          ]),
          const SizedBox(height: 8),
          Text(b.title, style: AppText.bodyMedium.copyWith(color: b.earned ? c.text : c.textMuted)),
          Text(b.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.caption.copyWith(color: c.textMuted)),
          if (!b.earned) ...[
            const SizedBox(height: 8),
            AppProgressBar(value: b.ratio, height: 5, color: c.textMuted),
            const SizedBox(height: 2),
            Text('${b.current}/${b.target}', style: AppText.caption.copyWith(color: c.textMuted)),
          ],
        ]),
      ),
    );
  }
}
