import 'package:material_ui/material_ui.dart';

/// Icons are stored in the DB as string keys so the schema doesn't depend on
/// Flutter's IconData code points.
abstract final class IconRegistry {
  static const Map<String, IconData> icons = {
    // habits
    'check': Icons.check_circle_outline_rounded,
    'water': Icons.water_drop_outlined,
    'activity': Icons.monitor_heart_outlined,
    'book': Icons.menu_book_outlined,
    'sun': Icons.wb_sunny_outlined,
    'sleep': Icons.bedtime_outlined,
    'meditate': Icons.self_improvement_rounded,
    'run': Icons.directions_run_rounded,
    // finance
    'food': Icons.restaurant_outlined,
    'coffee': Icons.local_cafe_outlined,
    'car': Icons.directions_car_outlined,
    'shopping': Icons.shopping_bag_outlined,
    'home': Icons.home_outlined,
    'health': Icons.favorite_border_rounded,
    'education': Icons.school_outlined,
    'work': Icons.work_outline,
    'gift': Icons.card_giftcard_outlined,
    'savings': Icons.savings_outlined,
    'bill': Icons.receipt_long_outlined,
    'other': Icons.more_horiz_rounded,
  };

  static IconData of(String? key) => icons[key] ?? Icons.circle_outlined;
}
