// Browser check for actual AudioEngine output, not just MIME claims. Serve
// with the synthetic, same-origin fixture in verify_web_lossless_output.py.
import 'dart:async';

import 'package:web/web.dart' as web;
import 'package:ypm_core/ypm_core.dart';

import 'package:yesplaymusic/music/player_web.dart';

Future<void> main() async {
  final e = AudioEngine();
  final events = <String>[];
  e.onError = events.add;
  final name = Uri.base.queryParameters['case'] ?? 'direct';
  final uri = '/api/stream/local/$name?q=lossless';
  Future<void> until(bool Function() f) async {
    final deadline = DateTime.now().add(const Duration(seconds: 24));
    while (!f()) {
      if (DateTime.now().isAfter(deadline)) {
        throw StateError('timeout $name, errors: $events');
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  try {
    await AudioEngine.init();
    final opening = e.open(
      AudioStream(url: uri, type: 'wav', gain: 12, peak: 1),
      key: name,
      rg: 'track',
      gainDb: 0,
    );
    if (name == 'blocked') {
      await opening;
      if (!e.waitingForPlaybackGesture || e.isPlaying || events.length != 1) {
        throw StateError(
          'unsettled resume did not report a single gesture gate',
        );
      }
      web.document.body!.setAttribute('needs-click', '1');
      await until(
        () => web.document.body!.getAttribute('trusted-click') == '1',
      );
      await e.play();
      await until(() => e.isPlaying);
      if (e.waitingForPlaybackGesture || events.length != 1) {
        throw StateError('same-track gesture retry failed');
      }
    } else if (name == 'pending-play' || name == 'buffering') {
      await opening;
      final ready = name == 'pending-play';
      if (e.isPlaying ||
          e.waitingForPlaybackGesture != ready ||
          events.length != (ready ? 1 : 0)) {
        throw StateError('wrong pending-play classification for $name');
      }
    } else if (name == 'stale') {
      await until(
        () => web.document.body!.getAttribute('probe-started') == '1',
      );
      await e.open(
        const AudioStream(url: '/api/stream/local/direct', type: 'wav'),
        key: 'new',
      );
      await opening;
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (e.currentKey != 'new' ||
          e.loadedUrlForTesting != '/api/stream/local/direct' ||
          events.isNotEmpty) {
        throw StateError('stale fallback crossed media generation: $events');
      }
    } else if (name == 'missing' ||
        name == 'invalid-output' ||
        name == 'no-capability') {
      await opening;
      await until(() => events.isNotEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 180));
      if (events.length != 1 || e.isPlaying) {
        throw StateError('expected one terminal error, got $events');
      }
    } else {
      await opening;
      await until(() => e.isPlaying);
      if (events.isNotEmpty) {
        throw StateError('reported failure during recovery: $events');
      }
      final compat =
          e.loadedUrlForTesting?.contains('compat=lossless') ?? false;
      if (compat != (name == 'recover')) {
        throw StateError('unexpected resolved source for $name');
      }
      await until(
        () =>
            double.parse(
              web.document.body!.getAttribute('output-peak') ?? '0',
            ) >
            .01,
      );
    }
    web.document.title = 'PASS';
  } catch (err, st) {
    web.document.title = 'FAIL';
    web.document.body!.textContent = '$err\n$st';
  } finally {
    await e.dispose();
  }
}
