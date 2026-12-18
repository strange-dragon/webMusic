// Local music as the browser sees it.
//
// Scanning, tag reading, cover extraction and .lrc lookup all happen on the
// server: it has the filesystem and the metadata parser. The browser gets the
// resulting index as JSON and keeps the querying half — albums, artists, search
// and the album/artist pages — which is pure data shuffling.
//
// IDs (only meaningful inside this source):
//   song   = absolute file path on the server
//   album  = 'al:' + album artist + '\x01' + album name (both case-folded)
//   artist = 'ar:' + artist name (folded)

import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:ypm_core/ypm_core.dart';

import '../../backend/api.dart';
import '../../l10n/l10n.dart';

/// Extensions the local source can play → Stream.type.
const audioTypes = {
  '.mp3': 'mp3',
  '.flac': 'flac',
  '.m4a': 'm4a',
  '.mp4': 'm4a',
  '.aac': 'aac',
  '.ogg': 'ogg',
  '.opus': 'opus',
  '.wav': 'wav',
  '.aif': 'aiff',
  '.aiff': 'aiff',
  '.aifc': 'aiff',
  '.ape': 'ape',
};

class ScanCancelled implements Exception {}

class LocalSource extends Source {
  /// [folders] and [cacheDir] are informational here: the server owns both.
  LocalSource({this.folders = const [], this.cacheDir = ''});

  /// Folders the server is scanning, refreshed with every index fetch.
  List<String> folders;
  final String cacheDir;

  @override
  SourceInfo get info => SourceInfo(
    id: 'local',
    name: L.sourceLocal,
    navigation: [NavItem(builtin: 'home', title: L.sourceLocal, icon: 'note')],
  );

  @override
  final Set<String> ops = const {
    Op.home,
    Op.search,
    Op.library,
    Op.album,
    Op.artist,
    Op.lyrics,
    Op.stream,
    // Liked songs live on the server (one row per user), so hearts survive a
    // reload — the desktop build kept them in memory.
    Op.like,
    Op.isLiked,
    Op.playlists,
    Op.playlist,
  };

  /// Id of the "Liked Songs" playlist this source adds on top of the folders.
  static const likedPlaylistId = 'liked';

  @override
  Set<SearchKind> get searchKinds => const {
    SearchKind.tracks,
    SearchKind.albums,
    SearchKind.artists,
  };

  List<LocalEntry> _entries = const [];
  Map<String, LocalEntry> _byPath = const {};
  Map<String, List<LocalEntry>> _byAlbum = const {};
  Map<String, List<LocalEntry>> _byArtist = const {};
  Map<String, List<LocalEntry>> _byAlbumArtist = const {};
  Map<String, String> _albumAdded = const {};

  /// Scraped extras the server keeps beside the index: album introductions and
  /// track lists, artist pictures and biographies. Keyed by album / artist id.
  Map<String, _AlbumMeta> _albumMeta = const {};
  Map<String, _ArtistMeta> _artistMeta = const {};

  List<LocalEntry> get entries => _entries;
  int get trackCount => _entries.length;

  /// Folders the server skipped because they couldn't be read.
  List<String> unreadable = const [];
  int lastScanParsedCount = 0;

  bool _cancelled = false;
  int? _cancellableJob;
  void Function(int files)? onScanProgress;

  /// Stops only this view's wait; other pages or users can keep following it.
  void stopWaiting() => _cancelled = true;

  /// Cancels the explicitly requested NAS scan, not a startup or folder scan.
  void cancelScan() {
    stopWaiting();
    final job = _cancellableJob;
    if (job != null && (Api.instance.user?.isAdmin ?? false)) {
      unawaited(Api.instance.cancelLibraryScan(job).catchError((_) {}));
    }
  }

  /// Populates the in-memory index from entries the server sent.
  void hydrate(Iterable<LocalEntry> entries) {
    final roots = {for (final f in folders) f};
    final seen = <String>{};
    final list = <LocalEntry>[];
    for (final e in entries) {
      if (roots.isNotEmpty && !roots.any((r) => e.path == r || e.path.startsWith('$r/'))) {
        continue;
      }
      if (!seen.add(e.path)) continue;
      list.add(e);
    }
    _index(list);
  }

