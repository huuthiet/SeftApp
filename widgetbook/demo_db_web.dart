import 'package:drift/drift.dart';
import 'package:drift/wasm.dart';
import 'package:sqlite3/wasm.dart';

WasmSqlite3? _sqlite3;

/// A fresh database that lives only while the page is open: nothing is
/// written to the browser, and a reload starts again from the demo data.
Future<QueryExecutor> memoryExecutor() async {
  var sqlite3 = _sqlite3;
  if (sqlite3 == null) {
    sqlite3 = await WasmSqlite3.loadFromUrl(Uri.parse('sqlite3.wasm'));
    sqlite3.registerVirtualFileSystem(InMemoryFileSystem(), makeDefault: true);
    _sqlite3 = sqlite3;
  }
  return WasmDatabase.inMemory(sqlite3);
}
