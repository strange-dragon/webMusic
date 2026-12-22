// Read-only projection of the NAS index for explicitly authorised plugins.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:ypm_core/ypm_core.dart';

import '../library/local_source.dart';
import '../src/config.dart';
import 'media_service.dart';

/// Canonical target scoped to a current granted NAS library runtime.
typedef NasScrapeTarget = ({
  String value,
  String title,
  String artist,
  String revision,
  bool Function() stillCurrent,
});

class PluginLocalLibrary {
  PluginLocalLibrary(this.source, this.config, List<int> key)
    : _mac = Hmac(sha256, key);

  static const streamScheme = 'webmusic-local';
  final LocalSource source;
  final ServerConfig config;
  final Hmac _mac;
  Map<String, List<LocalEntry>>? _revision;
  List<String> _roots = const [];
  final String _detailEpoch = List.generate(
    4,
    (_) => Random.secure().nextInt(1 << 30).toRadixString(36),
  ).join('.');
  int _detailGeneration = 0;
  final _tracks = <String, LocalEntry>{};
  final _albums = <String, List<LocalEntry>>{};
  final _covers = <String, String>{};
  final _albumCovers = <String, String>{};
  final _artists = <String, ({String name, List<LocalEntry> tracks})>{};

  List<LocalEntry> _trackRows = const [];
  List<List<LocalEntry>> _albumRows = const [];
  List<({String name, List<LocalEntry> tracks})> _artistRows = const [];

  String _id(String prefix, String raw) =>
      '$prefix:nas:${_mac.convert(utf8.encode('$prefix\u0000$raw'))}';
  String _trackId(LocalEntry e) => _id('local', e.path);
  String _albumId(LocalEntry e) =>
      _id('local-album', e.album.isEmpty ? 'unknown' : LocalSource.albumId(e));
  String _artistId(String name) =>
      _id('local-artist', LocalSource.artistId(name));

  void _refresh() {
    final revision = source.byAlbum;
    final roots = source.folders.map(p.normalize).toList();
    if (identical(revision, _revision) &&
        roots.join('\u0000') == _roots.join('\u0000')) {
      return;
    }
    _revision = revision;
    _detailGeneration++;
    _roots = roots;
    _tracks.clear();
    _albums.clear();
    _covers.clear();
    _albumCovers.clear();
    _artists.clear();
    for (final entry in source.entries) {
      if (!roots.any((root) => p.isWithin(root, p.normalize(entry.path))))
        continue;
      _tracks[_trackId(entry)] = entry;
      if (_supportedCover(entry.cover)) {
        _covers[_coverId(entry.cover)] = entry.cover;
      }
      _albums.putIfAbsent(_albumId(entry), () => []).add(entry);
      for (final name in {
        ...entry.artists,
        entry.albumArtist,
      }.where((a) => a.isNotEmpty)) {
        final artist = _artists.putIfAbsent(
          _artistId(name),
          () => (name: name, tracks: []),
        );
        artist.tracks.add(entry);
      }
    }
    for (final MapEntry(key: id, value: group) in _albums.entries) {
      group.sort((a, b) {
        final disc = a.disc.compareTo(b.disc);
        return disc == 0 ? a.number.compareTo(b.number) : disc;
      });
      if (group.first.album.isNotEmpty) {
        for (final entry in group) {
          if (!_supportedCover(entry.cover)) continue;
          _albumCovers[id] = _coverId(entry.cover);
          break;
        }
      }
    }
    _trackRows = _tracks.values.toList(growable: false);
    _albumRows = _albums.values.toList(growable: false);
    _artistRows = _artists.values.toList(growable: false);
  }

  static bool _supportedCover(String path) => const {
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
  }.contains(p.extension(path).toLowerCase());

  /// Recognise only the same local formats as the index; never serve a
  /// misleading extension or act as a general file-download endpoint.
  static Future<String?> coverContentType(File file) async {
    final input = await file.open();
    try {
      final size = await input.length();
      if (size < 12 || size > 8 * 1024 * 1024) return null;
      final head = await input.read(12);
      bool starts(List<int> bytes, [int offset = 0]) {
        if (head.length < offset + bytes.length) return false;
        for (var i = 0; i < bytes.length; i++) {
          if (head[offset + i] != bytes[i]) return false;
        }
        return true;
      }

      if (starts(const [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])) {
        return 'image/png';
      }
      if (starts(const [0xff, 0xd8, 0xff])) return 'image/jpeg';
      if (starts(const [0x52, 0x49, 0x46, 0x46]) &&
          starts(const [0x57, 0x45, 0x42, 0x50], 8)) {
        return 'image/webp';
      }
      return null;
    } finally {
      await input.close();
    }
  }

  String _coverId(String path) => _id('local-cover', path);

  String? coverPath(String id) {
    _refresh();
    return _covers[id];
  }

  String _coverUrl(String pluginId, String coverId) =>
      '/api/plugins/${Uri.encodeComponent(pluginId)}/local-cover/${Uri.encodeComponent(coverId)}';

