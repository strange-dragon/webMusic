// Searches every scrape source at once and merges the results.
//
// Chinese songs are poorly covered by MusicBrainz, so NetEase Cloud Music and
// QQ Music are searched in parallel with it. Each source answers or fails on
// its own; one slow or blocked source never stops the others.

import 'dart:async';

import '../enrich_service.dart';
import '../musicbrainz_service.dart';
import 'kugou_provider.dart';
import 'kuwo_provider.dart';
import 'lyrics.dart';
import 'migu_provider.dart';
import 'netease_provider.dart';
import 'qqmusic_provider.dart';
import 'zh_convert.dart';

class ScrapeHub {
  ScrapeHub({
    MusicBrainzService? musicBrainz,
    NeteaseProvider? netease,
    QqMusicProvider? qq,
    KuwoProvider? kuwo,
    MiguProvider? migu,
    KugouProvider? kugou,
    EnrichService? enrich,
  }) : _mb = musicBrainz ?? MusicBrainzService(),
       _netease = netease ?? NeteaseProvider(),
       _qq = qq ?? QqMusicProvider(),
       _kuwo = kuwo ?? KuwoProvider(),
       _migu = migu ?? MiguProvider(),
       _kugou = kugou ?? KugouProvider(),
       _enrich = enrich ?? EnrichService();

  final MusicBrainzService _mb;
  final NeteaseProvider _netease;
  final QqMusicProvider _qq;
  final KuwoProvider _kuwo;
  final MiguProvider _migu;
  final KugouProvider _kugou;
  final EnrichService _enrich;

  static final _cjk = RegExp(r'[\u3040-\u30ff\u3400-\u9fff\uf900-\ufaff\uac00-\ud7af]');

  static bool hasCjk(String s) => _cjk.hasMatch(s);

  /// Lower-case without spaces and punctuation, so "Hello, World" == "helloworld".
  /// Traditional and simplified spellings compare equal.
  static String _norm(String s) => toSimplified(
    s,
  ).toLowerCase().replaceAll(RegExp(r'[\s\p{P}\p{S}]+', unicode: true), '');

  static Future<List<T>> _guard<T>(Future<List<T>> f) => f
      .timeout(const Duration(seconds: 14), onTimeout: () => <T>[])
      .catchError((Object _) => <T>[]);

  /// Source order: Chinese-language queries ask the Chinese services first.
  List<String> _order(String text) => hasCjk(text)
      ? const ['netease', 'qqmusic', 'kuwo', 'migu', 'kugou', 'musicbrainz']
      : const ['musicbrainz', 'netease', 'qqmusic', 'migu', 'kuwo', 'kugou'];

  double _score(String wantTitle, String wantArtist, String title, String artist) {
    var s = 0.0;
    final t = _norm(title), wt = _norm(wantTitle);
    if (wt.isNotEmpty) {
      if (t == wt) {
        s += 4;
      } else if (t.contains(wt) || wt.contains(t)) {
        s += 2;
      }
    }
    final a = _norm(artist), wa = _norm(wantArtist);
    if (wa.isNotEmpty && a.isNotEmpty) {
      if (a == wa) {
        s += 3;
      } else if (a.contains(wa) || wa.contains(a)) {
        s += 2;
      }
    }
    return s;
  }