  /// Starts or joins a NAS scan, then fetches its completed index.
  Future<void> scan({
    void Function(int files)? onProgress,
    Duration stall = const Duration(seconds: 30),
    bool forceFull = false,
  }) async {
    final status = await Api.instance.rescanLibrary(full: forceFull);
    _checkWaiting();
    if (forceFull && status['scanning'] == true) {
      _cancellableJob = status['scanId'] as int?;
    }
    try {
      await _loadCompleted(status, onProgress: onProgress);
    } finally {
      _cancellableJob = null;
    }
  }

  /// The NAS updates the directory and indexes it itself; do not rescan again.
  Future<void> changeFolder(String path, {required bool remove}) async {
    final status = await Api.instance.changeLibraryFolder(path, remove: remove);
    await _loadCompleted(status);
  }

  /// Takes the already-built index, or follows a scan that is still running.
  /// Reading scan progress does not require administrator access.
  Future<void> load() async => _loadCompleted(await Api.instance.library());

  void _checkWaiting() {
    if (_cancelled) throw ScanCancelled();
  }

  Future<void> _loadCompleted(
    Map<String, Object?> status, {
    void Function(int files)? onProgress,
  }) async {
    final progress = onProgress ?? onScanProgress;
    while (true) {
      _checkWaiting();
      final hasIndex = status['tracks'] is List;
      if (status['scanning'] == true) {
        final parsed = status['parsed'] as int?;
        if (parsed != null) progress?.call(parsed);
        await Future<void>.delayed(const Duration(milliseconds: 400));
        _checkWaiting();
        status = await Api.instance.libraryScanStatus();
        continue;
      }
      if (status['cancelled'] == true || status['outcome'] == 'cancelled') {
        // A reader can still use the last successful index.
        if (onProgress != null) throw ScanCancelled();
      }
      if (status['outcome'] == 'failed' && (onProgress != null || !hasIndex)) {
        throw ApiException(500, '${status['error']}');
      }
      if (hasIndex) {
        _absorb(status);
        progress?.call(_entries.length);
        return;
      }
      status = await Api.instance.library();
    }
  }

  void _absorb(Map<String, Object?> j) {
    unreadable = [
      for (final x in (j['unreadable'] as List? ?? const [])) '$x',
    ];
    lastScanParsedCount = (j['parsed'] as num?)?.toInt() ?? 0;
    folders = [
      for (final x in (j['folders'] as List? ?? const [])) '$x',
    ];
    final tracks = j['tracks'] as List? ?? const [];
    _parseMeta(j['meta']);
    _index([
      for (final t in tracks)
        if (t is Map<String, Object?>) LocalEntry.fromJson(t),
    ]);
  }

  /// Replaces the scraped extras (see [_parseMeta]); for tests.
  @visibleForTesting
  void setMeta(Object? raw) => _parseMeta(raw);

  void _parseMeta(Object? raw) {
    final albums = <String, _AlbumMeta>{};
    final artists = <String, _ArtistMeta>{};
    if (raw is Map) {
      final rawAlbums = raw['albums'];
      if (rawAlbums is Map) {
        rawAlbums.forEach((key, value) {
          if (value is! Map) return;
          final tracks = <({int disc, int number, String title, int ms})>[];
          final list = value['tracks'];
          if (list is List) {
            for (final t in list) {
              if (t is! Map) continue;
              final title = '${t['title'] ?? ''}';
              if (title.isEmpty) continue;
              tracks.add((
                disc: (t['disc'] as num?)?.toInt() ?? 1,
                number: (t['number'] as num?)?.toInt() ?? tracks.length + 1,
                title: title,
                ms: (t['durationMs'] as num?)?.toInt() ?? 0,
              ));
            }
          }
          albums['$key'] = _AlbumMeta(
            description: '${value['description'] ?? ''}',
            tracks: tracks,
          );
        });
      }
      final rawArtists = raw['artists'];
      if (rawArtists is Map) {
        rawArtists.forEach((key, value) {
          if (value is! Map) return;
          artists['$key'] = _ArtistMeta(
            image: '${value['image'] ?? ''}',
            description: '${value['description'] ?? ''}',
          );
        });
      }
    }
    _albumMeta = albums;
    _artistMeta = artists;
  }

  /// Biography a scrape found for this artist; empty when there is none.
  String artistBio(String id) => _artistMeta[id]?.description ?? '';

