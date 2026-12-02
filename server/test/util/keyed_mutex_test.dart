import 'dart:async';

import 'package:test/test.dart';
import '../../lib/util/keyed_mutex.dart';

void main() {
  group('KeyedMutex', () {
    test('serializes work for the same key', () async {
      final mutex = KeyedMutex();
      final releaseFirst = Completer<void>();
      final events = <String>[];
      var active = 0;
      var maxActive = 0;

      Future<void> run(String name, {Future<void>? waitFor}) =>
          mutex.protect('plugin-a', () async {
            active++;
            if (active > maxActive) maxActive = active;
            events.add('$name:start');
            if (waitFor != null) await waitFor;
            events.add('$name:end');
            active--;
          });

      final first = run('first', waitFor: releaseFirst.future);
      final second = run('second');
      await Future<void>.delayed(Duration.zero);
      expect(events, ['first:start']);
      releaseFirst.complete();
      await Future.wait([first, second]);
      expect(events, ['first:start', 'first:end', 'second:start', 'second:end']);
      expect(maxActive, 1);
      await mutex.waitForIdle();
    });

    test('does not serialize unrelated keys', () async {
      final mutex = KeyedMutex();
      final release = Completer<void>();
      var secondStarted = false;

      final first = mutex.protect('plugin-a', () async => release.future);
      final second = mutex.protect('plugin-b', () async {
        secondStarted = true;
      });
      await second;
      expect(secondStarted, isTrue);
      release.complete();
      await first;
      await mutex.waitForIdle();
    });

    test('releases the key when an action fails', () async {
      final mutex = KeyedMutex();
      await expectLater(
        mutex.protect('plugin-a', () async => throw StateError('failed')),
        throwsStateError,
      );
      final value = await mutex.protect('plugin-a', () async => 'recovered');
      expect(value, 'recovered');
      await mutex.waitForIdle();
    });
  });
}
