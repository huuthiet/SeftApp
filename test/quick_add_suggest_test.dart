import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seft_app/core/utils/text.dart';
import 'package:seft_app/data/models.dart';
import 'package:seft_app/features/quick_add/quick_add_suggest.dart';

Habit _habit(int id, String name, {bool done = false, bool archived = false}) => Habit(
      id: id,
      name: name,
      iconKey: 'check',
      icon: Icons.check,
      target: 1,
      unit: '',
      createdAt: DateTime(2026),
      logs: const {},
      value: done ? 1 : 0,
      streak: 0,
      bestStreak: 0,
      week: const [],
      schedule: HabitSchedule.parse(null),
      archived: archived,
    );

void main() {
  const accounts = [
    Account(id: 1, name: 'Tiền mặt', balance: 0),
    Account(id: 2, name: 'Ngân hàng', balance: 0),
    Account(id: 3, name: 'Ví điện tử', balance: 0),
    Account(id: 4, name: 'MoMo', balance: 0),
  ];

  group('text folding', () {
    test('removes Vietnamese diacritics', () {
      expect(foldVi('Đọc Sách'), 'doc sach');
      expect(compactVi('Ví điện-tử'), 'vidientu');
      expect(initialsVi('Ví điện tử'), 'vdt');
    });

    test('handles decomposed (NFD) input', () => expect(foldVi('Ví'), 'vi'));
  });

  group('matchAccount', () {
    test('exact, initials, prefix, contains — accent-insensitive', () {
      expect(matchAccount('momo', accounts)?.id, 4);
      expect(matchAccount('vdt', accounts)?.id, 3);
      expect(matchAccount('tien-mat', accounts)?.id, 1);
      expect(matchAccount('ví-điện-tử', accounts)?.id, 3);
      expect(matchAccount('ngan', accounts)?.id, 2);
      expect(matchAccount('hang', accounts)?.id, 2);
      expect(matchAccount('zalopay', accounts), isNull);
    });
  });

  group('suggest', () {
    test('#tag completes from used tags', () {
      const text = 'họp #wo';
      final s = suggest(text, text.length, tags: ['work', 'gia-đình', 'workout']);
      expect(s.map((x) => x.label), ['#work', '#workout']);
      expect(s.first.applyTo(text), ('họp #work ', 10));
    });

    test('tag in the middle keeps the text after it', () {
      const text = 'họp #gi mai';
      final s = suggest(text, 7, tags: ['gia-đình']);
      expect(s.single.applyTo(text), ('họp #gia-đình mai', 14));
    });

    test('@account completes to a token the parser resolves', () {
      const text = '-50k grab @vi';
      final s = suggest(text, text.length, accounts: accounts);
      expect(s.single.label, 'Ví điện tử');
      final (out, _) = s.single.applyTo(text);
      expect(out, '-50k grab @ví-điện-tử ');
      expect(matchAccount('ví-điện-tử', accounts)?.id, 3);
    });

    test('habit names after "xong", not-done first, active only', () {
      final habits = [
        _habit(1, 'Đọc sách', done: true),
        _habit(2, 'Đi bộ'),
        _habit(3, 'Uống nước'),
        _habit(4, 'Đàn guitar', archived: true),
      ];
      expect(suggest('xong d', 6, habits: habits).map((s) => s.label), ['Đi bộ', 'Đọc sách']);
      final s = suggest('xong doc', 8, habits: habits).single;
      expect(s.applyTo('xong doc'), ('xong Đọc sách', 13));
      expect(suggest('xong Đọc sách', 13, habits: habits), isEmpty); // already complete
    });

    test('plain words get no suggestions', () {
      expect(suggest('mua sữa', 7, tags: ['work']), isEmpty);
      expect(suggest('', 0, tags: ['work']), isEmpty);
    });
  });

  test('matchHabit prefers exact names', () {
    final habits = [_habit(1, 'Đọc sách tiếng Anh'), _habit(2, 'Đọc sách')];
    expect(matchHabit('doc sach', habits)?.id, 2);
    expect(matchHabit('tiếng anh', habits)?.id, 1);
    expect(matchHabit('chạy bộ', habits), isNull);
  });
}
