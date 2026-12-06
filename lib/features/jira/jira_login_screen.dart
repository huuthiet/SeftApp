import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/responsive.dart';
import 'jira_controller.dart';
import 'jira_widgets.dart';

/// Connect a Jira account. "Đăng nhập bằng Atlassian" opens Atlassian's
/// sign-in page in a browser tab over the app (Custom Tab / Safari sheet):
/// the user picks Google, Microsoft… there, SeftApp never sees the password.
/// An API token is the fallback when the company blocks third-party apps.
class JiraLoginScreen extends ConsumerStatefulWidget {
  const JiraLoginScreen({super.key});

  @override
  ConsumerState<JiraLoginScreen> createState() => _JiraLoginScreenState();
}

class _JiraLoginScreenState extends ConsumerState<JiraLoginScreen> {
  var _busy = false;

  Future<void> _signIn() async {
    setState(() => _busy = true);
    final router = GoRouter.of(context);
    try {
      await ref.read(jiraSessionProvider.notifier).signIn();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    // Opened on its own (`/jira/login`): continue to the board.
    if (mounted && router.state.uri.path == '/jira/login') router.go('/jira');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final sample = ref.watch(jiraRepositoryProvider).isSample;
    Widget point(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: c.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: AppText.body.copyWith(color: c.text)),
          ),
        ],
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Jira')),
      body: MaxWidth(
        maxWidth: 520,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          children: [
            Center(
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(color: const Color(0xFF1868DB), borderRadius: BorderRadius.circular(AppRadius.xl)),
                child: const Icon(Icons.view_kanban_rounded, color: Colors.white, size: 38),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Kết nối Jira',
              textAlign: TextAlign.center,
              style: AppText.display.copyWith(color: c.text),
            ),
            const SizedBox(height: 6),
            Text(
              'Quản lý thẻ việc của nhóm ngay trong SeftApp, không cần mở web.',
              textAlign: TextAlign.center,
              style: AppText.body.copyWith(color: c.textMuted),
            ),
            const SizedBox(height: 24),
            point(Icons.view_column_outlined, 'Board theo đúng các cột của dự án, sprint đang chạy'),
            point(Icons.swap_horiz_rounded, 'Chuyển trạng thái, giao việc, bình luận, tạo thẻ'),
            point(Icons.filter_alt_outlined, 'Lọc theo người, tìm theo mã (vd 495) hoặc tiêu đề'),
            const SizedBox(height: 16),
            if (sample) const JiraSampleBanner(margin: EdgeInsets.only(bottom: 12)),
            FilledButton.icon(
              onPressed: _busy ? null : _signIn,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              icon: _busy
                  ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: c.onPrimary))
                  : const Icon(Icons.login_rounded),
              label: Text(_busy ? 'Đang mở trang đăng nhập…' : (sample ? 'Xem bằng dữ liệu mẫu' : 'Đăng nhập bằng Atlassian')),
            ),
            const SizedBox(height: 10),
            if (!sample)
              Text(
                'Mở trang đăng nhập của Atlassian trong trình duyệt. Bạn chọn tài khoản Google, Microsoft… như bình thường — SeftApp không thấy mật khẩu của bạn.',
                textAlign: TextAlign.center,
                style: AppText.caption.copyWith(color: c.textMuted),
              ),
            const SizedBox(height: 18),
            if (!sample) TextButton(onPressed: _busy ? null : () => _tokenSheet(context), child: const Text('Dùng API token thay thế')),
          ],
        ),
      ),
    );
  }

  Future<void> _tokenSheet(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) {
      final c = context.colors;
      return Padding(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Kết nối bằng API token', style: AppText.title.copyWith(color: c.text)),
              const SizedBox(height: 4),
              Text(
                'Tạo token ở id.atlassian.com → Bảo mật → API tokens. Dùng khi công ty chặn đăng nhập từ ứng dụng khác.',
                style: AppText.caption.copyWith(color: c.textMuted),
              ),
              const SizedBox(height: 14),
              TextField(
                decoration: InputDecoration(fillColor: c.bg, labelText: 'Địa chỉ Jira', hintText: 'tencongty.atlassian.net'),
              ),
              const SizedBox(height: 10),
              TextField(
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(fillColor: c.bg, labelText: 'Email đăng nhập'),
              ),
              const SizedBox(height: 10),
              TextField(
                obscureText: true,
                decoration: InputDecoration(fillColor: c.bg, labelText: 'API token'),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: () {
                  Navigator.pop(context);
                  _signIn();
                },
                child: const Text('Kết nối'),
              ),
            ],
          ),
        ),
      );
    },
  );
}
