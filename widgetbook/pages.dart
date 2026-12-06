import 'package:widgetbook/widgetbook.dart';

import 'preview.dart';

/// One page of the app and the routes it is shown with ("variants").
class PageEntry {
  const PageEntry(this.name, this.variants);
  final String name;

  /// (use-case name, route).
  final List<(String, String)> variants;
}

class PageGroup {
  const PageGroup(this.name, this.pages);
  final String name;
  final List<PageEntry> pages;
}

String _todayIso() {
  final d = DateTime.now();
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// Every page that is in the app today, grouped like the app.
/// Ids (task 2, habit 1…) exist in the demo data.
List<PageGroup> pageGroups() => [
      const PageGroup('Hôm nay', [
        PageEntry('Hôm nay', [('Mặc định', '/today')]),
      ]),
      const PageGroup('Việc', [
        PageEntry('Danh sách việc', [('Mặc định', '/tasks')]),
        PageEntry('Chi tiết việc', [('Việc có việc con', '/task/2')]),
      ]),
      const PageGroup('Thói quen', [
        PageEntry('Danh sách thói quen', [('Mặc định', '/habits')]),
        PageEntry('Chi tiết thói quen', [('Mặc định', '/habit/1')]),
        PageEntry('Tạo / sửa thói quen', [('Tạo mới', '/habit/new'), ('Sửa', '/habit/1/edit')]),
      ]),
      const PageGroup('Tài chính', [
        PageEntry('Tổng quan tài chính', [('Mặc định', '/finance')]),
        PageEntry('Thêm giao dịch', [
          ('Khoản chi', '/txn/new'),
          ('Khoản thu', '/txn/new?type=income'),
          ('Chuyển tiền', '/txn/new?type=transfer'),
          ('Sửa giao dịch', '/txn/1'),
        ]),
        PageEntry('Giao dịch', [('Tất cả', '/finance/transactions')]),
        PageEntry('Tài khoản', [('Mặc định', '/finance/accounts')]),
        PageEntry('Danh mục & ngân sách', [('Mặc định', '/finance/categories')]),
        PageEntry('Khoản định kỳ', [('Mặc định', '/finance/recurring')]),
        PageEntry('Báo cáo', [('Mặc định', '/finance/report')]),
      ]),
      const PageGroup('Jira', [
        PageEntry('Board', [('Sprint đang chạy', '/jira')]),
        PageEntry('Chi tiết thẻ', [
          ('Mô tả có link, code · PR', '/jira/issue/CAF-480'),
          ('Có bình luận & @nhắc tên', '/jira/issue/CAF-481'),
          ('Bug: tệp đính kèm, liên kết', '/jira/issue/CAF-490'),
          ('Ghi giờ làm · PR đang mở', '/jira/issue/CAF-488'),
          ('Bug quá hạn', '/jira/issue/CAF-495'),
          ('Thuộc epic', '/jira/issue/CAF-497'),
          ('Việc con', '/jira/issue/CAF-520'),
        ]),
        PageEntry('Đăng nhập Jira', [('Mặc định', '/jira/login')]),
      ]),
      const PageGroup('Ghi chú', [
        PageEntry('Danh sách ghi chú', [('Mặc định', '/notes')]),
        PageEntry('Viết ghi chú', [('Ghi chú mới', '/note/new')]),
      ]),
      PageGroup('Kế hoạch', [
        const PageEntry('Lịch', [('Mặc định', '/calendar')]),
        const PageEntry('Mục tiêu', [('Danh sách', '/goals'), ('Mục tiêu mới', '/goal/new'), ('Sửa mục tiêu', '/goal/1')]),
        PageEntry('Nhật ký', [('Danh sách', '/journal'), ('Viết hôm nay', '/journal/${_todayIso()}')]),
        const PageEntry('Review', [('Tuần', '/review'), ('Tháng', '/review?kind=month')]),
        const PageEntry('Thống kê', [('Mặc định', '/insights')]),
      ]),
      const PageGroup('Tập trung & thành tích', [
        PageEntry('Tập trung', [('Mặc định', '/focus')]),
        PageEntry('Thành tích', [('Mặc định', '/achievements')]),
      ]),
      const PageGroup('Module', [
        PageEntry('Sức khoẻ', [('Mặc định', '/m/health')]),
        PageEntry('Gym', [('Mặc định', '/m/gym')]),
        PageEntry('Flashcard', [('Bộ thẻ', '/m/flashcards'), ('Một bộ', '/m/flashcards/1'), ('Ôn thẻ', '/m/flashcards/1/review')]),
        PageEntry('Đọc sách', [('Mặc định', '/m/books')]),
        PageEntry('Mua sắm', [('Mặc định', '/m/shopping')]),
        PageEntry('Xe', [('Mặc định', '/m/vehicle')]),
        PageEntry('Chia tiền', [('Các nhóm', '/m/split'), ('Một nhóm', '/m/split/1')]),
      ]),
      const PageGroup('Khác', [
        PageEntry('Tất cả', [('Mặc định', '/more')]),
        PageEntry('Cài đặt', [('Mặc định', '/settings')]),
      ]),
    ];

/// The "Trang" category of the Widgetbook tree.
WidgetbookCategory pagesCategory() => WidgetbookCategory(
      name: 'Trang',
      isInitiallyExpanded: true,
      children: [
        for (final g in pageGroups())
          WidgetbookFolder(
            name: g.name,
            children: [
              for (final p in g.pages)
                WidgetbookComponent(
                  name: p.name,
                  useCases: [
                    for (final (name, route) in p.variants)
                      WidgetbookUseCase(
                        name: name,
                        builder: (context) => PagePreview(
                          route: route,
                          empty: context.knobs.boolean(
                            label: 'Dữ liệu trống',
                            description: 'Như lúc mới cài app (không có dữ liệu mẫu)',
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
      ],
    );
