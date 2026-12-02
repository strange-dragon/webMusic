// Platform-selected system helpers.
export 'system_stub.dart'
    if (dart.library.js_interop) 'system_web.dart';
