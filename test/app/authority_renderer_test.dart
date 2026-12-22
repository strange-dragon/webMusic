import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yesplaymusic/backend/api.dart';
import 'package:yesplaymusic/backend/store.dart';
import 'package:yesplaymusic/data.dart';
import 'package:yesplaymusic/state.dart';
import 'package:ypm_core/ypm_core.dart' as m;

class _ArtistFixture extends m.Source {
  @override
  final info = const m.SourceInfo(id: 'artist-fixture', name: 'Fixture');
  @override
  final ops = {m.Op.artist};
  @override
  Future<m.ArtistPage> artist(String id) async => m.ArtistPage(
    artist: m.Artist(id: id, name: 'Artist'),
    tracks: [
      for (var i = 1; i <= 6; i++) m.Track(id: 'song-$i', name: 'Song $i'),
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('the UI waits for canonical queue decisions and never inserts a competing entry', () async {
    final invoked = Completer<void>(), answer = Completer<void>();
    const account = 7593;
    var revision = 1, owner = false;
    var from = '', name = '';
    final delivered = <String>[];
    final tracks = <Map<String, Object?>>[];
    Map<String, Object?> session() => {
      'activeDeviceId': owner ? 'render-device' : null,
      'ownsLease': owner,
      'revision': revision,
      'authorityVersion': 2,
      'leaseExpiresAt': DateTime.now()
          .add(const Duration(minutes: 2))
          .millisecondsSinceEpoch,
      'snapshot': {
        'tracks': List.of(tracks),
        'from': from,
        'name': name,
        'index': 0,
        'positionMs': 0,
        'playing': false,
      },
    };
    http.Response reply(Map<String, Object?> body) =>
        http.Response(jsonEncode(body), 200);
    final client = MockClient((req) async {
      final path = req.url.path;
      if (path.endsWith('/devices')) {
        return reply(
          req.method == 'GET'
              ? {
                  'devices': [
                    {'id': 'render-device'},
                  ],
                }
              : {
                  'device': {'id': 'render-device'},
                },
        );
      }
      if (path.endsWith('/claim')) owner = true;
      if (path.endsWith('/release')) owner = false;
      if (path.endsWith('/commands')) {
        return reply({
          'commands': [],
          'serverTimeMs': DateTime.now().millisecondsSinceEpoch,
        });
      }
      if (path.endsWith('/intent')) {
        final body = jsonDecode(req.body) as Map;
        expect(req.headers['x-ypm-account'], '$account');
        expect(body['expectedRevision'], revision);
        delivered.add(body['action'] as String);
        if (body['action'] == 'addNext') {
          expect(body['payload']['track']['id'], 'clicked');
          invoked.complete();
          await answer.future;
          // Deliberately normalized by the server. It must be the sole displayed
          // entry, not appended to an optimistic local copy of the UI track.
          tracks.add(
            const m.Track(
              id: 'chosen',
              name: 'Canonical',
              source: 'local',
            ).toJson(),
          );
        } else if (body['action'] == 'replaceQueue') {
          final payload = (body['payload'] as Map).cast<String, Object?>();
          final original = (payload['tracks'] as List)
              .cast<Map<String, Object?>>();
          expect(original.map((e) => e['id']), [
            for (var i = 1; i <= 6; i++) 'song-$i',
          ]);
          expect(payload['shuffleOnce'], true);
          expect(payload.containsKey('shuffled'), false);
          expect(payload['from'], 'artist:artist-fixture/a1');
          expect(payload['name'], 'Artist');
          from = payload['from'] as String;
          name = payload['name'] as String;
          // A deterministic server-selected order, without changing shuffle mode.
          tracks
            ..clear()
            ..addAll(original.reversed);
        } else {
          expect(body['action'], 'clearQueue');
          from = name = '';
          tracks.clear();
        }
        revision++;
        return reply({
          'session': session(),
          'transition': {'seek': false, 'restart': false},
        });
      }
      expect(
        path.split('/').last,
        anyOf('claim', 'heartbeat', 'release', 'activate'),
      );
      return reply({'session': session()});
    });
    await http.runWithClient(() async {
      // First access inside the test's HTTP zone: the production UI and Store
      // are wired exactly as at an authenticated application launch.
      final api = Api.instance
        ..user = const ApiUser(id: account, name: 'test', isAdmin: false);
      final store = Store.instance;
      expect(await store.restoreDocuments(account, const []), true);
      final player = AppState();
      try {
        player.startPlaybackSync();
        player.addNext(
          Track.of(
            const m.Track(id: 'clicked', name: 'Clicked', source: 'local'),
          ),
        );
        await invoked.future.timeout(const Duration(seconds: 5));
        expect(player.queue, isEmpty);
        answer.complete();
        Future<void> until(bool Function() condition) async {
          final deadline = DateTime.now().add(const Duration(seconds: 3));
          while (!condition() && DateTime.now().isBefore(deadline)) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
          expect(condition(), true);
        }

        await until(() => player.queue.isNotEmpty);
        expect(player.track.ref?.id, 'chosen');
        expect(player.playing, false);
        player.sources.add(_ArtistFixture());
        await player.playArtistShuffle(
          'artist-fixture',
          id: 'a1',
          name: 'Artist',
        );
        await until(() => player.queue.length == 6);
        expect(player.queue.map((t) => t.ref?.id), [
          for (var i = 6; i >= 1; i--) 'song-$i',
        ]);
        expect(player.queueFrom, 'artist:artist-fixture/a1');
        expect(player.queueName, 'Artist');
        expect(player.shuffle, false);
        player.clearQueue();
        await until(() => player.queue.isEmpty);
        expect(delivered, ['addNext', 'replaceQueue', 'clearQueue']);
      } finally {
        if (!answer.isCompleted) answer.complete();
        player.dispose();
        store.deactivate();
        api.user = null;
      }
    }, () => client);
  });
}
