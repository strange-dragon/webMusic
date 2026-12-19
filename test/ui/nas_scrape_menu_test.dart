import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yesplaymusic/backend/api.dart';
import 'package:yesplaymusic/data.dart';
import 'package:yesplaymusic/menus.dart';
import 'package:yesplaymusic/state.dart';
import 'package:ypm_core/ypm_core.dart' as m;

import '../pages/pages_smoke_test.dart' show appFor, prepareEnv;

class _CombinedSource extends m.Source {
  @override
  final info = const m.SourceInfo(id: 'fixture', name: 'Fixture');

  @override
  Set<String> get ops => const {};
}

void main() {
  setUpAll(prepareEnv);

  testWidgets('only approved NAS song and album gain native scrape actions', (
    tester,
  ) async {
    final requests = <http.Request>[];
    const suffix = 'verified';
    http.runWithClient(
      () {
        Api.instance.base = 'http://fixture.invalid';
      },
      () => MockClient((request) async {
        requests.add(request);
        if (request.url.path.endsWith('/nas-target')) {
          final args = request.url.queryParameters;
          if (args['source'] == 'fixture' &&
              (args['id'] ?? '').endsWith(suffix)) {
            return http.Response(
              jsonEncode({
                'title': 'Canonical ${args['kind']}',
                'artist': 'Canonical artist',
                'revision': 'synthetic-revision',
              }),
              200,
            );
          }
          return http.Response('{}', 404);
        }
        return http.Response('{"results":[]}', 200);
      }),
    );
    addTearDown(() => Api.instance.base = '');
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = AppState()..sources.add(_CombinedSource());
    addTearDown(app.dispose);
    late BuildContext context;
    await tester.pumpWidget(
      appFor(
        app,
        child: Builder(
          builder: (ctx) {
            context = ctx;
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    Track song(String id) =>
        Track.of(m.Track(id: id, source: 'fixture', name: 'Plugin title'));
    final accepted = trackMenu(context, song('local:nas:$suffix'));
    final rejected = trackMenu(context, song('local:nas:unknown'));
    final online = trackMenu(context, song('online-song'));
    final album = albumMenu(
      context,
      const Album(
        id: '@fixture/local-album:nas:$suffix',
        title: 'Plugin title',
        artist: '',
        cover: '',
        year: 2000,
        spine: 0,
      ),
    );
    await tester.pump();
    final songItem = (await accepted.more)!.groups.expand((g) => g).single;
    expect(songItem.id, 'scrapeTrack');
    expect((await rejected.more)!.groups.expand((g) => g), isEmpty);
    expect(online.more, isNull);
    expect(
      (await album.more)!.groups.expand((g) => g).single.id,
      'scrapeAlbum',
    );
    expect(
      requests.where((r) => r.url.queryParameters['id'] == 'online-song'),
      isEmpty,
    );

    songItem.onTap!();
    await tester.pump();
    expect(requests.last.url.path, '/api/library/scrape/search-track');
    expect(requests.last.url.queryParameters['title'], 'Canonical track');
    expect(requests.last.url.queryParameters['artist'], 'Canonical artist');
    expect(requests.where((r) => r.url.path.endsWith('/apply-track')), isEmpty);
  });
}
