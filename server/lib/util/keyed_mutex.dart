import 'dart:async';

/// Serializes asynchronous work for the same key while allowing unrelated
/// keys to proceed independently.
///
/// A caller queues its completion future before awaiting the previous caller,
/// so simultaneous callers cannot race through a read/check/write sequence.
class KeyedMutex {
  final Map<Object, Future<void>> _tails = {};

  Future<T> protect<T>(Object key, Future<T> Function() action) {
    final previous = _tails[key] ?? Future<void>.value();
    final release = Completer<void>();
    late final Future<void> tail;
    tail = previous.then((_) => release.future);
    _tails[key] = tail;

    return () async {
      await previous;
      try {
        return await action();
      } finally {
        release.complete();
        if (identical(_tails[key], tail)) _tails.remove(key);
      }
    }();
  }

  /// Waits for all work queued before this call to leave its critical section.
  Future<void> waitForIdle() async {
    await Future.wait(_tails.values.toList());
  }
}
