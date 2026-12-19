// MusicBrainz metadata lookup service.
//
// Used by the "scrape" feature to search for tracks/albums and fetch
// detailed metadata (official titles, artists, release dates, cover art URLs).

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

class MusicBrainzService {
  MusicBrainzService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static final _log = Logger('MusicBrainzService');

  static const _userAgent = 'webMusic/3.0 (https://github.com/strange-dragon/webMusic)';
  static const _base = 'https://musicbrainz.org/ws/2';

  /// Searches for recordings (tracks) matching artist and title.
  /// Returns a list of simplified results with id, title, artist, album, year, and cover URL.
  Future<List<ScrapedTrack>> searchRecordings(String artist, String title, {int limit = 10}) async {
    if (artist.isEmpty && title.isEmpty) return [];

    final queryParts = <String>[];
    if (title.isNotEmpty) queryParts.add('recording:${_escape(title)}*');
    if (artist.isNotEmpty) queryParts.add('artist:${_escape(artist)}*');
    final query = queryParts.join(' AND ');

    final uri = Uri.parse('$_base/recording').replace(queryParameters: {
      'query': query,
      'fmt': 'json',
      'limit': limit.toString(),
    });

    _log.fine('Search track: artist="$artist" title="$title" query="$query"');
    final res = await _get(uri);
    if (res == null) {
      _log.warning('MusicBrainz track search failed: null response');
      return [];
    }

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final recordings = data['recordings'] as List<dynamic>?;
    if (recordings == null || recordings.isEmpty) {
      _log.fine('MusicBrainz track search returned no results');
      return [];
    }

    _log.fine('MusicBrainz track search returned ${recordings.length} results');
    return recordings
        .map((r) => _recordingToScrapedTrack(r as Map<String, dynamic>))
        .whereType<ScrapedTrack>()
        .toList();
  }

  /// Searches for release groups (albums) matching artist and album title.
  Future<List<ScrapedAlbum>> searchReleaseGroups(String artist, String album, {int limit = 10}) async {
    if (artist.isEmpty && album.isEmpty) return [];

    final queryParts = <String>[];
    if (album.isNotEmpty) queryParts.add('releasegroup:${_escape(album)}*');
    if (artist.isNotEmpty) queryParts.add('artist:${_escape(artist)}*');
    final query = queryParts.join(' AND ');

    final uri = Uri.parse('$_base/release-group').replace(queryParameters: {
      'query': query,
      'fmt': 'json',
      'limit': limit.toString(),
    });

    _log.fine('Search album: artist="$artist" album="$album" query="$query"');
    final res = await _get(uri);
    if (res == null) {
      _log.warning('MusicBrainz album search failed: null response');
      return [];
    }

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final groups = data['release-groups'] as List<dynamic>?;
    if (groups == null || groups.isEmpty) {
      _log.fine('MusicBrainz album search returned no results');
      return [];
    }

    _log.fine('MusicBrainz album search returned ${groups.length} results');
    return groups
        .map((g) => _releaseGroupToScrapedAlbum(g as Map<String, dynamic>))
        .whereType<ScrapedAlbum>()
        .toList();
  }

  /// Gets detailed recording info by MusicBrainz recording ID.
  Future<ScrapedTrack?> getRecording(String id) async {
    final uri = Uri.parse('$_base/recording/$id').replace(queryParameters: {
      'fmt': 'json',
      'inc': 'releases+release-groups+artists',
    });

    final res = await _get(uri);
    if (res == null) return null;
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return _recordingToScrapedTrack(data);
  }

  /// Gets detailed release group info by MusicBrainz release group ID.
  Future<ScrapedAlbum?> getReleaseGroup(String id) async {
    final uri = Uri.parse('$_base/release-group/$id').replace(queryParameters: {
      'fmt': 'json',
      'inc': 'releases+artists',
    });

    final res = await _get(uri);
    if (res == null) return null;
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return _releaseGroupToScrapedAlbum(data);
  }

  Future<http.Response?> _get(Uri uri) async {
    for (int attempt = 1; attempt <= 3; attempt++) {
      try {
        _log.fine('GET $uri (attempt $attempt/3)');
        final res = await _client
            .get(uri, headers: {'User-Agent': _userAgent})
            .timeout(const Duration(seconds: 15));
        if (res.statusCode == 200) {
          return res;
        }
        if (res.statusCode == 503) {
          _log.warning('MusicBrainz rate limited (503), retrying in ${attempt}s...');
          await Future.delayed(Duration(seconds: attempt));
          continue;
        }
        _log.warning('MusicBrainz request failed with status ${res.statusCode}: ${res.body}');
        return null;
      } on Exception catch (e) {
        _log.warning('MusicBrainz request failed (attempt $attempt): $e');
        if (attempt == 3) return null;
        await Future.delayed(Duration(seconds: attempt));
      }
    }
    return null;
  }

  static String _escape(String s) => s.replaceAll('"', '\\"');

  void dispose() => _client.close();
}

/// Simplified track result for the scrape UI.
class ScrapedTrack {
  ScrapedTrack({
    required this.id,
    required this.title,
    required this.artist,
    this.artistId,
    this.album,
    this.albumId,
    this.year,
    this.trackNumber,
    this.discNumber,
    this.coverUrl,
    this.musicBrainzId,
    this.source = 'musicbrainz',
  });

  /// Where the result came from: musicbrainz, netease or qqmusic. [id],
  /// [artistId] and [albumId] are that source's own identifiers.
  final String source;
  final String id; // the source's own song id
  final String title;
  final String artist;
  final String? artistId;
  final String? album;
  final String? albumId;
  final int? year;
  final int? trackNumber;
  final int? discNumber;
  final String? coverUrl; // This provider's cover URL.
  final String? musicBrainzId; // Same as id, for clarity

