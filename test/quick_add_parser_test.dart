import 'package:flutter_test/flutter_test.dart';
import 'package:seft_app/features/quick_add/quick_add_parser.dart';

void main() {
  // Wednesday 2 Dec 2026, 10:00
  final parser = QuickAddParser(clock: () => DateTime(2026, 12, 2, 10));

  group('task', () {
    test('date, time, tag, priority', () {
      final r = parser.parse('gọi mẹ mai 17h #gia-đình !2') as TaskInput;
      expect(r.title, 'Gọi mẹ');
      expect(r.due, DateTime(2026, 12, 3, 17));
      expect(r.hasTime, isTrue);
      expect(r.tags, ['gia-đình']);
      expect(r.priority, 2);
    });

    test('weekday + minutes', () {
      final r = parser.parse('họp T6 9h30 #work') as TaskInput;
      expect(r.title, 'Họp');
      expect(r.due, DateTime(2026, 12, 4, 9, 30));
    });

    test('afternoon period', () {
      final r = parser.parse('đón con 5h chiều') as TaskInput;
      expect(r.due, DateTime(2026, 12, 2, 17));
    });

    test('past time today rolls to tomorrow', () {
      final r = parser.parse('uống thuốc 8h') as TaskInput;
      expect(r.due, DateTime(2026, 12, 3, 8));
    });

    test('plain title', () {
      final r = parser.parse('mua sữa') as TaskInput;
      expect(r.title, 'Mua sữa');
      expect(r.due, isNull);
    });

    test('word "mai" inside another word is not a date', () {
      final r = parser.parse('gửi email cho sếp') as TaskInput;
      expect(r.due, isNull);
    });
  });

  group('transaction', () {
    test('expense with k', () {
      final r = parser.parse('-45k ăn trưa') as TxnInput;
      expect(r.amount, -45000);
      expect(r.note, 'ăn trưa');
    });

    test('income with tr and decimal', () {
      final r = parser.parse('+1,5tr thưởng') as TxnInput;
      expect(r.amount, 1500000);
    });
  });

  test('habit check', () {
    expect((parser.parse('xong đọc sách') as HabitCheckInput).name, 'đọc sách');
    expect((parser.parse('✓ uống nước') as HabitCheckInput).name, 'uống nước');
  });

  test('note', () {
    expect((parser.parse('note: ý tưởng app') as NoteInput).text, 'ý tưởng app');
  });

  test('empty', () => expect(parser.parse('   '), isA<EmptyInput>()));
}