  Future<List<ScrapedTrack>> searchTracks(String artist, String title) async {
    final order = _order('$artist $title');
    // The Chinese services index simplified text; ask them in that form.
    final sa = toSimplified(artist), st = toSimplified(title);
    final lists = await Future.wait([
      for (final id in order)
        _guard(switch (id) {
          'netease' => _netease.searchTracks(sa, st),
          'qqmusic' => _qq.searchTracks(sa, st),
          'kuwo' => _kuwo.searchTracks(sa, st),
          'migu' => _migu.searchTracks(sa, st),
          'kugou' => _kugou.searchTracks(sa, st),
          _ => _mb.searchRecordings(artist, title),
        }),
    ]);
    final all = [for (final l in lists) ...l];
    // Stable: equal scores keep the source order above.
    final indexed = [for (var i = 0; i < all.length; i++) (i, all[i])];
    indexed.sort((a, b) {
      final c = _score(title, artist, b.$2.title, b.$2.artist)
          .compareTo(_score(title, artist, a.$2.title, a.$2.artist));
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
    // Several sources each return up to 20-30 hits; the best 20 are enough.
    return _withKugouCoverPreviews([for (final e in indexed.take(20)) e.$2]);
  }

  Future<List<ScrapedTrack>> _withKugouCoverPreviews(
    List<ScrapedTrack> rows,
  ) async {
    // Kugou's song response has no artwork. Look up only the two highest
    // ranked distinct albums already present in this manual search page.
    final ids = <String>{};
    for (final row in rows) {
      final id = row.albumId;
      if (row.source != KugouProvider.sourceId ||
          row.coverUrl?.isNotEmpty == true ||
          id == null ||
          !KugouProvider.isAlbumId(id)) {
        continue;
      }
      ids.add(id);
      if (ids.length == 2) break;
    }
    if (ids.isEmpty) return rows;

    // Separate short request deadlines retain a successful cover when the
    // other exact ID is slow. No retries, additional searches or track lists.
    const timeout = Duration(milliseconds: 1500);
    final resolved = <String, String>{};
    await Future.wait([
      for (final id in ids)
        () async {
          final url = await _kugou.albumArtwork(id, timeout: timeout);
          if (url != null) resolved[id] = url;
        }(),
    ]);
    return [
      for (final row in rows)
        if (row.source == KugouProvider.sourceId &&
            row.coverUrl?.isNotEmpty != true &&
            resolved.containsKey(row.albumId))
          row.withCoverUrl(resolved[row.albumId]!)
        else
          row,
    ];
  }

  Future<List<ScrapedAlbum>> searchAlbums(String artist, String album) async {
    final order = _order('$artist $album');
    final sa = toSimplified(artist), sb = toSimplified(album);
    final lists = await Future.wait([
      for (final id in order)
        _guard(switch (id) {
          'netease' => _netease.searchAlbums(sa, sb),
          'qqmusic' => _qq.searchAlbums(sa, sb),
          'kuwo' => _kuwo.searchAlbums(sa, sb),
          'migu' => _migu.searchAlbums(sa, sb),
          'kugou' => _kugou.searchAlbums(sa, sb),
          _ => _mb.searchReleaseGroups(artist, album),
        }),
    ]);
    final all = [for (final l in lists) ...l];
    final indexed = [for (var i = 0; i < all.length; i++) (i, all[i])];
    indexed.sort((a, b) {
      final c = _score(album, artist, b.$2.title, b.$2.artist)
          .compareTo(_score(album, artist, a.$2.title, a.$2.artist));
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
    return [for (final e in indexed.take(20)) e.$2];
  }

  /// Track list and introduction of the album [id] of [source].
  Future<AlbumInfo> albumInfo(String source, String id) async {
    if (id.isEmpty) return const AlbumInfo();
    return switch (source) {
      'netease' => _netease.albumInfo(id),
      'qqmusic' => _qq.albumInfo(id),
      'kugou' => _kugou.albumInfo(id),
      'kuwo' => _kuwo.albumInfo(id),
      'migu' => _migu.albumInfo(id),
      'musicbrainz' => _enrich.albumInfo(id),
      _ => const AlbumInfo(),
    };
  }

  /// Introduction and picture of an artist. [id] is the [source]'s artist id
  /// and may be empty. Whatever the source lacks is filled in from NetEase
  /// (Chinese artists) and then Deezer, looked up by [name].
  Future<ArtistInfo> artistInfo(String source, String id, String name) async {
    var description = '';
    var image = '';
    try {
      if (source == 'netease' && id.isNotEmpty) {
        final i = await _netease.artistInfo(id);
        description = i.description;
        image = i.imageUrl;
      } else if (source == 'musicbrainz' && id.isNotEmpty) {
        final i = await _enrich.artistInfo(id, name);
        description = i.description;
        image = i.imageUrl;
      } else if (source == 'qqmusic') {
        final i = await _qq.artistInfo(id);
        description = i.description;
        image = i.imageUrl;
      }
    } catch (_) {}
    if ((description.isEmpty || image.isEmpty) && name.isNotEmpty) {
      try {
        final i = await _netease.artistInfoByName(name);
        if (description.isEmpty) description = i.description;
        if (image.isEmpty) image = i.imageUrl;
      } catch (_) {}
    }
    if (image.isEmpty && name.isNotEmpty) {
      try {
        image = (await _enrich.artistInfo('', name)).imageUrl;
      } catch (_) {}
    }
    return ArtistInfo(description: description, imageUrl: image);
  }

  /// Lyrics of the song [id] of [source]; empty when the source has none.
  Future<ScrapedLyrics> lyrics(String source, String id) async {
    if (id.isEmpty) return const ScrapedLyrics();
    try {
      return switch (source) {
        'netease' => await _netease.lyrics(id),
        'qqmusic' => await _qq.lyrics(id),
        'kuwo' => await _kuwo.lyrics(id),
        'migu' => await _migu.lyrics(id),
        _ => const ScrapedLyrics(),
      };
    } catch (_) {
      return const ScrapedLyrics();
    }
  }

  /// Finds time-stamped lyrics for a song by its title and artist: the best
  /// matching result of each lyric source is tried in turn. A result must match
  /// both title and artist, so a cover version's lyrics are not taken for the
  /// original's.
  Future<ScrapedLyrics> findLyrics(String artist, String title) async {
    final sa = toSimplified(artist), st = toSimplified(title);
    final found = await Future.wait([
      _guard(_netease.searchTracks(sa, st)),
      _guard(_qq.searchTracks(sa, st)),
      _guard(_kuwo.searchTracks(sa, st)),
      _guard(_migu.searchTracks(sa, st)),
    ]);
    for (final results in found) {
      final ranked = [
        for (final t in results) (t, _score(title, artist, t.title, t.artist)),
      ]..sort((a, b) => b.$2.compareTo(a.$2));
      // 4 = same title, 3 = same artist: both must match.
      if (ranked.isEmpty || ranked.first.$2 < (artist.isEmpty ? 4 : 7)) continue;
      final best = ranked.first.$1;
      final l = await lyrics(best.source, best.id);
      if (!l.isEmpty && l.isTimed) return l;
    }
    return const ScrapedLyrics();
  }

  /// How well a result matches the wanted title and artist (see [_score]);
  /// 7 and above is an exact title and artist match.
  double matchScore(String wantTitle, String wantArtist, String title, String artist) =>
      _score(wantTitle, wantArtist, title, artist);

  void dispose() {
    _mb.dispose();
    _netease.dispose();
    _qq.dispose();
    _kuwo.dispose();
    _migu.dispose();
    _kugou.dispose();
    _enrich.dispose();
  }
}