  Map<String, Object?> _artist(String name) => {
    'id': _artistId(name),
    'name': name,
  };

  Map<String, Object?> _album(
    LocalEntry e,
    String pluginId, {
    int? count,
    bool songCover = false,
  }) {
    final id = _albumId(e);
    final coverId = songCover && _supportedCover(e.cover)
        ? _coverId(e.cover)
        : _albumCovers[id];
    return {
      'id': id,
      'name': e.album.isEmpty ? '未知专辑' : e.album,
      'artists': [
        if (e.albumArtist.isNotEmpty)
          _artist(e.albumArtist)
        else if (e.artists.isNotEmpty)
          _artist(e.artists.first),
      ],
      if (coverId != null) 'imageUrl': _coverUrl(pluginId, coverId),
      if (e.year > 0) 'released': '${e.year}',
      if (count != null) 'trackCount': count,
    };
  }

  Map<String, Object?> _track(LocalEntry e, String pluginId) => {
    'id': _trackId(e),
    'name': e.title,
    'artists': e.artists.map(_artist).toList(),
    'album': _album(e, pluginId, songCover: true),
    'duration': e.durationMs,
  };

  Map<String, Object?> page(Map<String, Object?> args, String pluginId) {
    _refresh();
    final kind = args['kind'];
    final offset = args['offset'] ?? 0;
    final limit = args['limit'] ?? 30;
    final query = args['query'] ?? '';
    if (offset is! int ||
        offset < 0 ||
        limit is! int ||
        limit < 1 ||
        limit > 200 ||
        query is! String ||
        query.length > 256) {
      throw StateError('参数无效');
    }
    final needle = query.trim().toLowerCase();
    bool hit(String text) => text.toLowerCase().contains(needle);
    Map<String, Object?> result<T>(
      Iterable<T> items,
      Map<String, Object?> Function(T) format,
    ) {
      if (items is List<T>) {
        final rows = items.skip(offset).take(limit).map(format).toList();
        return {
          kind as String: rows,
          'total': items.length,
          'more': items.length > offset + rows.length,
        };
      }
      final rows = <Map<String, Object?>>[];
      var total = 0;
      for (final item in items) {
        if (total >= offset && rows.length < limit) rows.add(format(item));
        total++;
      }
      return {
        kind as String: rows,
        'total': total,
        'more': total > offset + rows.length,
      };
    }

    return switch (kind) {
      'tracks' => result(
        needle.isEmpty
            ? _trackRows
            : _trackRows.where(
                (e) => hit([e.title, e.album, ...e.artists].join(' ')),
              ),
        (entry) => _track(entry, pluginId),
      ),
      'albums' => result(
        needle.isEmpty
            ? _albumRows
            : _albumRows.where(
                (es) =>
                    hit(es.first.album.isEmpty ? '未知专辑' : es.first.album) ||
                    hit(es.first.albumArtist),
              ),
        (es) => _album(es.first, pluginId, count: es.length),
      ),
      'artists' => result(
        needle.isEmpty ? _artistRows : _artistRows.where((a) => hit(a.name)),
        (a) => _artist(a.name),
      ),
      _ => throw StateError('不支持的曲库分类'),
    };
  }

  ({int offset, int limit}) _window(
    Map<String, Object?> args,
    String prefix,
    int cap,
  ) {
    final offset = args['${prefix}Offset'] ?? 0;
    final limit = args['${prefix}Limit'] ?? cap;
    if (offset is! int ||
        offset < 0 ||
        limit is! int ||
        limit < 1 ||
        limit > cap) {
      throw StateError('参数无效');
    }
    return (offset: offset, limit: limit);
  }

  String _checkedDetailRevision(
    Map<String, Object?> args, {
    required String pluginId,
    required String scope,
    required String kind,
    required String id,
  }) {
    final revision = _id(
      'local-detail',
      jsonEncode([_detailEpoch, _detailGeneration, pluginId, scope, kind, id]),
    );
    final requested = args['detailRevision'];
    if (requested != null && requested != revision) {
      throw StateError('local-detail-stale: 本地曲库已更新，请重新打开详情');
    }
    return revision;
  }

  Map<String, Object?> album(
    String id,
    String pluginId, [
    Map<String, Object?> args = const {},
    String scope = '',
  ]) {
    _refresh();
    final page = _window(args, 'track', 500);
    final detailRevision = _checkedDetailRevision(
      args,
      pluginId: pluginId,
      scope: scope,
      kind: 'album',
      id: id,
    );
    final es = _albums[id];
    if (es == null) throw StateError('找不到本地专辑');
    final tracks = es
        .skip(page.offset)
        .take(page.limit)
        .map((entry) => _track(entry, pluginId))
        .toList();
    return {
      'album': _album(es.first, pluginId, count: es.length),
      'detailRevision': detailRevision,
      'tracks': tracks,
      'trackTotal': es.length,
      'trackMore': es.length > page.offset + tracks.length,
    };
  }

