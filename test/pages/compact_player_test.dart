import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yesplaymusic/data.dart';
import 'package:yesplaymusic/l10n/l10n.dart';
import 'package:yesplaymusic/shell.dart';
import 'package:yesplaymusic/state.dart';
import 'package:yesplaymusic/ui.dart';
import 'package:ypm_core/ypm_core.dart' as m;
import 'package:ypm_core/ypm_core.dart' hide Album, LyricLine, Track;

import 'pages_smoke_test.dart' show appFor, prepareEnv;

class _LyricsSource extends Source {
  _LyricsSource(this._lrc);
  final String _lrc;

  @override
  m.SourceInfo get info => const m.SourceInfo(id: 'test', name: 'Test');

  @override
  Set<String> get ops => const {Op.lyrics};

  @override
  Future<m.Lyrics> lyrics(String id) async => m.Lyrics(lrc: _lrc);
}

/// The bottom bar of a small window: the cover (or the lyrics) and
/// previous / play / next; the volume only while the pointer is over the bar.
void main() {
  late AppState app;

  setUpAll(prepareEnv);

  setUp(() {
    app = AppState()..clearQueue();
  });
  tearDown(() => app.dispose());

  Future<void> frames(WidgetTester t, [int n = 10]) async {
    for (var i = 0; i < n; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> boot(WidgetTester t, double width) async {
    t.view.physicalSize = Size(width, 700);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    app.open('/library/albums');
    await t.pumpWidget(appFor(app));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await frames(t);
    expect(t.takeException(), isNull);
  }

  Finder inBar(Finder f) => find.descendant(of: find.byType(MiniPlayer), matching: f);
  Finder tapTip(String tip) =>
      inBar(find.byWidgetPredicate((w) => w is Tap && w.tip == tip));

  // The bar is hidden unless the queue has a song with a source (`ref`), as
  // every song in the real app has.
  void playPlainTrack() => app.playList(const [
    Track(
      title: '歌',
      artist: '手',
      album: '专',
      cover: '',
      seconds: 200,
      ref: m.Track(id: 'p-1', name: '歌', source: 'test', duration: 200000),
    ),
  ]);

  testWidgets('800 px: previous, play and next are there; the volume is hidden', (t) async {
    playPlainTrack();
    await boot(t, 800);

    expect(tapTip(L.actionPrev), findsOneWidget);
    expect(tapTip(L.actionPlay), findsOneWidget);
    expect(tapTip(L.actionNext), findsOneWidget);
    expect(inBar(find.byType(VolumeSeg)), findsNothing);
    // No lyrics: the cover is shown.
    expect(find.byKey(const ValueKey('compact-lyrics')), findsNothing);
    expect(inBar(find.byType(Cover)), findsOneWidget);
  });

  testWidgets('the volume appears while the pointer is over the bar, and goes away', (t) async {
    playPlainTrack();
    await boot(t, 800);
    final play = tapTip(L.actionPlay);

    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(2, 2));
    addTearDown(mouse.removePointer);
    await mouse.moveTo(t.getCenter(play));
    await frames(t);
    expect(inBar(find.byType(VolumeSeg)), findsOneWidget);

    await mouse.moveTo(const Offset(2, 2));
    await frames(t);
    expect(inBar(find.byType(VolumeSeg)), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('a wide window keeps the full bar with the volume always there', (t) async {
    playPlainTrack();
    await boot(t, 1280);
    expect(inBar(find.byType(VolumeSeg)), findsOneWidget);
    expect(tapTip(L.actionPlay), findsOneWidget);
    expect(find.byKey(const ValueKey('compact-lyrics')), findsNothing);
  });

  testWidgets('with lyrics the small bar shows them instead of the cover', (t) async {
    const first = '第一句歌词在这里';
    const second = '第二句歌词在这里';
    app.sources.add(_LyricsSource('[00:01.00]$first\n[00:20.00]$second'));
    app.playList(const [
      Track(
        title: '歌',
        artist: '手',
        album: '专',
        cover: '',
        seconds: 90,
        ref: m.Track(id: 'l-1', name: '歌', source: 'test', duration: 90000),
      ),
    ]);
    await boot(t, 800);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await frames(t);
    expect(app.lyricLines, hasLength(2));

    expect(find.byKey(const ValueKey('compact-lyrics')), findsOneWidget);
    expect(inBar(find.byType(Cover)), findsNothing);
    expect(inBar(find.text(first)), findsOneWidget);
    expect(inBar(find.text(second)), findsOneWidget);
    // Controls are still there, and the bar does not overflow.
    expect(tapTip(L.actionPlay), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('a phone-sized window fits the cover and the three buttons', (t) async {
    playPlainTrack();
    await boot(t, 360);
    expect(t.takeException(), isNull);
    final right = t.getBottomRight(tapTip(L.actionNext)).dx;
    expect(right, lessThanOrEqualTo(360));
  });
}
