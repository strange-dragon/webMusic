import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yesplaymusic/backend/api.dart';

void main() {
  test(
    'NAS scrape uses the verified target, never a browser-supplied file path',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final api = Api.instance;
      api.base = 'http://127.0.0.1:${server.port}';
      api.bearerToken = 'synthetic-native-test';
      final applied = <Map>[];
      server.listen((request) async {
        final reply = request.response;
        reply.headers.contentType = ContentType.json;
        if (request.uri.path.endsWith('/nas-target')) {
          final args = request.uri.queryParameters;
          if (request.headers.value('authorization') !=
                  'Bearer synthetic-native-test' ||
              args['source'] != 'fixture' ||
              args['id'] != 'local:nas:fixture-opaque') {
            reply.statusCode = 404;
          } else {
            reply.write(
              jsonEncode({
                'title': 'Canonical',
                'artist': 'Fixture',
                'revision': 'approved',
              }),
            );
          }
        } else {
          applied.add(
            jsonDecode(await utf8.decoder.bind(request).join()) as Map,
          );
          reply.write(jsonEncode({'ok': true, 'updated': 1}));
        }
        await reply.close();
      });
      addTearDown(() async {
        api.base = '';
        api.bearerToken = null;
        await server.close(force: true);
      });
      expect(
        await api.nasScrapeTarget('fixture', 'track', 'online-track'),
        isNull,
      );
      final target = await api.nasScrapeTarget(
        'fixture',
        'track',
        'local:nas:fixture-opaque',
      );
      expect(target?.title, 'Canonical');
      expect(
        await api.applyScrapedTrack(
          '/disallowed',
          ScrapedTrack(
            id: 'provider-track',
            title: 'Example',
            artist: 'Fixture',
          ),
          nasTarget: target!,
        ),
        isTrue,
      );
      expect(applied.single['nasTarget'], {
        'source': 'fixture',
        'id': 'local:nas:fixture-opaque',
        'revision': 'approved',
      });
      expect(applied.single.containsKey('filePath'), isFalse);
      expect(
        await api.applyScrapedAlbum(
          'al:local',
          ScrapedAlbum(id: 'album', title: 'Album', artist: 'Fixture'),
        ),
        1,
      );
      expect(applied.last['albumId'], 'al:local');
      expect(applied.last.containsKey('nasTarget'), isFalse);
    },
  );
}
