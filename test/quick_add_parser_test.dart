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

    test('weekday in words (voice input)', () {
      // Wednesday 2 Dec → next Tuesday is 8 Dec, next Monday 7 Dec.
      final r = parser.parse('đi bơi thứ ba') as TaskInput;
      expect(r.title, 'Đi bơi');
      expect(r.due, DateTime(2026, 12, 8));
      expect((parser.parse('họp Thứ Hai 9h') as TaskInput).due, DateTime(2026, 12, 7, 9));
      expect((parser.parse('đá bóng thứ bảy') as TaskInput).due, DateTime(2026, 12, 5));
      expect((parser.parse('nộp bài thứ tư') as TaskInput).due, DateTime(2026, 12, 9));
    });

    test('weekday + "tuần sau" = that day of next week', () {
      // Wednesday 2 Dec → next week is Mon 7 … Sun 13 Dec.
      final r = parser.parse('họp thứ 3 tuần sau') as TaskInput;
      expect(r.title, 'Họp');
      expect(r.due, DateTime(2026, 12, 8));
      expect((parser.parse('nộp bài T6 tuần sau 9h') as TaskInput).due, DateTime(2026, 12, 11, 9));
      expect((parser.parse('đi bơi thứ ba tuần tới') as TaskInput).due, DateTime(2026, 12, 8));
      expect((parser.parse('dọn nhà tuần sau CN') as TaskInput).due, DateTime(2026, 12, 13));
      final alone = parser.parse('khám răng tuần sau') as TaskInput;
      expect([alone.title, alone.due], ['Khám răng', DateTime(2026, 12, 7)]);
    });

    test('tuần này / tuần kia / tuần sau nữa with or without a weekday', () {
      // Wednesday 2 Dec: this week Mon 30 Nov…, week after next Mon 14 Dec.
      expect((parser.parse('họp thứ 6 tuần này') as TaskInput).due, DateTime(2026, 12, 4));
      expect((parser.parse('dọn nhà tuần này') as TaskInput).due, DateTime(2026, 12, 2));
      final r = parser.parse('họp thứ 3 tuần kia') as TaskInput;
      expect([r.title, r.due], ['Họp', DateTime(2026, 12, 15)]);
      expect((parser.parse('khám răng thứ năm tuần sau nữa 8h') as TaskInput).due, DateTime(2026, 12, 17, 8));
      expect((parser.parse('du lịch tuần kia') as TaskInput).due, DateTime(2026, 12, 14));
      expect((parser.parse('đá bóng T7 Tuần Tới') as TaskInput).due, DateTime(2026, 12, 12));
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

    test('@account anywhere in the note', () {
      final r = parser.parse('-50k grab @momo về nhà') as TxnInput;
      expect(r.amount, -50000);
      expect(r.account, 'momo');
      expect(r.note, 'grab về nhà');
      expect((parser.parse('-50k grab') as TxnInput).account, isNull);
    });

    test('thousands separators vs decimals', () {
      expect((parser.parse('-45.000 phở') as TxnInput).amount, -45000);
      expect((parser.parse('+1.500.000đ lương') as TxnInput).amount, 1500000);
      expect((parser.parse('-2.5k trà đá') as TxnInput).amount, -2500);
    });

    test('spoken form (voice)', () {
      final a = parser.parse('chi 45 nghìn ăn trưa') as TxnInput;
      expect([a.amount, a.note], [-45000, 'ăn trưa']);
      final b = parser.parse('Thu 15 triệu lương') as TxnInput;
      expect(b.amount, 15000000);
      expect((parser.parse('trả 120.000 đồng tiền điện') as TxnInput).amount, -120000);
    });

    test('spoken prefix without money stays a task', () {
      expect(parser.parse('thu 2 cái áo'), isA<TaskInput>());
      expect(parser.parse('chi tiết báo cáo'), isA<TaskInput>());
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
