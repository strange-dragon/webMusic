// Platform-selected virtual filesystem.
export 'vfs_stub.dart'
    if (dart.library.js_interop) 'vfs_web.dart';
