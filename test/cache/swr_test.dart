import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:yesplaymusic/cache/swr.dart';

void main() {
  test('invalidate prevents an old in-flight response from repopulating cache', () async {
    final store = SwrStore();
    addTearDown(store.dispose);
    const policy = CachePolicy(
      fresh: Duration(days: 1),
      maxAge: Duration(days: 1),
    );
    const key = 'plugin@guest/zh-CN/lyrics/song';

    final oldResponse = Completer<Object?>();
    final oldRequest = store.fetch(key, policy, () => oldResponse.future);

    store.invalidate('plugin@');
    final newRequest = store.fetch(key, policy, () async => 'new plugin data');

    oldResponse.complete('old plugin data');
    await Future.wait([oldRequest, newRequest]);

    expect(store.peek(key, policy)?.data, 'new plugin data');
  });
}
