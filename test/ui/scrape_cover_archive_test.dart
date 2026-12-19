import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yesplaymusic/backend/api.dart';
import 'package:yesplaymusic/cache/image_cache.dart';
import 'package:yesplaymusic/state.dart';
import 'package:yesplaymusic/ui.dart';
import 'package:yesplaymusic/widgets/scrape_dialog.dart';

import '../pages/pages_smoke_test.dart' show appFor, prepareEnv;

const caa =
    'https://coverartarchive.org/release-group/'
    '76df3287-6cda-33eb-8e9a-044b5e15ffdd/front';

void main() {
  setUpAll(prepareEnv);

  testWidgets(
    'scrape preview uses the same-origin thumbnail and retains the original',
    (tester) async {
      http.runWithClient(
        () {
          Api.instance.base = 'http://fixture.invalid';
        },
        () => MockClient(
          (request) async => http.Response(
            jsonEncode({
              'results': [
                {
                  'id': 'fixture-album',
                  'title': 'Example Album',
                  'artist': 'Fixture',
                  'source': 'musicbrainz',
                  'coverUrl': caa,
                },
              ],
            }),
            200,
          ),
        ),
      );
      addTearDown(() => Api.instance.base = '');
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final app = AppState();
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
      var applied = false;
      unawaited(
        showScrapeAlbumDialog(
          context,
          initialArtist: 'Fixture',
          initialAlbum: 'Example Album',
          albumId: 'fixture-local',
          onApplied: (_) => applied = true,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final thumbnail = tester.widget<Cover>(
        find.byWidgetPredicate(
          (widget) => widget is Cover && widget.id == '$caa-250',
        ),
      );
      final original = thumbnail.unavailable as Cover;
      expect(original.id, caa);
      expect(original.unavailable, isNotNull);
      expect(coverUri(thumbnail.id).path, '/api/img');
      expect(coverUri(thumbnail.id).queryParameters['u'], '$caa-250');
      expect(coverUri(thumbnail.id).queryParameters['v'], '2');
      expect(applied, isFalse);
    },
  );
}