  ScrapedTrack withCoverUrl(String url) => ScrapedTrack(
    id: id,
    title: title,
    artist: artist,
    artistId: artistId,
    album: album,
    albumId: albumId,
    year: year,
    trackNumber: trackNumber,
    discNumber: discNumber,
    coverUrl: url,
    musicBrainzId: musicBrainzId,
    source: source,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'artist': artist,
    'artistId': artistId,
    'album': album,
    'albumId': albumId,
    'year': year,
    'trackNumber': trackNumber,
    'discNumber': discNumber,
    'coverUrl': coverUrl,
    'musicBrainzId': musicBrainzId,
    'source': source,
  };
}

/// Simplified album result for the scrape UI.
class ScrapedAlbum {
  ScrapedAlbum({
    required this.id,
    required this.title,
    required this.artist,
    this.artistId,
    this.year,
    this.coverUrl,
    this.musicBrainzId,
    this.trackCount,
    this.source = 'musicbrainz',
  });

  final String source;
  final String id; // the source's own album id (MusicBrainz: release group)
  final String title;
  final String artist;
  final String? artistId;
  final int? year;
  final String? coverUrl;
  final String? musicBrainzId;
  final int? trackCount;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'artist': artist,
    'artistId': artistId,
    'year': year,
    'coverUrl': coverUrl,
    'musicBrainzId': musicBrainzId,
    'trackCount': trackCount,
    'source': source,
  };
}

ScrapedTrack? _recordingToScrapedTrack(Map<String, dynamic> r) {
  try {
    final id = r['id'] as String?;
    if (id == null) return null;

    final title = (r['title'] as String?) ?? '';
    final artistCredit = r['artist-credit'] as List<dynamic>?;
    String artist = '';
    if (artistCredit != null && artistCredit.isNotEmpty) {
      final firstArtist = artistCredit.first['artist'] as Map<String, dynamic>?;
      artist = (firstArtist?['name'] as String?) ?? '';
    }

    String? album;
    String? albumId;
    int? year;
    int? trackNumber;
    int? discNumber;
    String? coverUrl;

    final releases = r['releases'] as List<dynamic>?;
    if (releases != null && releases.isNotEmpty) {
      // Prefer the first release with a release-group
      for (final rel in releases) {
        final rg = rel['release-group'] as Map<String, dynamic>?;
        if (rg != null) {
          album = rg['title'] as String?;
          albumId = rg['id'] as String?;
          final firstReleaseDate = rel['date'] as String?;
          if (firstReleaseDate != null && firstReleaseDate.length >= 4) {
            year = int.tryParse(firstReleaseDate.substring(0, 4));
          }
          break;
        }
      }

      // Get track/disc numbers from the first release's medium
      final firstRel = releases.first;
      final media = firstRel['media'] as List<dynamic>?;
      if (media != null && media.isNotEmpty) {
        final firstMedium = media.first;
        trackNumber = firstMedium['position'] as int?;
        discNumber = (firstRel['media'] as List<dynamic>?)?.indexOf(firstMedium);
        if (discNumber != null) discNumber += 1;
      }

      // Cover art from CoverArt Archive. A release-group URL is resolved by
      // CAA to a release that actually has artwork; a single release id often
      // has none.
      if (albumId != null) {
        coverUrl = 'https://coverartarchive.org/release-group/$albumId/front';
      } else {
        final relId = firstRel['id'] as String?;
        if (relId != null) {
          coverUrl = 'https://coverartarchive.org/release/$relId/front';
        }
      }
    }

    String? artistId;
    if (artistCredit != null && artistCredit.isNotEmpty) {
      final firstArtist = artistCredit.first['artist'] as Map<String, dynamic>?;
      artistId = firstArtist?['id'] as String?;
    }

    return ScrapedTrack(
      id: id,
      title: title,
      artist: artist,
      artistId: artistId,
      album: album,
      albumId: albumId,
      year: year,
      trackNumber: trackNumber,
      discNumber: discNumber,
      coverUrl: coverUrl,
      musicBrainzId: id,
    );
  } catch (_) {
    return null;
  }
}

ScrapedAlbum? _releaseGroupToScrapedAlbum(Map<String, dynamic> g) {
  try {
    final id = g['id'] as String?;
    if (id == null) return null;

    final title = (g['title'] as String?) ?? '';
    final artistCredit = g['artist-credit'] as List<dynamic>?;
    String artist = '';
    if (artistCredit != null && artistCredit.isNotEmpty) {
      final firstArtist = artistCredit.first['artist'] as Map<String, dynamic>?;
      artist = (firstArtist?['name'] as String?) ?? '';
    }

    int? year;
    final firstReleaseDate = g['first-release-date'] as String?;
    if (firstReleaseDate != null && firstReleaseDate.length >= 4) {
      year = int.tryParse(firstReleaseDate.substring(0, 4));
    }

    // Release-group search results carry no cover-art-archive flags, so ask
    // CAA for the group's front image and let it pick a release with artwork.
    final coverUrl = 'https://coverartarchive.org/release-group/$id/front';

    String? artistId;
    if (artistCredit != null && artistCredit.isNotEmpty) {
      final firstArtist = artistCredit.first['artist'] as Map<String, dynamic>?;
      artistId = firstArtist?['id'] as String?;
    }

    return ScrapedAlbum(
      id: id,
      title: title,
      artist: artist,
      artistId: artistId,
      year: year,
      coverUrl: coverUrl,
      musicBrainzId: id,
      trackCount: null,
    );
  } catch (_) {
    return null;
  }
}