  /// Picture a scrape found for this artist, as an image address; empty when
  /// there is none.
  String artistPicture(String id) {
    final m = _artistMeta[id];
    return m == null || m.image.isEmpty ? '' : _uri(m.image);
  }

  /// Artist with the picture and biography a scrape found, if any.
  Artist _artist(String id, String name) {
    final m = _artistMeta[id];
    if (m == null) return Artist(id: id, name: name);
    return Artist(
      id: id,
      name: name,
      imageUrl: _uri(m.image),
      description: m.description,
    );
  }

  /// The album's tracks in the order of the scraped track list, with a
  /// greyed-out placeholder (`unavailable`) for each track the library lacks.
  /// Without a track list, or when nothing in it matches the files we have
  /// (a different edition), this is just [tracksOfAlbum].
  List<Track> displayTracksOfAlbum(String id) {
    final es = _byAlbum[id] ?? const <LocalEntry>[];
    final owned = [for (final e in es) track(e)];
    final listing = _albumMeta[id]?.tracks ?? const [];
    if (es.isEmpty || listing.isEmpty) return owned;

    final taken = <int>{};
    final matched = <int, int>{}; // listing index -> entry index
    // Titles first, then the track slot for whatever is left.
    for (var li = 0; li < listing.length; li++) {
      for (var ei = 0; ei < es.length; ei++) {
        if (taken.contains(ei)) continue;
        if (fold(es[ei].title) == fold(listing[li].title)) {
          taken.add(ei);
          matched[li] = ei;
          break;
        }
      }
    }
    // No title in common means this is probably another edition; a matching
    // track number alone proves nothing, so show the album as it is.
    if (matched.isEmpty) return owned;
    for (var li = 0; li < listing.length; li++) {
      if (matched.containsKey(li)) continue;
      for (var ei = 0; ei < es.length; ei++) {
        if (taken.contains(ei)) continue;
        final e = es[ei];
        final t = listing[li];
        if (e.number > 0 &&
            e.number == t.number &&
            (e.disc <= 0 || e.disc == t.disc)) {
          taken.add(ei);
          matched[li] = ei;
          break;
        }
      }
    }
    if (matched.isEmpty) return owned;

    final out = <Track>[];
    for (var li = 0; li < listing.length; li++) {
      final ei = matched[li];
      if (ei != null) {
        out.add(owned[ei]);
        continue;
      }
      final t = listing[li];
      out.add(
        Track(
          id: 'missing:$id:${t.disc}-${t.number}',
          source: this.id,
          name: t.title,
          artists: owned.first.artists,
          album: owned.first.album,
          duration: t.ms,
          unavailable: true,
        ),
      );
    }
    // Files that are on disk but not in the list (bonus tracks) go last.
    for (var ei = 0; ei < es.length; ei++) {
      if (!taken.contains(ei)) out.add(owned[ei]);
    }
    return out;
  }

  /// Synchronous album list sorted by name, for fast shelf hydration.
  List<Album> get albums => sortedByPinyin(_albums(_entries), (a) => a.name);

  /// Synchronous track list for an album id.
  List<Track> tracksOfAlbum(String id) => [
    for (final e in _byAlbum[id] ?? const <LocalEntry>[]) track(e),
  ];
  void _index(List<LocalEntry> list) {
    _entries = list;
    _byPath = {for (final e in list) e.path: e};
    final byAlbum = <String, List<LocalEntry>>{};
    final byArtist = <String, List<LocalEntry>>{};
    final byAlbumArtist = <String, List<LocalEntry>>{};
    for (final e in list) {
      if (e.album.isNotEmpty) {
        (byAlbum[albumId(e)] ??= []).add(e);
        if (e.albumArtist.isNotEmpty) {
          (byAlbumArtist[artistId(e.albumArtist)] ??= []).add(e);
        }
      }
      for (final a in e.artists) {
        (byArtist[artistId(a)] ??= []).add(e);
      }
    }
    for (final ts in byAlbum.values) {
      ts.sort((a, b) {
        final c = a.disc.compareTo(b.disc);
        if (c != 0) return c;
        final n = a.number.compareTo(b.number);
        return n != 0 ? n : a.path.compareTo(b.path);
      });
    }
    _byAlbum = byAlbum;
    _byArtist = byArtist;
    _byAlbumArtist = byAlbumArtist;
    _albumAdded = {
      for (final MapEntry(:key, :value) in byAlbum.entries)
        key: value
            .map((e) => e.modified)
            .reduce((a, b) => a.isAfter(b) ? a : b)
            .toIso8601String(),
    };
  }

