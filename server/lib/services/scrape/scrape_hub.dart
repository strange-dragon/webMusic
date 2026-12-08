// Searches every scrape source at once and merges the results.
//
// Chinese songs are poorly covered by MusicBrainz, so NetEase Cloud Music and
// QQ Music are searched in parallel with it. Each source answers or fails on
// its own; one slow or blocked source never stops the others.

import 'dart:async';

import '../enrich_service.dart';
import '../musicbrainz_service.dart';
import 'netease_provider.dart';
import 'qqmusic_provider.dart';

class ScrapeHub {
  ScrapeHub({
    MusicBrainzService? musicBrainz,
    NeteaseProvider? netease,
    QqMusicProvider? qq,
    EnrichService? enrich,
  }) : _mb = musicBrainz ?? MusicBrainzService(),
       _netease = netease ?? NeteaseProvider(),
       _qq = qq ?? QqMusicProvider(),
       _enrich = enrich ?? EnrichService();

  final MusicBrainzService _mb;
  final NeteaseProvider _netease;
  final QqMusicProvider _qq;
  final EnrichService _enrich;

  static final _cjk = RegExp(r'[\u3040-\u30ff\u3400-\u9fff\uf900-\ufaff\uac00-\ud7af]');

  static bool hasCjk(String s) => _cjk.hasMatch(s);

  /// Lower-case without spaces and punctuation, so "Hello, World" == "helloworld".
  static String _norm(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[\s\p{P}\p{S}]+', unicode: true), '');

  static Future<List<T>> _guard<T>(Future<List<T>> f) => f
      .timeout(const Duration(seconds: 14), onTimeout: () => <T>[])
      .catchError((Object _) => <T>[]);

  /// Source order: Chinese-language queries ask the Chinese services first.
  List<String> _order(String text) => hasCjk(text)
      ? const ['netease', 'qqmusic', 'musicbrainz']
      : const ['musicbrainz', 'netease', 'qqmusic'];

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
    final lists = await Future.wait([
      for (final id in order)
        _guard(switch (id) {
          'netease' => _netease.searchTracks(artist, title),
          'qqmusic' => _qq.searchTracks(artist, title),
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
    return [for (final e in indexed.take(20)) e.$2];
  }

  Future<List<ScrapedAlbum>> searchAlbums(String artist, String album) async {
    final order = _order('$artist $album');
    final lists = await Future.wait([
      for (final id in order)
        _guard(switch (id) {
          'netease' => _netease.searchAlbums(artist, album),
          'qqmusic' => _qq.searchAlbums(artist, album),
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

  void dispose() {
    _mb.dispose();
    _netease.dispose();
    _qq.dispose();
    _enrich.dispose();
  }
}
