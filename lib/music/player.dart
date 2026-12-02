// Platform-selected playback engine.
//
// Browser builds use the Web Audio implementation. VM tests and other
// non-browser targets use a no-op implementation without JS interop imports.
export 'player_stub.dart'
    if (dart.library.js_interop) 'player_web.dart';
