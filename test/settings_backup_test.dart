import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seft_app/data/backup.dart';
import 'package:seft_app/data/db/database.dart';
import 'package:seft_app/data/repositories/finance_repository.dart';
import 'package:seft_app/data/repositories/habit_repository.dart';
import 'package:seft_app/data/repositories/note_repository.dart';
import 'package:seft_app/data/repositories/task_repository.dart';
import 'package:seft_app/data/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('settings', () {
    test('PIN is stored salted & hashed, never in clear', () {
      final s = const AppSettings(biometric: true).withPin('123456');
      expect(s.lockEnabled, isTrue);
      expect(s.pinLength, 6);
      expect(s.checkPin('123456'), isTrue);
      expect(s.checkPin('654321'), isFalse);
      expect(jsonEncode(s.toJson()), isNot(contains('123456')));
      // Same PIN, new salt -> different hash.
      expect(const AppSettings().withPin('123456').pinHash, isNot(s.pinHash));

      final off = s.withPin(null);
      expect([off.lockEnabled, off.biometric, off.checkPin('123456')], [false, false, false]);
    });

    test('JSON round trip; unknown or broken values fall back to defaults', () {
      final s = const AppSettings(themeMode: ThemeMode.dark, notificationsEnabled: true, digestMinutes: 450).withPin('1234');
      final back = AppSettings.fromJson(jsonDecode(jsonEncode(s.toJson())) as Map<String, Object?>);
      expect(back.toJson(), s.toJson());
      final junk = AppSettings.fromJson({'themeMode': 'purple', 'digestMinutes': 'soon', 'taskReminders': false});
      expect([junk.themeMode, junk.digestMinutes, junk.taskReminders], [ThemeMode.system, 8 * 60, false]);
    });

    test('notifier persists to shared preferences', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
      addTearDown(container.dispose);
      await container.read(settingsProvider.notifier).update((s) => s.copyWith(billDaysBefore: 3));
      await container.read(settingsProvider.notifier).setPin('0000');

      final again = ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
      addTearDown(again.dispose);
      expect(again.read(settingsProvider).billDaysBefore, 3);
      expect(again.read(settingsProvider).checkPin('0000'), isTrue);
    });
  });

  group('backup', () {
    late AppDatabase db;
    setUp(() => db = AppDatabase(executor: NativeDatabase.memory()));
    tearDown(() => db.close());

    Future<void> fill(AppDatabase d) async {
      final tasks = TaskRepository(d);
      final parent = await tasks.add(title: 'Đi chợ', due: DateTime(2026, 12, 2), tags: ['nhà']);
      await tasks.addSubtask(parent, 'Sữa "tươi"');
      final habit = await HabitRepository(d).add(name: 'Đọc sách', reminderMinutes: 21 * 60);
      await HabitRepository(d).setValue(habit, DateTime(2026, 12, 2), 1);
      final fin = FinanceRepository(d);
      await fin.addTxn(amount: -45000, note: 'phở, bò', at: DateTime(2026, 12, 2, 12, 5));
      await fin.addTransfer(fromAccountId: 2, toAccountId: 1, amount: 500000, at: DateTime(2026, 12, 2, 13));
      await NoteRepository(d).add('Ý tưởng\nchi tiết');
    }

    test('export then restore reproduces every table', () async {
      await fill(db);
      final json = await BackupService(db).exportJson();

      final other = AppDatabase(executor: NativeDatabase.memory());
      addTearDown(other.close);
      await TaskRepository(other).add(title: 'Sẽ bị thay');
      final summary = await BackupService(other).restoreJson(json);
      expect(summary.count('tasks'), 2);
      expect(summary.count('notes'), 1);

      for (final t in BackupService.tables) {
        final a = await db.customSelect('SELECT * FROM $t ORDER BY rowid').get();
        final b = await other.customSelect('SELECT * FROM $t ORDER BY rowid').get();
        expect(b.map((r) => r.data), a.map((r) => r.data), reason: t);
      }
      // Typed reads still work after a raw restore.
      final sub = await (other.select(other.tasks)..where((t) => t.parentId.isNotNull())).getSingle();
      expect(sub.title, 'Sữa "tươi"');
      expect((await other.select(other.habits).getSingle()).reminderMinutes, 21 * 60);
    });

    test('restore notifies open streams', () async {
      final stream = TaskRepository(db).watchAll();
      final seen = <int>[];
      final sub = stream.listen((l) => seen.add(l.length));
      addTearDown(sub.cancel);
      await pumpEventQueue();

      final src = AppDatabase(executor: NativeDatabase.memory());
      addTearDown(src.close);
      await fill(src);
      await BackupService(db).restoreJson(await BackupService(src).exportJson());
      await pumpEventQueue();
      expect(seen.last, 1); // one top-level task
    });

    test('older backups without new columns still restore', () async {
      await fill(db);
      final data = jsonDecode(await BackupService(db).exportJson()) as Map<String, dynamic>;
      data['schemaVersion'] = 5;
      for (final h in data['tables']['habits'] as List) {
        (h as Map).remove('reminder_minutes');
      }
      (data['tables'] as Map).remove('notes');
      await BackupService(db).restoreJson(jsonEncode(data));
      expect((await db.select(db.habits).getSingle()).reminderMinutes, isNull);
      expect(await db.select(db.notes).get(), isEmpty);
    });

    test('invalid files are rejected without touching data', () async {
      await fill(db);
      final svc = BackupService(db);
      expect(() => svc.restoreJson('not json'), throwsA(isA<BackupException>()));
      expect(() => svc.restoreJson('{"format":"other"}'), throwsA(isA<BackupException>()));
      final future = jsonEncode({'format': BackupService.format, 'schemaVersion': 99, 'tables': {}});
      expect(() => svc.restoreJson(future), throwsA(isA<BackupException>()));
      final broken = jsonEncode({
        'format': BackupService.format,
        'schemaVersion': 6,
        'tables': {'tasks': 'oops'},
      });
      expect(() => svc.restoreJson(broken), throwsA(isA<BackupException>()));
      expect(await db.select(db.tasks).get(), hasLength(2));
    });

    test('transactions CSV', () async {
      await fill(db);
      final csv = await BackupService(db).exportTransactionsCsv();
      final lines = csv.trimRight().split(RegExp(r'\r?\n'));
      expect(lines.first, '﻿Ngày,Giờ,Loại,Số tiền,Tài khoản,Danh mục,Ghi chú');
      expect(lines[1], '2026-12-02,12:05,Chi,-45000,Tiền mặt,Ăn uống,"phở, bò"');
      expect(lines.sublist(2).map((l) => l.split(',').sublist(2, 5).join(',')), [
        'Chuyển khoản,-500000,Ngân hàng',
        'Chuyển khoản,500000,Tiền mặt',
      ]);
    });
  });
}
