# seft_app

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Widgetbook (xem giao diện không cần chạy cả app)

Mọi trang của app, với dữ liệu mẫu hoặc dữ liệu trống, trong khung điện thoại /
máy tính bảng, sáng / tối, đổi cỡ chữ:

```
flutter run -d chrome -t widgetbook/main.dart
```

- Cây bên trái: **Trang** → nhóm (Việc, Thói quen, Tài chính…) → trang → biến thể.
- Tab **Knobs**: bật "Dữ liệu trống" để xem như lúc mới cài app.
- Tab **Addons**: chọn máy (iPhone 13, iPhone SE, Galaxy S20, A50, iPad), giao diện Sáng / Tối, cỡ chữ, phóng to, Inspector.
- Trong khung, bấm như app thật (mở trang, quay lại, chuyển tab, sheet…). Dữ liệu chỉ nằm trong bộ nhớ: tải lại là về dữ liệu mẫu ban đầu.
- Bản web để gửi người khác xem: `flutter build web -t widgetbook/main.dart -o build/widgetbook` rồi đưa thư mục `build/widgetbook` lên host tĩnh bất kỳ.
- Thêm trang mới vào router thì thêm vào `widgetbook/pages.dart` (test `widgetbook_test.dart` sẽ báo nếu quên).
