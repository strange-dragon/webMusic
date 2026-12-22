import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ypm_core/ypm_core.dart' as m;
import 'package:yesplaymusic/data.dart';
import 'package:yesplaymusic/pages/playlist.dart';
import 'package:yesplaymusic/state.dart';

import 'pages_smoke_test.dart' show appFor, prepareEnv;

Track _track(String title, String album) => Track(
  title: title,
  artist: 'Artist',
  album: album,
  cover: '',
  seconds: 180,
);

class _Editable extends m.Source {
  @override
  final info = const m.SourceInfo(id: 'demo', name: 'Demo');

  @override
  Set<String> get ops => {m.Op.movePlaylistTrack};

  (String, int, int)? moved;

  @override
  Future<void> movePlaylistTrack(String id, int from, int to) async {
    moved = (id, from, to);
  }
}

void main() {
  setUpAll(prepareEnv);

  testWidgets('only complete editable playlists can persist order', (t) async {
    t.view.physicalSize = const Size(1440, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppState();
    addTearDown(app.dispose);
    final source = _Editable();
    app.sources.add(source);
    Future<void> show(String editable, int count) async {
      final data = PlaylistData(
        name: 'List',
        owner: 'Tester',
        description: '',
        cover: '',
        editable: editable,
        count: count,
        rows: [
          for (final id in ['1', '2', '3'])
            (
              track: Track.of(m.Track(source: 'demo', id: id, name: 'S$id')),
              added: '',
            ),
        ],
      );
      // appFor installs its child via Overlay.initialEntries.
      await t.pumpWidget(
        KeyedSubtree(
          key: ValueKey((editable, count)),
          child: appFor(app, child: PlaylistPage(data: data)),
        ),
      );
      await t.pump(const Duration(milliseconds: 500));
    }

    final handles = find.byType(ReorderableDragStartListener);
    await show('', 3);
    expect(handles, findsNothing);
    await show('10', 4);
    expect(handles, findsNothing);
    await show('10', 3);
    expect(handles, findsNWidgets(3));
    final list = t.widget<ReorderableList>(find.byType(ReorderableList));
    list.onReorderItem!(0, 2);
    await t.pump();
    expect(source.moved, ('10', 0, 2));
  });

  testWidgets('playlist Title A–Z and Album A–Z sort Chinese by Pinyin', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final app = AppState();
    addTearDown(app.dispose);

    final data = PlaylistData(
      name: '中文测试歌单',
      owner: 'Tester',
      description: '',
      cover: '',
      rows: [
        (track: _track('晴天', '叶惠美'), added: ''),
        (track: _track('夜曲', '十一月的萧邦'), added: ''),
        (track: _track('安静', '范特西'), added: ''),
        (track: _track('Banana', 'Bravo'), added: ''),
        (track: _track('爱在西元前', '范特西'), added: ''),
        (track: _track('Apple', '八度空间'), added: ''),
      ],
    );

    await tester.pumpWidget(appFor(app, child: PlaylistPage(data: data)));
    await tester.pump(const Duration(milliseconds: 500));

    double topOf(String text) => tester.getTopLeft(find.text(text).first).dy;

    // Switch to Title A–Z ("标题 A-Z").
    await tester.tap(find.text('标题 A-Z'));
    await tester.pump(const Duration(milliseconds: 500));

    // Expected Pinyin A–Z order:
    // 爱在西元前 (ai...) < 安静 (an...) < Apple (apple) < Banana (banana) < 晴天 (qing...) < 夜曲 (ye...)
    final byTitle = ['爱在西元前', '安静', 'Apple', 'Banana', '晴天', '夜曲'];
    for (var i = 0; i < byTitle.length - 1; i++) {
      expect(
        topOf(byTitle[i]),
        lessThan(topOf(byTitle[i + 1])),
        reason: '${byTitle[i]} should appear above ${byTitle[i + 1]}',
      );
    }

    // Switch to Album A–Z ("专辑 A-Z").
    await tester.tap(find.text('专辑 A-Z'));
    await tester.pump(const Duration(milliseconds: 500));

    // Expected album Pinyin A–Z order:
    // 八度空间 (ba...) -> Apple
    // Bravo (bravo) -> Banana
    // 范特西 (fan...) -> 安静 / 爱在西元前
    // 十一月的萧邦 (shi...) -> 夜曲
    // 叶惠美 (ye...) -> 晴天
    expect(topOf('Apple'), lessThan(topOf('Banana')));
    expect(topOf('Banana'), lessThan(topOf('安静')));
    expect(topOf('安静'), lessThan(topOf('夜曲')));
    expect(topOf('夜曲'), lessThan(topOf('晴天')));
    expect(tester.takeException(), isNull);
  });
}
