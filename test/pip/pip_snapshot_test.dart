// The mini window is driven by one JSON object; a wrong key there is silently
// an empty panel in the browser, which is the kind of bug a screenshot won't
// explain. These tests pin the shape.

import 'package:flutter_test/flutter_test.dart';
import 'package:yesplaymusic/pip/pip_snapshot.dart';

PipSnapshot _snapshot({
  bool empty = false,
  bool playing = true,
  PipLine? prev,
  PipLine? cur,
  PipLine? next,
}) => PipSnapshot(
  title: '晴天',
  artist: '周杰伦',
  album: '叶惠美',
  cover: 'https://nas/api/library/cover?p=%2Fmusic%2Fa.mp3',
  playing: playing,
  muted: false,
  liked: true,
  empty: empty,
  position: 61.3,
  duration: 269,
  volume: 0.72,
  elapsed: '1:01',
  total: '4:29',
  index: 3,
  count: 12,
  theme: const {'ground': 'rgba(11,11,13,1.000)', 'accent': 'rgba(214,176,250,1.000)'},
  dark: true,
  prev: prev,
  cur: cur,
  next: next,
);

void main() {
  test('carries every field the window reads', () {
    final m = _snapshot().toJson();
    expect(m['v'], 1);
    expect(m['title'], '晴天');
    expect(m['artist'], '周杰伦');
    expect(m['album'], '叶惠美');
    expect(m['playing'], isTrue);
    expect(m['liked'], isTrue);
    expect(m['position'], 61.3);
    expect(m['duration'], 269);
    expect(m['elapsed'], '1:01');
    expect(m['total'], '4:29');
    expect(m['empty'], isFalse);
    expect(m['theme'], contains('accent'));
    expect((m['theme'] as Map)['dark'], isTrue);
  });

  test('drops lyrics to null rather than empty objects', () {
    final lyrics = _snapshot().toJson()['lyrics'] as Map;
    expect(lyrics.keys, containsAll(['prev', 'cur', 'next']));
    expect(lyrics['cur'], isNull);
    expect(lyrics['prev'], isNull);
  });

  test('keeps a line timestamp so the window can seek to it', () {
    final m = _snapshot(
      cur: const PipLine('故事的小黄花', 'The little yellow flowers', 12),
    ).toJson();
    final cur = (m['lyrics'] as Map)['cur'] as Map;
    expect(cur['t'], '故事的小黄花');
    expect(cur['s'], 'The little yellow flowers');
    expect(cur['start'], 12);
  });

  test('an untimed line reports -1 instead of 0', () {
    // 0 would mean "the very beginning", which is a real seek target.
    const line = PipLine('instrumental', '', -1);
    expect(line.start, -1);
    expect(line.toJson()['start'], -1);
  });

  test(
    'visible lyric fingerprint changes when text, translation or timing changes',
    () {
      const base = PipLine('first line', 'translation', 12);
      final signature = pipLinesSignature(null, base, null);

      expect(
        pipLinesSignature(
          null,
          const PipLine('second line', 'translation', 12),
          null,
        ),
        isNot(signature),
      );
      expect(
        pipLinesSignature(
          null,
          const PipLine('first line', 'updated translation', 12),
          null,
        ),
        isNot(signature),
      );
      expect(
        pipLinesSignature(
          null,
          const PipLine('first line', 'translation', 13),
          null,
        ),
        isNot(signature),
      );
    },
  );

  test('visible previous and next lyric lines are fingerprinted too', () {
    final withNeighbours = pipLinesSignature(
      const PipLine('previous', '', 1),
      const PipLine('current', '', 2),
      const PipLine('next', '', 3),
    );
    final withoutPrevious = pipLinesSignature(
      null,
      const PipLine('current', '', 2),
      const PipLine('next', '', 3),
    );
    expect(withNeighbours, isNot(withoutPrevious));
  });

  test('an empty queue still serialises', () {
    final m = _snapshot(empty: true).toJson();
    expect(m['empty'], isTrue);
    // The window greys out on empty, so the transport flags must still be there.
    expect(m['playing'], isTrue);
  });
}
