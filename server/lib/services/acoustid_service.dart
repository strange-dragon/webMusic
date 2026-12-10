// Identifies a song by its audio fingerprint (AcoustID), for files whose tags
// are missing or wrong, which no text search can find.
//
// Needs two things: Chromaprint's `fpcalc` binary (shipped in the x86_64
// Docker image) and an AcoustID application key in YPM_ACOUSTID_KEY.

import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

import 'musicbrainz_service.dart';

class AcoustIdService {
  AcoustIdService({required this.apiKey, String? fpcalc, http.Client? client})
    : _fpcalc = fpcalc ?? findFpcalc(),
      _client = client ?? http.Client();

  static final _log = Logger('AcoustIdService');

  final String apiKey;
  final String? _fpcalc;
  final http.Client _client;

  /// `YPM_FPCALC`, the copy shipped in the image, or one on PATH.
  static String? findFpcalc() {
    final candidates = [
      Platform.environment['YPM_FPCALC'] ?? '',
      '/app/bin/fpcalc',
      '/usr/bin/fpcalc',
      '/usr/local/bin/fpcalc',
    ];
    for (final c in candidates) {
      if (c.isNotEmpty && File(c).existsSync()) return c;
    }
    return null;
  }

  /// Both the key and the fingerprint tool are there.
  bool get available => apiKey.isNotEmpty && _fpcalc != null;

  /// Why the feature is off, or empty when it is available.
  String get unavailableReason {
    if (apiKey.isEmpty) return '未设置 YPM_ACOUSTID_KEY';
    if (_fpcalc == null) return '镜像中没有 fpcalc（官方只提供 x86_64 版本）';
    return '';
  }

  Future<({int duration, String fingerprint})?> _fingerprint(String path) async {
    try {
      final r = await Process.run(
        _fpcalc!,
        ['-json', '-length', '120', path],
      ).timeout(const Duration(seconds: 90));
      if (r.exitCode != 0) {
        _log.warning('fpcalc failed (${r.exitCode}): ${r.stderr}');
        return null;
      }
      final j = jsonDecode('${r.stdout}');
      if (j is! Map) return null;
      final fp = '${j['fingerprint'] ?? ''}';
      final dur = (j['duration'] as num?)?.round() ?? 0;
      return fp.isEmpty || dur <= 0 ? null : (duration: dur, fingerprint: fp);
    } on Exception catch (e) {
      _log.warning('fpcalc could not run: $e');
      return null;
    }
  }

  /// Candidate songs for the audio file at [path], best match first.
  Future<List<ScrapedTrack>> identify(String path) async {
    if (!available) return const [];
    final fp = await _fingerprint(path);
    if (fp == null) return const [];
    try {
      // POST: a fingerprint is far too long for a comfortable URL.
      final res = await _client
          .post(
            Uri.https('api.acoustid.org', '/v2/lookup'),
            body: {
              'client': apiKey,
              'duration': '${fp.duration}',
              'fingerprint': fp.fingerprint,
              'meta': 'recordings releasegroups',
            },
          )
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) {
        _log.warning('AcoustID lookup -> ${res.statusCode}');
        return const [];
      }
      final j = jsonDecode(utf8.decode(res.bodyBytes));
      return parse(j);
    } on Exception catch (e) {
      _log.warning('AcoustID lookup failed: $e');
      return const [];
    }
  }

  /// Turns a lookup answer into results (public for tests).
  static List<ScrapedTrack> parse(Object? answer) {
    if (answer is! Map || answer['status'] != 'ok') return const [];
    final results = [
      for (final r in (answer['results'] as List? ?? const []))
        if (r is Map) r,
    ]..sort(
        (a, b) => ((b['score'] as num?) ?? 0).compareTo((a['score'] as num?) ?? 0),
      );
    final out = <ScrapedTrack>[];
    final seen = <String>{};
    for (final r in results) {
      for (final rec in (r['recordings'] as List? ?? const [])) {
        if (rec is! Map || rec['id'] is! String) continue;
        final id = rec['id'] as String;
        if (!seen.add(id)) continue;
        final artists = (rec['artists'] as List? ?? const []).whereType<Map>().toList();
        final groups = (rec['releasegroups'] as List? ?? const []).whereType<Map>().toList();
        final group = groups.isEmpty ? null : groups.first;
        final groupId = group == null ? null : group['id'] as String?;
        out.add(
          ScrapedTrack(
            id: id,
            title: '${rec['title'] ?? ''}',
            artist: [
              for (final a in artists)
                if ('${a['name'] ?? ''}'.isNotEmpty) '${a['name']}',
            ].join(' / '),
            artistId: artists.isEmpty ? null : artists.first['id'] as String?,
            album: group == null ? null : '${group['title'] ?? ''}',
            albumId: groupId,
            coverUrl: groupId == null
                ? null
                : 'https://coverartarchive.org/release-group/$groupId/front',
            musicBrainzId: id,
          ),
        );
        if (out.length >= 8) return out;
      }
    }
    return out;
  }

  void dispose() => _client.close();
}