  Map<String, Object?> artist(
    String id,
    String pluginId, [
    Map<String, Object?> args = const {},
    String scope = '',
  ]) {
    _refresh();
    final trackPage = _window(args, 'track', 500);
    final albumPage = _window(args, 'album', 200);
    final detailRevision = _checkedDetailRevision(
      args,
      pluginId: pluginId,
      scope: scope,
      kind: 'artist',
      id: id,
    );
    final record = _artists[id];
    if (record == null) throw StateError('找不到本地歌手');
    final ids = record.tracks.map(_albumId).toSet();
    final tracks = record.tracks
        .skip(trackPage.offset)
        .take(trackPage.limit)
        .map((entry) => _track(entry, pluginId))
        .toList();
    final albums = [
      for (final id in ids.skip(albumPage.offset).take(albumPage.limit))
        if (_albums[id] case final es?)
          _album(es.first, pluginId, count: es.length),
    ];
    return {
      'artist': _artist(record.name),
      'detailRevision': detailRevision,
      'tracks': tracks,
      'trackTotal': record.tracks.length,
      'trackMore': record.tracks.length > trackPage.offset + tracks.length,
      'albums': albums,
      'albumTotal': ids.length,
      'albumMore': ids.length > albumPage.offset + albums.length,
      'related': <Object?>[],
    };
  }

  Future<NasScrapeTarget?> scrapeTarget(
    String kind,
    String id,
    String pluginId,
    String scope, {
    String? revision,
  }) async {
    _refresh();
    final isTrack = kind == 'track';
    final tracks = isTrack
        ? [if (_tracks[id] case final entry?) entry]
        : kind == 'album'
        ? _albums[id] ?? const <LocalEntry>[]
        : const <LocalEntry>[];
    if (tracks.isEmpty) return null;
    final first = tracks.first;
    if (!isTrack &&
        (first.album.isEmpty ||
            tracks.any(
              (entry) =>
                  LocalSource.albumId(entry) != LocalSource.albumId(first),
            ))) {
      return null;
    }
    String current;
    try {
      current = _checkedDetailRevision(
        {if (revision != null) 'detailRevision': revision},
        pluginId: pluginId,
        scope: scope,
        kind: 'scrape-$kind',
        id: id,
      );
    } on StateError {
      return null;
    }
    final generation = _detailGeneration;
    bool stillCurrent() {
      _refresh();
      return _detailGeneration == generation;
    }

    // The menu looks up one current representative. Applying a whole album
    // requires every member to resolve inside actual configured music roots.
    for (final entry in revision == null ? [first] : tracks) {
      if (await resolve(_trackId(entry)) == null || !stillCurrent())
        return null;
    }
    return (
      value: isTrack ? first.path : LocalSource.albumId(first),
      title: isTrack ? first.title : first.album,
      artist: isTrack || first.albumArtist.isEmpty
          ? (first.artists.firstOrNull ?? '')
          : first.albumArtist,
      revision: current,
      stillCurrent: stillCurrent,
    );
  }

  Future<AudioStream> stream(String id) async {
    final origin = await resolve(id);
    if (origin == null) throw StateError('本地曲目已移动或不可用');
    return AudioStream(
      url: '$streamScheme:$id',
      type: origin.type,
      // Containers such as WAV and M4A can carry different codecs. Only
      // formats that are intrinsically lossless get that quality label.
      quality: const {'flac', 'ape'}.contains(origin.type)
          ? 'lossless'
          : 'original',
      size: _tracks[id]?.size ?? 0,
    );
  }

  Future<FileOrigin?> resolve(String id) async {
    _refresh();
    final entry = _tracks[id];
    if (entry == null) return null;
    return resolveFilePath(entry.path);
  }

  /// Resolves a plugin-provided file URL without ever leaving configured
  /// music roots. The symbolic link target is checked, not just the spelling
  /// of the requested path, so a link inside a root cannot escape it.
  /// Resolves a plugin-provided file URL only inside the configured music
  /// roots or the explicitly supplied plugin-owned data root. Every root and
  /// target is canonicalised before the containment check, so a symlink or
  /// traversal cannot escape either boundary.
  Future<FileOrigin?> resolveFilePath(
    String path, {
    Iterable<String> extraRoots = const [],
    bool includeMusicRoots = true,
  }) async {
    final type = audioTypes[p.extension(path).toLowerCase()];
    if (type == null) return null;
    try {
      final actual = await File(path).resolveSymbolicLinks();
      if (ServerConfig.isPrivatePlaybackPath(actual)) return null;
      final roots = <String>[
        if (includeMusicRoots) ...config.musicDirs,
        ...extraRoots,
      ];
      for (final root in roots) {
        if (!await Directory(root).exists()) continue;
        final realRoot = await Directory(root).resolveSymbolicLinks();
        if (p.isWithin(realRoot, actual) && await File(actual).exists()) {
          return FileOrigin(File(actual), type);
        }
      }
    } on FileSystemException {
      // Don't pass filesystem errors containing paths to the plugin.
    }
    return null;
  }
}
