import 'package:test/test.dart';
import 'package:ypm_server/services/plugin_runtime_registry.dart';

void main() {
  test('keyed mutex serializes lifecycle operations for the same plugin', () async {
    final mutex = PluginRuntimeRegistry();
    final events = <String>[];
    final first = mutex.protect('source', () async {
      events.add('first-start');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      events.add('first-end');
    });
    final second = mutex.protect('source', () async {
      events.add('second-start');
      events.add('second-end');
    });
    await Future.wait([first, second]);
    expect(events, [
      'first-start',
      'first-end',
      'second-start',
      'second-end',
    ]);
  });

  test('different plugin lifecycle locks do not block each other', () async {
    final mutex = PluginRuntimeRegistry();
    final events = <String>[];
    final first = mutex.protect('source-a', () async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      events.add('a');
    });
    final second = mutex.protect('source-b', () async {
      events.add('b');
    });
    await Future.wait([first, second]);
    expect(events.first, 'b');
    expect(events.last, 'a');
  });

  test('waitForIdle waits for outstanding lifecycle operations', () async {
    final mutex = PluginRuntimeRegistry();
    var completed = false;
    final operation = mutex.protect('source', () async {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      completed = true;
    });
    await mutex.waitForIdle();
    await operation;
    expect(completed, isTrue);
  });
}
