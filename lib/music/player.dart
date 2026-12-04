// Platform-selected playback engine.
//
// Web keeps its Web Audio implementation. Native / Dart VM builds use the
// just_audio adapter; only targets without IO or browser audio use the stub.
export 'player_stub.dart'
    if (dart.library.io) 'player_native.dart'
    if (dart.library.js_interop) 'player_web.dart';
