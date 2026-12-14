import 'dart:io';

import 'package:test/test.dart';
import 'package:ypm_core/ypm_core.dart';
import 'package:ypm_server/library/library_service.dart';
import 'package:ypm_server/library/local_source.dart';
import 'package:ypm_server/services/musicbrainz_service.dart';
import 'package:ypm_server/src/config.dart';
import 'package:ypm_server/src/db.dart';

void main() {
  late Directory tmp;
  late Db db;
  late LocalSource source;
  late LibraryService library;

  String path(String name) => '${tmp.path}/$name.flac';

  LocalEntry entry(
    String name,
    List<String> artists, {
    String album = '',
    String albumArtist = '',
    String cover = '',
  }) {
    File(path(name)).writeAsBytesSync([0]);
    return LocalEntry(
      path: path(name),
      title: name,
      artists: artists,
      album: album,
      albumArtist: albumArtist,
      tagAlbumArtist: albumArtist,
      year: 0,
      disc: 0,
      number: 0,
      durationMs: 1000,
      cover: cover,
      modified: DateTime.fromMillisecondsSinceEpoch(0),
      size: 1,
    );
  }

  LocalEntry current(String name) =>
      source.entries.firstWhere((e) => e.path == path(name));

  ScrapedTrack result(
    String title,
    String artist,
    String? album, {
    String? albumId,
  }) => ScrapedTrack(
    id: 'id-$title',
    title: title,
    artist: artist,
    album: album,
    albumId: albumId,
    year: 2003,
    trackNumber: 3,
    discNumber: 1,
    source: 'netease',
  );

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('webmusic_singles_');
    final config = ServerConfig(
      host: '127.0.0.1',
      port: 0,
      dataDir: tmp.path,
      musicDir: tmp.path,
      musicDirs: [tmp.path],
      webDir: tmp.path,
      publicUrl: '',
      repoUrl: 'https://github.com/strange-dragon/webMusic',
    );
    await config.prepare();
    db = Db.open(config);
    source = LocalSource(folders: [tmp.path], cacheDir: config.coverCacheDir);
    library = LibraryService(config: config, source: source, db: db);
  });

  tearDown(() async {
    db.close();
    await tmp.delete(recursive: true);
  });

  /// A dump: unrelated songs that share one album tag and were all filed under
  /// the most frequent artist.
  List<LocalEntry> dump() => [
    entry('晴天', ['周杰伦'], album: '下载', albumArtist: '周杰伦', cover: '/c/dump.jpg'),
    entry('十年', ['陈奕迅'], album: '下载', albumArtist: '周杰伦', cover: '/c/dump.jpg'),
    entry('泡沫', ['邓紫棋'], album: '下载', albumArtist: '周杰伦', cover: '/c/dump.jpg'),
  ];

  test('splitting an album turns its songs into singles that keep their covers', () async {
    source.hydrate(dump());
    final id = LocalSource.albumId(current('晴天'));
    expect(source.byAlbum[id], hasLength(3));

    expect(await library.splitAlbum(id), 3);
    expect(source.byAlbum, isEmpty);
    for (final name in ['晴天', '十年', '泡沫']) {
      expect(current(name).album, isEmpty);
      expect(current(name).albumArtist, isEmpty);
      expect(current(name).cover, '/c/dump.jpg');
    }
    // A single shows its own cover, because there is no album to take it from.
    expect(source.track(current('晴天')).album.imageUrl, 'file:///c/dump.jpg');
  });

  test('the split survives a rescan, which brings the tags back', () async {
    source.hydrate(dump());
    await library.splitAlbum(LocalSource.albumId(current('晴天')));

    source.hydrate(dump()); // what a rescan produces from the file tags
    expect(current('晴天').album, '下载');
    library.applyOverrides();
    expect(current('晴天').album, isEmpty);
    expect(source.byAlbum, isEmpty);
  });

  test('splitting ignores files outside the music folders', () async {
    source.hydrate(dump());
    expect(await library.splitFromAlbum(['/etc/passwd', '/nowhere/x.flac']), 0);
    expect(source.byAlbum, hasLength(1));
  });

  test('a scraped song joins the album the library already has', () async {
    source.hydrate([
      entry('以父之名', ['周杰伦'], album: '叶惠美', albumArtist: '周杰伦'),
      entry('三年二班', ['周杰伦'], album: '叶惠美', albumArtist: '周杰伦'),
      ...dump(),
    ]);
    final real = LocalSource.albumId(current('以父之名'));
    expect(source.byAlbum[real], hasLength(2));

    // 晴天 sits in the dump album, filed under a wrong album artist.
    expect(
      await library.applyScrapedTrack(
        path('晴天'),
        result('晴天', '周杰伦', '叶惠美'),
        fetchExtras: false,
      ),
      isTrue,
    );
    final e = current('晴天');
    expect(e.album, '叶惠美');
    expect(e.albumArtist, '周杰伦');
    expect(LocalSource.albumId(e), real);
    expect(source.byAlbum[real], hasLength(3));
    expect(e.year, 2003);
    expect(e.number, 3);
    // The other two songs stay in the dump.
    expect(source.byAlbum[LocalSource.albumId(current('十年'))], hasLength(2));
  });

  test('without such an album, a new one is created under the song\'s artist', () async {
    source.hydrate(dump());
    await library.applyScrapedTrack(
      path('十年'),
      result('十年', '陈奕迅 / 某某', '认了吧'),
      fetchExtras: false,
    );
    final e = current('十年');
    expect(e.album, '认了吧');
    expect(e.albumArtist, '陈奕迅');
    expect(e.artists, ['陈奕迅', '某某'], reason: '"A / B" is two artists');
    expect(source.byAlbum[LocalSource.albumId(e)], hasLength(1));
  });

  test('a second song of the same album joins the one just created', () async {
    source.hydrate([
      entry('十年', ['陈奕迅'], album: '下载', albumArtist: '陈奕迅'),
      entry('好久不见', ['陈奕迅'], album: '下载', albumArtist: '陈奕迅'),
    ]);
    await library.applyScrapedTrack(path('十年'), result('十年', '陈奕迅', '认了吧'), fetchExtras: false);
    await library.applyScrapedTrack(path('好久不见'), result('好久不见', '陈奕迅', '认了吧'), fetchExtras: false);
    final id = LocalSource.albumId(current('十年'));
    expect(id, LocalSource.albumId(current('好久不见')));
    expect(source.byAlbum[id], hasLength(2));
  });

  test('the local spelling of the album artist wins over the result\'s', () async {
    source.hydrate([
      entry('a', ['Jay Chou'], album: '叶惠美', albumArtist: 'Jay Chou'),
      entry('b', ['unknown'], album: 'x', albumArtist: 'unknown'),
    ]);
    await library.applyScrapedTrack(path('b'), result('b', 'jay chou', '叶惠美'), fetchExtras: false);
    expect(current('b').albumArtist, 'Jay Chou');
    expect(LocalSource.albumId(current('a')), LocalSource.albumId(current('b')));
  });

  test('a "Various Artists" collection takes songs by any artist', () async {
    source.hydrate([
      entry('a', ['甲'], album: '热门金曲', albumArtist: '群星'),
      entry('b', ['乙'], album: 'x', albumArtist: '乙'),
    ]);
    await library.applyScrapedTrack(path('b'), result('b', '乙', '热门金曲'), fetchExtras: false);
    expect(current('b').albumArtist, '群星');
    expect(source.byAlbum[LocalSource.albumId(current('a'))], hasLength(2));
  });

  test('a result without an album leaves the song\'s album alone', () async {
    source.hydrate(dump());
    await library.applyScrapedTrack(path('晴天'), result('晴天', '周杰伦', null), fetchExtras: false);
    expect(current('晴天').title, '晴天');
    expect(current('晴天').album, '下载');
    expect(current('晴天').albumArtist, '周杰伦');
  });

  test('"as a single" takes the song out of its album and keeps the result\'s details', () async {
    source.hydrate(dump());
    await library.applyScrapedTrack(
      path('泡沫'),
      result('泡沫', '邓紫棋', 'Xposed'),
      asSingle: true,
      fetchExtras: false,
    );
    final e = current('泡沫');
    expect(e.album, isEmpty);
    expect(e.albumArtist, isEmpty);
    expect(e.artists, ['邓紫棋']);
    expect(e.year, 2003);
    // Remembered across a rescan.
    source.hydrate(dump());
    library.applyOverrides();
    expect(current('泡沫').album, isEmpty);
    expect(current('泡沫').artists, ['邓紫棋']);
  });
}