  static String albumId(LocalEntry e) =>
      'al:${fold(e.albumArtist)}\x01${fold(e.album)}';
  static String artistId(String name) => 'ar:${fold(name)}';

  String _uri(String path) =>
      path.isEmpty ? '' : Api.instance.localCoverUrl(path);

  String _albumCover(LocalEntry e) {
    if (e.cover.isNotEmpty) return e.cover;
    for (final track in _byAlbum[albumId(e)] ?? const <LocalEntry>[]) {
      if (track.cover.isNotEmpty) return track.cover;
    }
    return '';
  }

  Album _album(LocalEntry e, {bool withAlbumCover = false}) => e.album.isEmpty
      // No album: the song's own cover is all there is to show.
      ? Album(id: '', name: '', imageUrl: _uri(e.cover))
      : Album(
          id: albumId(e),
          name: e.album,
          imageUrl: _uri(withAlbumCover ? _albumCover(e) : e.cover),
          artists: e.albumArtist.isEmpty
              ? const []
              : [_artist(artistId(e.albumArtist), e.albumArtist)],
          released: e.year > 0 ? '${e.year}' : '',
          added: _albumAdded[albumId(e)] ?? '',
          description: _albumMeta[albumId(e)]?.description ?? '',
        );

  Track track(LocalEntry e) => Track(
    id: e.path,
    source: id,
    name: e.title,
    artists: [for (final a in e.artists) _artist(artistId(a), a)],
    album: _album(e),
    duration: e.durationMs,
    added: e.modified.toIso8601String(),
  );

  List<Album> _albums(Iterable<LocalEntry> es) {
    final seen = <String>{};
    return [
      for (final e in es)
        if (e.album.isNotEmpty && seen.add(albumId(e)))
          _album(e, withAlbumCover: true),
    ];
  }

  List<Artist> _artists() {
    final names = <String, String>{};
    for (final e in _entries) {
      for (final a in e.artists) {
        names.putIfAbsent(artistId(a), () => a);
      }
    }
    final list = [
      for (final m in names.entries) _artist(m.key, m.value),
    ];
    sortByPinyin(list, (a) => a.name);
    return list;
  }

  @override
  Future<Browse> home() async {
    final recent = List.of(_entries)
      ..sort((a, b) => b.modified.compareTo(a.modified));
    final albums = _albums(_entries);
    sortByPinyin(albums, (a) => a.name);
    return Browse(
      title: L.sourceLocal,
      subtitle: L.countSongs(trackCount),
      sections: [
        Section(
          title: L.localRecentlyAdded,
          tracks: [for (final e in recent.take(30)) track(e)],
          empty: L.localEmptyHint,
        ),
        Section(title: L.tabAlbums, albums: albums),
        Section(title: L.tabArtists, artists: _artists()),
      ],
    );
  }

  static const pageSize = 50;

  @override
  Future<SearchResult> search(
    String query,
    SearchKind kind, {
    int offset = 0,
  }) async {
    final q = fold(query);
    if (q.isEmpty) return const SearchResult();
    bool hit(String s) => fold(s).contains(q);

    List<T> page<T>(List<T> all) => all.skip(offset).take(pageSize).toList();
    bool more(int n) => offset + pageSize < n;

    switch (kind) {
      case SearchKind.tracks:
        final all = [
          for (final e in _entries)
            if (hit(e.title) || e.artists.any(hit) || hit(e.album)) e,
        ];
        return SearchResult(
          tracks: page(all).map(track).toList(),
          more: more(all.length),
          total: all.length,
        );
      case SearchKind.albums:
        final all = _albums(
          _entries.where((e) => hit(e.album) || hit(e.albumArtist)),
        );
        return SearchResult(
          albums: page(all),
          more: more(all.length),
          total: all.length,
        );
      case SearchKind.artists:
        final all = _artists().where((a) => hit(a.name)).toList();
        return SearchResult(
          artists: page(all),
          more: more(all.length),
          total: all.length,
        );
      case SearchKind.playlists:
      case SearchKind.shows:
        return const SearchResult();
    }
  }

