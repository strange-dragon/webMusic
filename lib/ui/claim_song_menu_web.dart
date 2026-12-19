import 'dart:js_interop';

@JS('webMusicHitSongMenu')
external set _hit(JSFunction probe);

bool _ready = false;
void installSongMenuHitTest(bool Function(double, double, int) hit) {
  if (_ready) return;
  _hit = ((double x, double y, int view) => hit(x, y, view)).toJS;
  _ready = true;
}
