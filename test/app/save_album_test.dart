import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:yesplaymusic/data.dart';
import 'package:yesplaymusic/state.dart';
import 'package:ypm_core/ypm_core.dart' as m;
import 'package:ypm_core/ypm_core.dart' hide Album, LyricLine, Track;

class _AlbumSaveSource extends Source {
  @override
  final info = const m.SourceInfo(id: 'demo', name: 'Demo');

  @override
  final ops = {Op.saveAlbum};

  final calls = <(String, bool)>[];
  final pending = <Completer<void>>[];

  @override
  Future<void> saveAlbum(String id, bool on) {
    calls.add((id, on));
    final c = Completer<void>();
    pending.add(c);
    return c.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppState app;
  late _AlbumSaveSource src;
  const album = Album(
    id: '@demo/al42',
    title: 'Indie Collection',
    artist: 'Various Artists',
    cover: '',
    year: 2024,
    spine: 42,
  );

  setUp(() {
    app = AppState();
    src = _AlbumSaveSource();
    app.sources.add(src);
  });

  tearDown(() => app.dispose());

  test('saves, ignores concurrent taps, and unsaves', () async {
    unawaited(app.toggleSaveAlbum(album));
    expect(app.savedAlbums, contains(album.id));

    unawaited(app.toggleSaveAlbum(album));
    expect(src.calls, [('al42', true)]);

    src.pending.single.complete();
    await pumpEventQueue();
    expect(app.savedAlbums, contains(album.id));

    unawaited(app.toggleSaveAlbum(album));
    expect(app.savedAlbums, isNot(contains(album.id)));
    expect(src.calls, [('al42', true), ('al42', false)]);

    src.pending.last.complete();
    await pumpEventQueue();
    expect(app.savedAlbums, isNot(contains(album.id)));
  });

  test('reverts savedAlbums on error and allows retry', () async {
    unawaited(app.toggleSaveAlbum(album));
    expect(app.savedAlbums, contains(album.id));

    src.pending.single.completeError(
      const SourceError(SourceErrorKind.failed, 'boom'),
    );
    await pumpEventQueue();
    expect(app.savedAlbums, isNot(contains(album.id)));

    unawaited(app.toggleSaveAlbum(album));
    expect(src.calls, [('al42', true), ('al42', true)]);
    src.pending.last.complete();
    await pumpEventQueue();
    expect(app.savedAlbums, contains(album.id));
  });
}
