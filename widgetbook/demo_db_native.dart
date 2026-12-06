import 'package:drift/drift.dart';
import 'package:drift/native.dart';

/// A fresh database that lives only while Widgetbook runs.
Future<QueryExecutor> memoryExecutor() async => NativeDatabase.memory();
