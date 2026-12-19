import 'package:test/test.dart';
import 'package:ypm_core/ypm_core.dart';
import 'package:ypm_server/services/cover_art_service.dart';

const id = '76df3287-6cda-33eb-8e9a-044b5e15ffdd';
const release = 'https://coverartarchive.org/release/$id/front';
const group = 'https://coverartarchive.org/release-group/$id/front';

class _Covers extends CoverArtService {
  _Covers(this.images) : super(cacheDirectory: 'unused');
  final Map<String, String> images;
  final List<String> requested = [];

  @override
  Future<String?> fetchAndCacheFromUrl(String url) async {
    requested.add(url);
    return images[url];
  }

  @override
  Future<String?> fetchAndCacheCover(String artist, String album) async {
    requested.add('lookup:$artist/$album');
    return images['lookup'];
  }
}

void main() {
  test('official front thumbnail keeps the same strict CAA path and MBID', () {
    expect(coverArtArchiveThumbnailUrl(release, size: 250), '$release-250');
    expect(coverArtArchiveThumbnailUrl(group, size: 500), '$group-500');
    expect(coverArtArchiveThumbnailUrl(group, size: 1200), '$group-1200');
    expect(coverArtArchiveThumbnailUrl(group, size: 12), isNull);
    for (final value in [
      'https://unrelated.example/release/$id/front',
      'https://coverartarchive.org.example/release/$id/front',
      'https://name@coverartarchive.org/release/$id/front',
      'http://coverartarchive.org/release/$id/front',
      'https://coverartarchive.org:444/release/$id/front',
      'https://coverartarchive.org/release/$id/back',
      'https://coverartarchive.org/release/not-an-mbid/front',
      '$group-250',
      '$group?other=true',
      '$group#fragment',
    ]) {
      expect(coverArtArchiveThumbnailUrl(value, size: 250), isNull);
    }
  });

  test(
    'applying picked CAA result prefers the original without another lookup',
    () async {
      final covers = _Covers({group: '/local/full.jpg'});
      addTearDown(covers.dispose);
      expect(
        await covers.fetchScrapedCover(group, artist: 'Artist', album: 'Album'),
        '/local/full.jpg',
      );
      expect(covers.requested, [group]);
    },
  );

  test(
    'failed original tries only one smaller copy of the same cover',
    () async {
      final covers = _Covers({'$group-500': '/local/smaller.jpg'});
      addTearDown(covers.dispose);
      expect(
        await covers.fetchScrapedCover(group, artist: 'Artist', album: 'Album'),
        '/local/smaller.jpg',
      );
      expect(covers.requested, [group, '$group-500']);
      final missing = _Covers({});
      addTearDown(missing.dispose);
      expect(
        await missing.fetchScrapedCover(release, artist: 'A', album: 'B'),
        isNull,
      );
      expect(missing.requested, [release, '$release-500']);
    },
  );

  test('non-CAA image keeps existing provider fallback', () async {
    const other = 'https://images.example/cover.jpg';
    final covers = _Covers({'lookup': '/local/lookup.jpg'});
    addTearDown(covers.dispose);
    expect(
      await covers.fetchScrapedCover(other, artist: 'Artist', album: 'Album'),
      '/local/lookup.jpg',
    );
    expect(covers.requested, [other, 'lookup:Artist/Album']);
  });
}
