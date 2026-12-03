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
    'walk': Icons.directions_walk_rounded,
    'pill': Icons.medication_outlined,
    'write': Icons.edit_note_rounded,
    'language': Icons.translate_rounded,
    'code': Icons.code_rounded,
    'music': Icons.music_note_outlined,
    'clean': Icons.cleaning_services_outlined,
    'phone_off': Icons.phone_disabled_outlined,
    'plant': Icons.local_florist_outlined,
    'pray': Icons.volunteer_activism_outlined,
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
    'transfer': Icons.swap_horiz_rounded,
    'phone': Icons.smartphone_outlined,
    'pet': Icons.pets_outlined,
    'baby': Icons.child_care_outlined,
    'travel': Icons.flight_outlined,
    'sport': Icons.sports_soccer_outlined,
    'beauty': Icons.spa_outlined,
    'invest': Icons.trending_up_rounded,
    'insurance': Icons.shield_outlined,
    'tax': Icons.account_balance_outlined,
  };

  static IconData of(String? key) => icons[key] ?? Icons.circle_outlined;

  /// Icons offered in the category editor.
  static const categoryKeys = [
    'food', 'coffee', 'car', 'shopping', 'home', 'bill', 'health', 'education', //
    'phone', 'travel', 'sport', 'beauty', 'pet', 'baby', 'gift', 'insurance',
    'tax', 'work', 'savings', 'invest', 'other',
  ];

  /// Icons offered in the habit editor.
  static const habitKeys = [
    'check', 'water', 'activity', 'run', 'walk', 'book', 'write', 'language', //
    'meditate', 'sleep', 'sun', 'pill', 'food', 'health', 'code', 'music',
    'clean', 'phone_off', 'plant', 'savings', 'pray', 'education', 'home', 'coffee',
  ];
}
