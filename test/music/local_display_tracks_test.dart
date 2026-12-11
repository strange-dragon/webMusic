import 'package:flutter_test/flutter_test.dart';
import 'package:yesplaymusic/music/local/local_source.dart';
import 'package:ypm_core/ypm_core.dart';

LocalEntry entry(String title, int number, {String album = '叶惠美'}) => LocalEntry(
  path: '/music/$title.flac',
  title: title,
  artists: const ['周杰伦'],
  album: album,
  albumArtist: '周杰伦',
  year: 2003,
  disc: 1,
  number: number,
  durationMs: 240000,
  cover: '',
  modified: DateTime.fromMillisecondsSinceEpoch(0),
  size: 1,
);

Map<String, Object?> meta(String albumId, List<String> titles) => {
  'albums': {
    albumId: {
      'description': '专辑简介',
      'tracks': [
        for (var i = 0; i < titles.length; i++)
          {'disc': 1, 'number': i + 1, 'title': titles[i], 'durationMs': 200000},
      ],
    },
  },
  'artists': {
    LocalSource.artistId('周杰伦'): {'image': '', 'description': '周杰伦的简介'},
  },
};

void main() {
  test('missing tracks become greyed-out placeholders, in album order', () {
    final src = LocalSource(folders: const [])
      ..hydrate([entry('晴天', 3), entry('以父之名', 1)]);
    final id = LocalSource.albumId(entry('晴天', 3));
    src.setMeta(meta(id, ['以父之名', '懦夫', '晴天', '三年二班']));

    final shown = src.displayTracksOfAlbum(id);
    expect(shown.map((t) => t.name), ['以父之名', '懦夫', '晴天', '三年二班']);
    expect(shown.map((t) => t.unavailable), [false, true, false, true]);
    // The tracks we own keep their real ids so they stay playable.
    expect(shown[0].id, isNot(startsWith('missing:')));
    expect(shown[1].id, startsWith('missing:'));
  });

  test('a track list that matches nothing is ignored (other edition)', () {
    final src = LocalSource(folders: const [])..hydrate([entry('晴天', 3)]);
    final id = LocalSource.albumId(entry('晴天', 3));
    src.setMeta(meta(id, ['完全', '不同', '的', '专辑']));
    expect(src.displayTracksOfAlbum(id).every((t) => !t.unavailable), isTrue);
    expect(src.displayTracksOfAlbum(id), hasLength(1));
  });

  test('bonus tracks that are not in the list go last, still playable', () {
    final src = LocalSource(folders: const [])
      ..hydrate([entry('晴天', 3), entry('隐藏曲目', 9)]);
    final id = LocalSource.albumId(entry('晴天', 3));
    src.setMeta(meta(id, ['一', '二', '晴天']));
    final shown = src.displayTracksOfAlbum(id);
    expect(shown.map((t) => t.name), ['一', '二', '晴天', '隐藏曲目']);
    expect(shown.last.unavailable, isFalse);
  });

  test('artist biography and album introduction come from the scrape', () {
    final src = LocalSource(folders: const [])..hydrate([entry('晴天', 3)]);
    final id = LocalSource.albumId(entry('晴天', 3));
    src.setMeta(meta(id, ['晴天']));
    expect(src.artistBio(LocalSource.artistId('周杰伦')), '周杰伦的简介');
    expect(src.artistBio(LocalSource.artistId('不存在')), '');
  });
}
