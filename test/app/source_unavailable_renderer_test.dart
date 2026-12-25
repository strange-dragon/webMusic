import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yesplaymusic/backend/api.dart';
import 'package:yesplaymusic/backend/store.dart';
import 'package:yesplaymusic/data.dart';
import 'package:yesplaymusic/music/player.dart';
import 'package:yesplaymusic/plugin/plugin_source.dart';
import 'package:yesplaymusic/state.dart';
import 'package:ypm_core/ypm_core.dart' as m;

// No media bytes or upstream provider requests: a fake output accepts only
// the synthetic OK track and never opens its URL.
class _Output implements PlaybackEngine {
  final opened = <String>[];
  @override
  Future<Duration> readDuration() async => Duration.zero;
  @override
  Duration get duration => Duration.zero;
  @override
  Future<void> open(
    m.AudioStream stream, {
    required String key,
    bool play = true,
    Duration? start,
    String rg = 'no',
    double gainDb = 0,
  }) async => opened.add(key);
  @override
  dynamic noSuchMethod(Invocation i) {
    if (i.isGetter || i.isSetter) return null;
    return Future<void>.value();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('renderer reports typed unavailable; only server moves queue; retry and non-track failures stay put', () async {
    const account = 87934;
    var owner = false, rev = 1;
    var snapshot = const m.PlaybackQueueSnapshot();
    final intents = <String>[];
    final firstFailure = Completer<void>(), release = Completer<void>();
    final slowStarted = Completer<void>(), slowRelease = Completer<void>();
    final output = _Output(), old = AppState.engineFactory;
    AppState.engineFactory = () => output;
    addTearDown(() => AppState.engineFactory = old);
    Map<String, Object?> session() => {
      'activeDeviceId': owner ? 'speaker' : null,
      'ownsLease': owner,
      'revision': rev,
      'authorityVersion': 2,
      'supportsSourceUnavailable': true,
      'leaseExpiresAt': DateTime.now()
          .add(const Duration(minutes: 2))
          .millisecondsSinceEpoch,
      'snapshot': snapshot.toJson(),
    };
    http.Response json(Map<String, Object?> j) =>
        http.Response(jsonEncode(j), 200);
    final client = MockClient((r) async {
      final path = r.url.path;
      if (path.endsWith('/devices')) {
        return json(
          r.method == 'GET'
              ? {
                  'devices': [
                    {'id': 'speaker'},
                  ],
                }
              : {
                  'device': {'id': 'speaker'},
                },
        );
      }
      if (path.endsWith('/claim')) owner = true;
      if (path.endsWith('/release')) owner = false;
      if (path.endsWith('/commands')) {
        return json({
          'commands': [],
          'serverTimeMs': DateTime.now().millisecondsSinceEpoch,
        });
      }
      if (path.endsWith('/invoke')) {
        final b = jsonDecode(r.body) as Map;
        final id = b['params']?['id'];
        if (b['op'] == 'lyrics') return json({'data': {}});
        if (b['op'] != 'stream') return json({'data': []});
        if (id == 'slow' && !slowStarted.isCompleted) {
          slowStarted.complete();
          await slowRelease.future;
        }
        if (id == 'ok') {
          return json({
            'data': {'url': '/api/stream/fixture/ok', 'type': 'hls'},
          });
        }
        return json({
          'errorKind': id == 'login' ? 'signIn' : 'unavailable',
          'error': 'fixture',
        });
      }
      if (path.endsWith('/ui-dialog')) return json({});
      if (path.endsWith('/intent')) {
        final b = jsonDecode(r.body) as Map, action = b['action'] as String;
        expect(b['expectedRevision'], rev);
        intents.add(action);
        if (action == 'sourceUnavailable' && !firstFailure.isCompleted) {
          firstFailure.complete();
          await release.future;
        }
        final projected = m.reducePlaybackIntent(
          snapshot,
          action,
          (b['payload'] as Map).cast(),
        );
        snapshot = projected.snapshot;
        rev++;
        return json({'session': session(), 'transition': projected.transition});
      }
      if (path.endsWith('/observe')) return json({'session': session()});
      return json({'session': session()});
    });
    Future<void> until(bool Function() yes) async {
      final end = DateTime.now().add(const Duration(seconds: 12));
      while (!yes() && DateTime.now().isBefore(end)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(yes(), true);
    }

    await http.runWithClient(() async {
      final api = Api.instance
        ..user = const ApiUser(id: account, name: 'fixture', isAdmin: false);
      final store = Store.instance;
      expect(await store.restoreDocuments(account, const []), true);
      final app = AppState();
      final src = PluginSource.fromJson({
        'manifest': {'id': 'fixture', 'name': 'Fixture', 'version': '1.0.0'},
        'exports': ['stream'],
      });
      app.sources.add(src);
      Track t(String id) =>
          Track.of(m.Track(id: id, name: id, source: 'fixture'));
      try {
        app.startPlaybackSync();
        app.playList([t('bad'), t('ok')]);
        await firstFailure.future.timeout(const Duration(seconds: 12));
        expect(app.index, 0);
        release.complete();
        await until(() => output.opened.contains('fixture:ok'));
        expect(app.index, 1);
        expect(app.playing, true);
        app.playList([t('a'), t('b')]);
        await until(
          () =>
              snapshot.currentTrack?.id == 'b' &&
              !snapshot.playing &&
              !app.playing,
        );
        expect(intents.where((s) => s == 'sourceUnavailable').length, 3);
        app.playList([t('login'), t('ok')]);
        await until(() => app.track.ref?.id == 'login' && !app.playing);
        expect(intents.where((s) => s == 'sourceUnavailable').length, 3);
        app.playList([t('slow'), t('ok')]);
        await slowStarted.future.timeout(const Duration(seconds: 12));
        app.playQueueAt(1);
        await until(() => app.index == 1);
        slowRelease.complete();
        await until(() => output.opened.length >= 2);
        expect(intents.where((s) => s == 'sourceUnavailable').length, 3);
      } finally {
        if (!release.isCompleted) release.complete();
        if (!slowRelease.isCompleted) slowRelease.complete();
        app.dispose();
        store.deactivate();
        api.user = null;
      }
    }, () => client);
  });
}
