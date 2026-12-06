// In-memory database for previews: wasm on web, native elsewhere.
export 'demo_db_native.dart' if (dart.library.js_interop) 'demo_db_web.dart';
