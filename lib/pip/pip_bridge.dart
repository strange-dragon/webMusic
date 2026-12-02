// The thin layer over web/pip.js.
//
// The window itself, its styles and its animation are all JavaScript — see
// that file for why. Everything here is defensive: the window can be closed by
// the user at any moment, and Chromium throws when its document is touched
// afterwards.

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

class PipBridge {
  /// Holds the converted callback. A local `toJS` function is collectable, and
  /// the JS side would then call a freed function — so this must stay a field.
  JSExportedDartFunction? _callback;

  JSObject? _api() {
    try {
      final v = globalContext.getProperty<JSAny?>('ypmPip'.toJS);
      if (v == null || !v.isA<JSObject>()) return null;
      return v as JSObject;
    } catch (_) {
      return null;
    }
  }

  bool _call(String method) {
    final api = _api();
    if (api == null) return false;
    try {
      return (api.callMethod<JSBoolean>(method.toJS)).toDart;
    } catch (_) {
      return false;
    }
  }

  /// True when the browser has Document Picture-in-Picture (Chromium 116+ over
  /// https or localhost). False still works: the script falls back to a popup.
  bool get available => _call('available');

  bool get isOpen => _call('isOpen');

  void setHandler(void Function(String message) handler) {
    final api = _api();
    if (api == null) return;
    final cb = _callback ??= ((JSString raw) => handler(raw.toDart)).toJS;
    try {
      api.callMethod<JSAny?>('setHandlers'.toJS, cb);
    } catch (_) {}
  }

  /// Must be called straight from a click handler: the browser ties the user
  /// activation to the task, so an await before this loses it.
  void open() {
    final api = _api();
    if (api == null) return;
    try {
      api.callMethod<JSAny?>('open'.toJS);
    } catch (_) {}
  }

  void close() {
    final api = _api();
    if (api == null) return;
    try {
      api.callMethod<JSAny?>('close'.toJS);
    } catch (_) {}
  }

  void update(String json) {
    final api = _api();
    if (api == null) return;
    try {
      api.callMethod<JSAny?>('update'.toJS, json.toJS);
    } catch (_) {}
  }

  /// Mounts the same UI inside the page; used to check the look without a real
  /// PiP window (?pipPreview=1).
  void preview() {
    final api = _api();
    if (api == null) return;
    try {
      api.callMethod<JSAny?>('preview'.toJS);
    } catch (_) {}
  }
}
