import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:yesplaymusic/data.dart';
import 'package:ypm_core/ypm_core.dart' as m;
import 'package:ypm_core/ypm_core.dart' hide Album, LyricLine, Track;
import 'package:yesplaymusic/state.dart';

/// When like returns is decided by the test.
class _LikeSource extends Source {
  @override
  final info = const m.SourceInfo(id: 'likes', name: 'Likes');

  @override
  final ops = {Op.like, Op.isLiked};

  final calls = <bool>[];
  final pending = <Completer<void>>[];
  final pendingChecks = <Completer<Map<String, bool>>>[];

  @override
  Future<Map<String, bool>> isLiked(List<String> ids) {
    final c = Completer<Map<String, bool>>();
    pendingChecks.add(c);
    return c.future;
  }

  @override
  Future<void> like(String id, bool on) {
    calls.add(on);
    final c = Completer<void>();
    pending.add(c);
    return c.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppState app;
  late _LikeSource src;
  final t = Track.of(
    const m.Track(id: 's1', name: 'Song', source: 'likes', duration: 1000),
  );

  setUp(() {
    app = AppState();
    src = _LikeSource();
    app.sources.add(src);
  });
  tearDown(() => app.dispose());

  test('toggleLike: 请求没回来时再点不理', () async {
    app.toggleLike(t);
    expect(app.liked, contains(t.key));
    app.toggleLike(t);
    app.toggleLike(t);
    expect(src.calls, [true]);
    expect(app.liked, contains(t.key));

    src.pending.single.complete();
    await pumpEventQueue();
    app.toggleLike(t);
    expect(src.calls, [true, false]);
    expect(app.liked, isNot(contains(t.key)));
    src.pending.last.complete();
    await pumpEventQueue();
  });

  test('checkLiked 的旧结果不能覆盖用户刚刚执行的收藏操作', () async {
    final check = app.checkLiked([t]);
    expect(src.pendingChecks, hasLength(1));

    app.toggleLike(t);
    expect(app.liked, contains(t.key));

    // The earlier server query reports "not liked", but the user's newer
    // optimistic like must win.
    src.pendingChecks.single.complete({'s1': false});
    await check;
    expect(app.liked, contains(t.key));

    src.pending.single.complete();
    await pumpEventQueue();
  });

  test('toggleLike: 失败回滚后可以再点', () async {
    app.toggleLike(t);
    src.pending.single.completeError(SourceError(SourceErrorKind.failed, 'x'));
    await pumpEventQueue();
    expect(app.liked, isNot(contains(t.key)));
    app.toggleLike(t);
    expect(src.calls, [true, true]);
    src.pending.last.complete();
    await pumpEventQueue();
  });

  test('missing replies remain retryable and refresh reflects unlikes', () async {
    final first = app.checkLiked([t]);
    src.pendingChecks.single.complete({});
    await first;
    final retry = app.checkLiked([t]);
    expect(src.pendingChecks, hasLength(2));
    src.pendingChecks.last.complete({'s1': true});
    await retry;
    expect(app.liked, contains(t.key));
    final refresh = app.checkLiked([t], refresh: true);
    src.pendingChecks.last.complete({'s1': false});
    await refresh;
    expect(app.liked, isNot(contains(t.key)));
  });

  test('a late refresh cannot undo a settled heart change', () async {
    final check = app.checkLiked([t], refresh: true);
    app.toggleLike(t);
    src.pending.single.complete();
    await pumpEventQueue();
    src.pendingChecks.single.complete({'s1': false});
    await check;
    expect(app.liked, contains(t.key));
  });
}
