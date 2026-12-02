import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ypm_core/ypm_core.dart' as m;
import 'package:ypm_core/ypm_core.dart' hide Comment;
import 'package:yesplaymusic/comments.dart';

class _CommentSource extends Source {
  @override
  final info = const m.SourceInfo(id: 'comments', name: 'Comments');

  @override
  final ops = {Op.comments, Op.likeComment};

  final calls = <bool>[];
  final pending = <Completer<void>>[];

  @override
  Future<m.CommentPage> comments(
    String id, {
    String sort = 'hot',
    int offset = 0,
  }) async => const m.CommentPage(
    comments: [m.Comment(id: 'c1', text: 'Comment', likes: 4)],
    total: 1,
    more: false,
  );

  @override
  Future<void> likeComment(String id, String commentId, bool on) {
    calls.add(on);
    final c = Completer<void>();
    pending.add(c);
    return c.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('同一条评论的点赞请求未完成时忽略重复点击', () async {
    final source = _CommentSource();
    final feed = CommentFeed(source, 'song', CommentSort.hot);
    addTearDown(feed.dispose);

    await pumpEventQueue();
    final comment = feed.items.single;

    final first = feed.like(comment);
    expect(feed.items.single.liked, isTrue);
    expect(feed.items.single.likes, 5);

    await feed.like(comment);
    expect(source.calls, [true]);
    expect(feed.items.single.liked, isTrue);
    expect(feed.items.single.likes, 5);

    source.pending.single.complete();
    await first;
    expect(feed.items.single.liked, isTrue);
    expect(feed.items.single.likes, 5);
  });

  test('点赞失败回滚后允许再次点赞', () async {
    final source = _CommentSource();
    final feed = CommentFeed(source, 'song', CommentSort.hot);
    addTearDown(feed.dispose);

    await pumpEventQueue();
    final comment = feed.items.single;
    final first = feed.like(comment);
    source.pending.single.completeError(
      const SourceError(SourceErrorKind.failed, 'failed'),
    );
    await expectLater(first, throwsA(isA<SourceError>()));
    expect(feed.items.single.liked, isFalse);
    expect(feed.items.single.likes, 4);

    final second = feed.like(feed.items.single);
    expect(source.calls, [true, true]);
    source.pending.last.complete();
    await second;
    expect(feed.items.single.liked, isTrue);
    expect(feed.items.single.likes, 5);
  });
}
