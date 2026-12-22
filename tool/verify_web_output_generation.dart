// Browser-only, no Flutter UI, network requests or audible playback. Compile
// with dart compile js; load the output as a script in a blank Chromium page.
// The document title becomes PASS or FAIL; mismatch details are in its body.
import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;
import 'package:ypm_core/ypm_core.dart';

import '../lib/music/player_web.dart';

@JS('AudioContext.prototype')
external JSObject get audioProto;
@JS('HTMLMediaElement.prototype')
external JSObject get mediaProto;
@JS('Object.defineProperty')
external JSObject defineProperty(
  JSObject target,
  JSString key,
  JSObject descriptor,
);

Future<void> main() async {
  final checks = <String>[];
  final unlocks = <Completer<JSAny?>>[], plays = <Completer<JSAny?>>[];
  // A controlled browser autoplay gate reproduces the race deterministically.
  var running = false;
  defineProperty(
    audioProto,
    'state'.toJS,
    {
          'get': (() => (running ? 'running' : 'suspended').toJS).toJS,
          'configurable': true,
        }.jsify()
        as JSObject,
  );
  audioProto.setProperty(
    'resume'.toJS,
    (() {
      final c = Completer<JSAny?>();
      unlocks.add(c);
      return c.future.toJS;
    }).toJS,
  );
  mediaProto.setProperty(
    'play'.toJS,
    (() {
      final c = Completer<JSAny?>();
      plays.add(c);
      return c.future.toJS;
    }).toJS,
  );
  var closedContexts = 0;
  audioProto.setProperty(
    'close'.toJS,
    (() {
      closedContexts++;
      return Future<JSAny?>.value(null).toJS;
    }).toJS,
  );
  final errors = <String>[], events = <bool>[], e = AudioEngine();
  e.onError = errors.add;
  e.onPlaying = events.add;
  const wav =
      'data:audio/wav;base64,UklGRiYAAABXQVZFZm10IBAAAAABAAEAQB8AAEAfAAABAAgAZGF0YQIAAACAgA==';
  AudioStream stream(String n) => AudioStream(url: '$wav#$n', type: 'wav');
  void check(bool result, String label) {
    if (!result) throw StateError(label);
    checks.add(label);
  }

  Future<void> yieldAsync() => Future<void>.delayed(Duration.zero);
  try {
    final first = e.open(stream('a'), key: 'same');
    final waiting = unlocks.single;
    await e.open(stream('b'), key: 'same', play: false);
    waiting.complete(null);
    await first;
    check(
      e.loadedUrlForTesting == stream('b').url && plays.isEmpty,
      'old unlock cannot replace a same-key new source or start it',
    );
    final pending = e.play();
    final beforePause = unlocks.last;
    await e.pause();
    beforePause.complete(null);
    await pending;
    check(
      plays.isEmpty && !e.isPlaying,
      'pause while unlocking prevents autoplay',
    );
    final started = e.play();
    running = true;
    unlocks.last.complete(null);
    await yieldAsync();
    check(
      plays.length == 1,
      'current output request reaches HTMLMediaElement once',
    );
    await e.open(stream('c'), key: 'c', play: false);
    plays.last.completeError(StateError('obsolete browser play'));
    await started;
    check(
      errors.isEmpty &&
          !e.isPlaying &&
          e.loadedUrlForTesting == stream('c').url,
      'superseded element play rejection is not a new-track failure',
    );
    await e.queueNext(stream('d'), key: 'd');
    running = false;
    final old = e.play();
    final beforeStop = unlocks.last;
    await e.stop();
    beforeStop.complete(null);
    await old;
    check(
      plays.length == 1 &&
          e.currentKey == null &&
          e.queuedKey == null &&
          e.loadedUrlForTesting == null &&
          !e.isPlaying,
      'lease loss clears both sources and blocks late play',
    );
    final disposed = e.open(stream('e'), key: 'e');
    final beforeDispose = unlocks.last;
    final otherEngine = AudioEngine();
    await otherEngine.open(stream('new-account'), key: 'new', play: false);
    await e.dispose();
    check(
      closedContexts == 0 && otherEngine.currentKey == 'new',
      'old renderer disposal leaves a new renderer’s shared audio context alive',
    );
    await otherEngine.dispose();
    check(
      closedContexts == 1,
      'last renderer closes the shared audio context exactly once',
    );
    beforeDispose.complete(null);
    await disposed;
    await e.open(stream('f'), key: 'f');
    await e.play();
    check(
      plays.length == 1 &&
          !events.contains(true) &&
          errors.isEmpty &&
          e.currentKey == null,
      'disposed renderer cannot reopen media or report late success',
    );
    web.document.title = 'PASS';
    web.document.body!.textContent = checks.join('\n');
  } catch (error, stack) {
    web.document.title = 'FAIL';
    web.document.body!.textContent = '${checks.join('\n')}\n$error\n$stack';
  }
}
