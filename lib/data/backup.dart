import 'dart:convert';

import 'package:drift/drift.dart';

import 'db/database.dart';

class BackupException implements Exception {
  const BackupException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Row counts of a backup, for the confirmation dialog.
class BackupSummary {
  const BackupSummary({required this.exportedAt, required this.counts, required this.schemaVersion});
  final DateTime? exportedAt;
  final Map<String, int> counts;
  final int schemaVersion;

  int count(String table) => counts[table] ?? 0;
}

/// Full JSON backup / restore of every table, plus a CSV of transactions.
///
/// Rows are copied as raw SQLite values, so a backup from an older schema
/// restores into a newer one (missing columns take their defaults).
class BackupService {
  BackupService(this._db);
  final AppDatabase _db;

  static const format = 'seftapp-backup';

  /// Parents before children (foreign keys).
  static const tables = [
    'accounts',
    'categories',
    'recurrings',
    'transactions',
    'tasks',
    'habits',
    'habit_logs',
    'notes',
    'goals',
    'daily_logs',
    'events',
    'reviews',
    'focus_sessions',
    'health_entries',
    'workouts',
    'workout_sets',
    'decks',
    'flashcards',
    'books',
    'shopping_items',
    'vehicles',
    'vehicle_logs',
    'split_groups',
    'split_expenses',
  ];

  Future<String> exportJson({DateTime? now}) async {
    final data = <String, Object?>{};
    for (final t in tables) {
      final rows = await _db.customSelect('SELECT * FROM $t ORDER BY rowid').get();
      data[t] = [for (final r in rows) r.data];
    }
    return const JsonEncoder.withIndent(' ').convert({
      'format': format,
      'schemaVersion': _db.schemaVersion,
      'exportedAt': (now ?? DateTime.now()).toIso8601String(),
      'tables': data,
    });
  }

  /// Validates [json] without changing anything.
  BackupSummary inspect(String json) {
    final (summary, _) = _parse(json);
    return summary;
  }

  /// Replaces all data with the backup. Throws [BackupException] (and
  /// changes nothing) when the file is not a valid backup.
  Future<BackupSummary> restoreJson(String json) async {
    final (summary, data) = _parse(json);
    await _db.transaction(() async {
      await _db.customStatement('PRAGMA defer_foreign_keys = ON');
      for (final t in tables.reversed) {
        await _db.customStatement('DELETE FROM $t');
      }
      for (final t in tables) {
        final columns = {
          for (final r in await _db.customSelect('PRAGMA table_info($t)').get()) r.read<String>('name'),
        };
        for (final row in data[t] ?? const <Map<String, Object?>>[]) {
          final keys = row.keys.where(columns.contains).toList();
          if (keys.isEmpty) continue;
          await _db.customInsert(
            'INSERT INTO $t (${keys.join(', ')}) VALUES (${List.filled(keys.length, '?').join(', ')})',
            variables: [for (final k in keys) _variable(row[k])],
          );
        }
      }
    });
    _db.markTablesUpdated(_db.allTables);
    return summary;
  }

  (BackupSummary, Map<String, List<Map<String, Object?>>>) _parse(String json) {
    Object? decoded;
    try {
      decoded = jsonDecode(json);
    } catch (_) {
      throw const BackupException('Tệp không phải JSON hợp lệ');
    }
    if (decoded is! Map || decoded['format'] != format || decoded['tables'] is! Map) {
      throw const BackupException('Đây không phải tệp sao lưu SeftApp');
    }
    final version = decoded['schemaVersion'];
    if (version is! int) throw const BackupException('Tệp sao lưu thiếu phiên bản');
    if (version > _db.schemaVersion) {
      throw const BackupException('Bản sao lưu từ phiên bản app mới hơn — hãy cập nhật app trước');
    }
    final rawTables = decoded['tables'] as Map;
    final data = <String, List<Map<String, Object?>>>{};
    for (final t in tables) {
      final rows = rawTables[t];
      if (rows == null) continue;
      if (rows is! List || rows.any((r) => r is! Map)) throw BackupException('Bảng "$t" bị hỏng');
      data[t] = [for (final r in rows) (r as Map).cast<String, Object?>()];
    }
    return (
      BackupSummary(
        exportedAt: DateTime.tryParse('${decoded['exportedAt']}'),
        counts: {for (final e in data.entries) e.key: e.value.length},
        schemaVersion: version,
      ),
      data,
    );
  }

  static Variable<Object> _variable(Object? v) => switch (v) {
        null => const Variable(null),
        int() => Variable<int>(v),
        double() => Variable<double>(v),
        bool() => Variable<bool>(v),
        String() => Variable<String>(v),
        _ => Variable<String>(jsonEncode(v)),
      };

  /// Transactions as CSV (UTF-8 with BOM so Excel shows Vietnamese).
  /// Transfers appear as two rows of type "Chuyển khoản".
  Future<String> exportTransactionsCsv() async {
    final rows = await _db.customSelect(
      'SELECT t.at, t.amount, t.note, t.transfer_id, a.name AS account, c.name AS category '
      'FROM transactions t JOIN accounts a ON a.id = t.account_id '
      'LEFT JOIN categories c ON c.id = t.category_id ORDER BY t.at, t.id',
      readsFrom: {_db.transactions, _db.accounts, _db.categories},
    ).get();
    final b = StringBuffer('﻿')..writeln('Ngày,Giờ,Loại,Số tiền,Tài khoản,Danh mục,Ghi chú');
    String two(int n) => n.toString().padLeft(2, '0');
    for (final r in rows) {
      final at = _db.typeMapping.read(DriftSqlType.dateTime, r.data['at'])!;
      final amount = r.read<int>('amount');
      final type = r.readNullable<int>('transfer_id') != null ? 'Chuyển khoản' : (amount < 0 ? 'Chi' : 'Thu');
      b.writeln([
        '${at.year}-${two(at.month)}-${two(at.day)}',
        '${two(at.hour)}:${two(at.minute)}',
        type,
        '$amount',
        r.read<String>('account'),
        r.readNullable<String>('category') ?? '',
        r.read<String>('note'),
      ].map(_csv).join(','));
    }
    return b.toString();
  }

  /// Quotes when needed; text starting like a formula gets a leading `'`
  /// so spreadsheets don't execute it (numbers stay numbers).
  static String _csv(String v) {
    if (RegExp(r'^-?\d+$').hasMatch(v)) return v;
    final s = v.startsWith(RegExp('[=+@-]')) ? "'$v" : v;
    return s.contains(RegExp('[",\n\r]')) ? '"${s.replaceAll('"', '""')}"' : s;
  }
}