  /// The whole local library is returned at once.
  @override
  Future<SearchResult> library(SearchKind kind, {int offset = 0}) async {
    if (offset > 0) return const SearchResult();
    return switch (kind) {
      SearchKind.tracks => SearchResult(tracks: _entries.map(track).toList()),
      SearchKind.albums => SearchResult(albums: _albums(_entries)),
      SearchKind.artists => SearchResult(artists: _artists()),
      _ => const SearchResult(),
    };
  }

  @override
  Future<AlbumPage> album(String id) async {
    final es = _byAlbum[id];
    if (es == null) throw SourceError(SourceErrorKind.failed, L.albumNotFound);
    return AlbumPage(
      album: _album(es.first, withAlbumCover: true),
      tracks: es.map(track).toList(),
    );
  }

  @override
  Future<ArtistPage> artist(String id) async {
    final es = _byArtist[id] ?? const [];
    final albumEs = _byAlbumArtist[id] ?? const [];
    if (es.isEmpty && albumEs.isEmpty) {
      throw SourceError(SourceErrorKind.failed, L.localArtistNotFound);
    }
    final name = es.isNotEmpty
        ? es.first.artists.firstWhere((a) => artistId(a) == id)
        : albumEs.first.albumArtist;
    final albums = _albums([...es, ...albumEs])
      ..sort((a, b) => b.released.compareTo(a.released));
    return ArtistPage(
      artist: _artist(id, name),
      tracks: es.map(track).toList(),
      albums: albums,
    );
  }
  // ── Liked songs ──
  //
  // The heart state is the server's: `/api/favorites` keeps one row per user,
  // keyed by `local:<path>`. That makes hearts survive a reload and gives the
  // library a "Liked Songs" playlist without a second index.

  String _favoriteKey(String path) => '${info.id}:$path';

  Future<List<Track>> _favorites() async {
    try {
      final raw = await Api.instance.favorites();
      return [
        for (final j in raw) Track.fromJson(j).withSource(info.id),
      ];
    } catch (_) {
      // Signed out or the server is restarting: no hearts rather than an error
      // on a page that is only decoration for the list around it.
      return const [];
    }
  }

  @override
  Future<Map<String, bool>> isLiked(List<String> ids) async {
    if (ids.isEmpty) return const {};
    try {
      final r = await Api.instance.favoriteStates([
        for (final id in ids) _favoriteKey(id),
      ]);
      return {for (final id in ids) id: r[_favoriteKey(id)] ?? false};
    } catch (_) {
      return const {};
    }
  }

  @override
  Future<void> like(String id, bool on) async {
    final e = _byPath[id];
    await Api.instance.setFavorite(
      _favoriteKey(id),
      on,
      track: e == null ? null : track(e).toJson(),
    );
  }

  @override
  Future<List<Playlist>> playlists() async {
    final favs = await _favorites();
    return [
      Playlist(
        id: likedPlaylistId,
        name: L.libraryLiked,
        trackCount: favs.length,
        mine: true,
        fixed: true,
      ),
    ];
  }

  @override
  Future<Playlist> playlist(String id) async {
    final favs = await _favorites();
    return Playlist(
      id: likedPlaylistId,
      name: L.libraryLiked,
      tracks: favs,
      trackCount: favs.length,
      mine: true,
      fixed: true,
    );
  }

  @override
  Future<AudioStream> stream(String id, {String quality = 'high'}) async {
    if (!_byPath.containsKey(id)) {
      throw SourceError(SourceErrorKind.unavailable, L.localFileMovedOrDeleted);
    }
    final ext = id.contains('.') ? '.${id.split('.').last.toLowerCase()}' : '';
    return AudioStream(
      url: Api.instance.streamUrl('local', id),
      type: audioTypes[ext] ?? 'mp3',
    );
  }

  @override
  Future<Lyrics> lyrics(String id) async {
    try {
      final j = await Api.instance.getJson('/api/library/lyrics', query: {'p': id});
      return Lyrics.fromJson(j);
    } catch (_) {
      return const Lyrics();
    }
  }
}

class _AlbumMeta {
  const _AlbumMeta({this.description = '', this.tracks = const []});

  final String description;
  final List<({int disc, int number, String title, int ms})> tracks;
}

class _ArtistMeta {
  const _ArtistMeta({this.image = '', this.description = ''});

  /// Cached picture path on the server; empty when none was found.
  final String image, description;
}
