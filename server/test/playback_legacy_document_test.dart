import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:test/test.dart';
import 'package:ypm_core/ypm_core.dart';
import 'package:ypm_server/services/playback_session_service.dart';
import 'package:ypm_server/src/api.dart';
import 'package:ypm_server/src/auth.dart';
import 'package:ypm_server/src/config.dart';
import 'package:ypm_server/src/db.dart';

void main() {
  late Directory tmp;
  late Db db;
  late Auth auth;
  late Router router;
  late int user;
  late String cookie;
  late PlaybackSessionService playback;
  late String device;
  const instance = 'web-page-instance-01';
  const key = 'doc:player.json';
  const canonical = PlaybackQueueSnapshot(
    tracks: [
      Track(id: 'A', source: 'local', name: 'A'),
      Track(id: 'B', source: 'local', name: 'B'),
    ],
    index: 1,
    positionMs: 12345,
    playing: true,
    repeat: PlaybackRepeatMode.one,
    shuffle: true,
    unshuffled: [1, 0],
    name: 'Fresh',
    from: 'album',
  );

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('webmusic_resume_doc_');
    final config = ServerConfig(
      host: '127.0.0.1',
      port: 0,
      dataDir: tmp.path,
      musicDir: tmp.path,
      musicDirs: [tmp.path],
      webDir: tmp.path,
      publicUrl: '',
      repoUrl: '',
    );
    await config.prepare();
    db = Db.open(config);
    auth = Auth(db);
    user = auth.createUser('listener', 'test-password-one').id;
    cookie = auth.cookieFor(auth.createSession(user));
    router = Router();
    ApiRouter(auth, db).install(router);
    playback = PlaybackSessionService(db);
    device = playback.registerDevice(user, name: 'Browser', platform: 'web').id;
    playback.claimPlayback(user, device, instance: instance);
  });
  tearDown(() async {
    db.close();
    await tmp.delete(recursive: true);
  });

  Future<Response> request(
    String method, {
    bool versioned = false,
    bool escaped = true,
    String? asCookie,
    String? asInstance,
    String? asAccount,
    int revision = 0,
    String doc = key,
  }) => router.call(
    Request(
      method,
      Uri.parse(
        'http://localhost/api/state/${escaped ? Uri.encodeComponent(doc) : doc}${versioned ? '?versioned=1' : ''}',
      ),
      headers: {
        'cookie': asCookie ?? cookie,
        'content-type': 'application/json',
        if (versioned) ...{
          'x-ypm-account': asAccount ?? '$user',
          'x-ypm-state-revision': '$revision',
          'x-ypm-playback-device': device,
          'x-ypm-playback-instance': asInstance ?? instance,
        },
      },
      body: method == 'PUT'
          ? jsonEncode({
              'value': {'old': true},
            })
          : null,
    ),
  );
  Future<Map> body(Response r) async =>
      jsonDecode(await r.readAsString()) as Map;
  // Fixture represents a V2 activation. Negotiation and snapshot mutation are
  // tested in the playback route/service suite rather than by this storage API.
  void activated(PlaybackQueueSnapshot snapshot, int rev) => db.run(
    'UPDATE playback_sessions SET canonical_player=1,authority_version=2,snapshot_json=?,revision=? WHERE user_id=?',
    [jsonEncode(snapshot.toJson()), rev, user],
  );

  test(
    'v1 preserves unversioned persistence and versioned lease/CAS checks',
    () async {
      expect((await request('GET')).statusCode, 204);
      expect((await request('PUT')).statusCode, 200);
      expect(await body(await request('GET', versioned: true)), {
        'revision': 1,
        'present': true,
        'value': {'old': true},
      });
      expect(
        (await request(
          'DELETE',
          versioned: true,
          revision: 1,
          asInstance: 'other-instance-02',
        )).statusCode,
        409,
      );
      expect(
        (await request('DELETE', versioned: true, revision: 0)).statusCode,
        409,
      );
      expect(
        (await request('DELETE', versioned: true, revision: 1)).statusCode,
        200,
      );
      expect((await request('GET')).statusCode, 204);
    },
  );

  test('canonical reads project paused resume state and both write paths reject stale puts/deletes', () async {
    await request('PUT');
    // Verify the historical database key produced by the real Shelf router,
    // not a fixture that silently assumes route captures are already decoded.
    expect(db.readState(user, 'doc%3Aplayer.json'), {'old': true});
    expect(db.readState(user, key), isNull);
    await request('PUT', escaped: false);
    activated(canonical, 7);
    final projected = canonical.toPlayerDocument();
    expect(projected['position'], 12.0);
    expect(projected.containsKey('playing'), isFalse);
    for (final escaped in [true, false]) {
      expect(await body(await request('GET', escaped: escaped)), {
        'value': projected,
      });
      expect(
        await body(await request('GET', versioned: true, escaped: escaped)),
        {
          'value': projected,
          'revision': 7,
          'present': true,
          'playbackManaged': true,
        },
      );
      for (final versioned in [true, false]) {
        for (final method in ['PUT', 'DELETE']) {
          final res = await request(
            method,
            versioned: versioned,
            revision: 7,
            escaped: escaped,
          );
          expect(res.statusCode, 409);
          expect((await body(res))['code'], 'player_state_managed');
        }
      }
    }
    expect(db.readState(user, 'doc%3Aplayer.json'), {'old': true});
    expect(db.readState(user, key), {'old': true});
    expect(playback.readSession(user).revision, 7);
    expect((await request('PUT', doc: 'doc:prefs.json')).statusCode, 200);
  });

  test('release, new unnegotiated lease and cleared queue never resurrect stale per-user state', () async {
    await request('PUT');
    activated(canonical, 7);
    playback.releasePlayback(user, device, instance: instance);
    playback.claimPlayback(user, device, instance: 'web-page-instance-02');
    expect(
      (await body(await request('GET')))['value'],
      canonical.toPlayerDocument(),
    );
    expect((await request('DELETE')).statusCode, 409);
    activated(const PlaybackQueueSnapshot(), 8);
    final cleared = await body(await request('GET', versioned: true));
    expect(cleared['present'], isTrue);
    expect(cleared['value']['tracks'], isEmpty);
    final other = auth.createUser('other', 'test-password-two').id;
    final otherCookie = auth.cookieFor(auth.createSession(other));
    expect((await request('GET', asCookie: otherCookie)).statusCode, 204);
    expect((await request('PUT', asCookie: otherCookie)).statusCode, 200);
    expect(
      (await request(
        'GET',
        versioned: true,
        asCookie: otherCookie,
        asAccount: '$user',
      )).statusCode,
      409,
    );
    expect((await body(await request('GET')))['value']['tracks'], isEmpty);
  });
}
