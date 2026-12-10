import 'package:test/test.dart';
import 'package:ypm_server/services/acoustid_service.dart';
import 'package:ypm_server/services/scrape/kuwo_provider.dart';
import 'package:ypm_server/services/scrape/lyrics.dart';
import 'package:ypm_server/services/scrape/scrape_hub.dart';
import 'package:ypm_server/services/scrape/zh_convert.dart';

void main() {
  test('toSimplified converts traditional characters and leaves the rest', () {
    expect(toSimplified('周杰倫 晴天'), '周杰伦 晴天');
    expect(toSimplified('陳奕迅 十年'), '陈奕迅 十年');
    expect(toSimplified('Taylor Swift'), 'Taylor Swift');
    expect(toSimplified('起风了'), '起风了');
  });

  test('ScrapedLyrics builds and recognises LRC', () {
    final lrc = ScrapedLyrics.fromTimedLines([(65.5, 'hello'), (3.0, 'x')]);
    expect(lrc.split('\n').first, '[01:05.50]hello');
    expect(ScrapedLyrics(lrc: lrc).isTimed, isTrue);
    expect(const ScrapedLyrics(lrc: 'just words').isTimed, isFalse);
    expect(const ScrapedLyrics().isEmpty, isTrue);
  });

  test('match score: exact title and artist beat a cover version', () {
    final hub = ScrapeHub();
    addTearDown(hub.dispose);
    final exact = hub.matchScore('晴天', '周杰伦', '晴天', '周杰伦');
    final cover = hub.matchScore('晴天', '周杰伦', '晴天', '某翻唱歌手');
    final traditional = hub.matchScore('晴天', '周杰伦', '晴天', '周杰倫');
    expect(exact, greaterThanOrEqualTo(7));
    expect(cover, lessThan(7));
    expect(traditional, exact);
  });

  test('AcoustID answers become results, best score first', () {
    final results = AcoustIdService.parse({
      'status': 'ok',
      'results': [
        {
          'score': 0.4,
          'recordings': [
            {'id': 'low', 'title': 'Low', 'artists': [], 'releasegroups': []},
          ],
        },
        {
          'score': 0.98,
          'recordings': [
            {
              'id': 'rec-1',
              'title': 'Song',
              'artists': [
                {'id': 'a-1', 'name': 'Someone'},
              ],
              'releasegroups': [
                {'id': 'rg-1', 'title': 'Album'},
              ],
            },
          ],
        },
      ],
    });
    expect(results.map((r) => r.id), ['rec-1', 'low']);
    expect(results.first.artist, 'Someone');
    expect(results.first.album, 'Album');
    expect(results.first.coverUrl, contains('release-group/rg-1'));
    expect(AcoustIdService.parse({'status': 'error'}), isEmpty);
  });

  test('Kuwo answers: songs with nested objects are read whole', () {
    // Shape of a real answer: single quotes, &nbsp;, nested {...} per song.
    const body =
        "{'TOTAL':'2','abslist':["
        "{'ARTIST':'周杰伦','ALBUM':'','ALBUMID':'0','MUSICRID':'MUSIC_51685512',"
        "'NAME':'晴天&nbsp;(KTV版伴奏)','SONGNAME':'晴天&nbsp;(KTV版伴奏)',"
        "'audiobookpayinfo':{'download':'0','play':'0'},'mvpayinfo':{'down':'0'},"
        "'tail':'x'},"
        "{'ARTIST':'周杰伦;方文山','ALBUM':'叶惠美','ALBUMID':'1293','MUSICRID':'MUSIC_5',"
        "'SONGNAME':'晴天','info':'it\\'s fine'}"
        "],'other':[{'ARTIST':'not in the list'}]}";
    final songs = KuwoProvider.parseObjects(body, 'abslist');
    expect(songs, hasLength(2));
    expect(songs[0]['SONGNAME'], '晴天 (KTV版伴奏)');
    expect(songs[0]['MUSICRID'], 'MUSIC_51685512');
    expect(songs[0]['tail'], 'x');
    expect(songs[1]['ALBUM'], '叶惠美');
    expect(songs[1]['info'], "it's fine");
    expect(KuwoProvider.parseObjects(body, 'missing'), isEmpty);
  });
}
