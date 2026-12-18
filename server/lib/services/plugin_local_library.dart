// Read-only projection of the NAS index for explicitly authorised plugins.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:ypm_core/ypm_core.dart';

import '../library/local_source.dart';
import '../src/config.dart';
import 'media_service.dart';

class PluginLocalLibrary {
  PluginLocalLibrary(this.source, this.config, List<int> key)
    : _mac = Hmac(sha256, key);

  static const streamScheme = 'webmusic-local';
  final LocalSource source;
  final ServerConfig config;
  final Hmac _mac;
  Map<String, List<LocalEntry>>? _revision;
  List<String> _roots = const [];
  final _tracks = <String, LocalEntry>{};
  final _albums = <String, List<LocalEntry>>{};
  final _artists = <String, ({String name, List<LocalEntry> tracks})>{};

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
    _roots = roots;
    _tracks.clear();
    _albums.clear();
    _artists.clear();
    for (final entry in source.entries) {
      if (!roots.any((root) => p.isWithin(root, p.normalize(entry.path))))
        continue;
      _tracks[_trackId(entry)] = entry;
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
    for (final group in _albums.values) {
      group.sort((a, b) {
        final disc = a.disc.compareTo(b.disc);
        return disc == 0 ? a.number.compareTo(b.number) : disc;
      });
    }
  }

  Map<String, Object?> _artist(String name) => {
    'id': _artistId(name),
    'name': name,
  };

  Map<String, Object?> _album(LocalEntry e, [int? count]) => {
    'id': _albumId(e),
    'name': e.album.isEmpty ? '未知专辑' : e.album,
    'artists': [
      if (e.albumArtist.isNotEmpty)
        _artist(e.albumArtist)
      else if (e.artists.isNotEmpty)
        _artist(e.artists.first),
    ],
    if (e.year > 0) 'released': '${e.year}',
    if (count != null) 'trackCount': count,
  };

  Map<String, Object?> _track(LocalEntry e) => {
    'id': _trackId(e),
    'name': e.title,
    'artists': e.artists.map(_artist).toList(),
    'album': _album(e),
    'duration': e.durationMs,
  };

  Map<String, Object?> page(Map<String, Object?> args) {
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
        _tracks.values.where(
          (e) => hit([e.title, e.album, ...e.artists].join(' ')),
        ),
        _track,
      ),
      'albums' => result(
        _albums.values.where(
          (es) =>
              hit(es.first.album.isEmpty ? '未知专辑' : es.first.album) ||
              hit(es.first.albumArtist),
        ),
        (es) => _album(es.first, es.length),
      ),
      'artists' => result(
        _artists.values.where((a) => hit(a.name)),
        (a) => _artist(a.name),
      ),
      _ => throw StateError('不支持的曲库分类'),
    };
  }

  Map<String, Object?> album(String id) {
    _refresh();
    final es = _albums[id];
    if (es == null) throw StateError('找不到本地专辑');
    return {
      'album': _album(es.first, es.length),
      'tracks': es.take(500).map(_track).toList(),
    };
  }

  Map<String, Object?> artist(String id) {
    _refresh();
    final record = _artists[id];
    if (record == null) throw StateError('找不到本地歌手');
    final ids = record.tracks.map(_albumId).toSet();
    return {
      'artist': _artist(record.name),
      'tracks': record.tracks.take(500).map(_track).toList(),
      'albums': [
        for (final id in ids.take(200))
          if (_albums[id] case final es?) _album(es.first, es.length),
      ],
      'related': <Object?>[],
    };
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
    final type = audioTypes[p.extension(entry.path).toLowerCase()];
    if (type == null) return null;
    try {
      final actual = await File(entry.path).resolveSymbolicLinks();
      // Don't include the host's cover cache or any other path the ordinary
      // built-in library may be allowed to read. No path comes from the plugin.
      for (final root in config.musicDirs) {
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
