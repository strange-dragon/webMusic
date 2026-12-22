import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';
import 'package:test/test.dart';
import 'package:ypm_core/ypm_core.dart';
import 'package:ypm_server/library/local_source.dart';
import 'package:ypm_server/src/api.dart';
import 'package:ypm_server/src/auth.dart';
import 'package:ypm_server/src/config.dart';
import 'package:ypm_server/src/db.dart';
import 'package:ypm_server/src/library_routes.dart';
import 'package:ypm_server/src/media.dart';

void main() {
  late Directory tmp;
  late ServerConfig config;
  late Db db;
  late HttpServer server;
  late http.Client client;
  late Uri base;
  late String adminCookie;
  late String memberCookie;
  late _GatedSource source;
  late Directory firstFolder;
  late LibraryRoutes library;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('webmusic_library_routes_');
    firstFolder = await Directory('${tmp.path}/first').create();
    config = ServerConfig(
      host: '127.0.0.1',
      port: 0,
      dataDir: tmp.path,
      musicDir: firstFolder.path,
      musicDirs: [firstFolder.path],
      webDir: tmp.path,
      publicUrl: '',
      repoUrl: 'https://github.com/strange-dragon/webMusic',
    );
    await config.prepare();
    db = Db.open(config);
    final auth = Auth(db);
    final admin = auth.createUser(
      'library-admin',
      'library-admin-password',
      admin: true,
    );
    adminCookie = auth.cookieFor(auth.createSession(admin.id));

    final member = auth.createUser('library-member', 'library-member-password');
    memberCookie = auth.cookieFor(auth.createSession(member.id));
    source = _GatedSource(
      folders: [firstFolder.path],
      cacheDir: config.coverCacheDir,
    );
    library = LibraryRoutes(config: config, source: source, db: db);
    final media = MediaRoutes(
      config: config,
      resolve: (_, _, _, _) async => null,
    );
    final router = Router();
    library.install(router, ApiRouter(auth, db), media);
    server = await shelf_io.serve(router, InternetAddress.loopbackIPv4, 0);
    base = Uri.parse('http://127.0.0.1:${server.port}');
    client = http.Client();
  });

  tearDown(() async {
    client.close();
    await server.close(force: true);
    source.releaseIfNeeded();
    await library.service.stopScan();
    db.close();
    await tmp.delete(recursive: true);
  });

  test(
    'repeated automatic scans return the current index during cooldown',
    () async {
      final headers = {'cookie': adminCookie};
      final first = await client.post(
        base.resolve('/api/library/scan'),
        headers: headers,
      );
      expect(first.statusCode, 200);
      expect((jsonDecode(first.body) as Map)['count'], 0);

      final repeated = await client.post(
        base.resolve('/api/library/scan'),
        headers: headers,
      );
      expect(repeated.statusCode, 200);
      final payload = jsonDecode(repeated.body) as Map;
      expect(payload['skipped'], 'cooldown');
      expect(payload['count'], 0);

      final manual = await client.post(
        base.resolve('/api/library/scan?full=1'),
        headers: headers,
      );
      expect(manual.statusCode, 429);
    },
  );

  Future<Map<String, Object?>> status(String cookie) async {
    final response = await client.get(
      base.resolve('/api/library/scan'),
      headers: {'cookie': cookie},
    );
    expect(response.statusCode, 200);
    return (jsonDecode(response.body) as Map).cast<String, Object?>();
  }

  Future<Map<String, Object?>> index(String cookie) async {
    final response = await client.get(
      base.resolve('/api/library'),
      headers: {'cookie': cookie},
    );
    expect(response.statusCode, 200);
    return (jsonDecode(response.body) as Map).cast<String, Object?>();
  }

  test(
    'member can follow a startup scan and receive the finished WAV index',
    () async {
      await _writeWav(File('${firstFolder.path}/one.wav'));
      source.gate = Completer<void>();
      final complete = library.scan();
      final early = await index(memberCookie);
      expect(early, containsPair('count', 0));
      expect(early, containsPair('scanning', true));

      final denied = await client.post(
        base.resolve('/api/library/scan?async=1'),
        headers: {'cookie': memberCookie},
      );
      expect(denied.statusCode, 403);
      final joined = await client.post(
        base.resolve('/api/library/scan?async=1'),
        headers: {'cookie': adminCookie},
      );
      expect(joined.statusCode, 202);
      final accepted = jsonDecode(joined.body) as Map;
      expect(accepted, containsPair('scanId', early['scanId']));
      expect(accepted, containsPair('tracks', 0));

      source.releaseIfNeeded();
      expect(await complete, containsPair('scanning', false));
      expect(await status(memberCookie), containsPair('outcome', 'complete'));
      expect(await index(memberCookie), containsPair('count', 1));
      expect(source.runs, [false]);
    },
  );

  test(
    'folder edits queue one full pass with the latest directories',
    () async {
      await _writeWav(File('${firstFolder.path}/one.wav'));
      final second = await Directory('${tmp.path}/second').create();
      final third = await Directory('${tmp.path}/third').create();
      await _writeWav(File('${second.path}/two.wav'));
      await _writeWav(File('${third.path}/three.wav'));
      source.gate = Completer<void>();
      final initial = library.scan();
      Future<void> edit(Directory directory, {bool remove = false}) async {
        final response = await client.post(
          base.resolve('/api/library/folders?async=1'),
          headers: {'cookie': adminCookie, 'content-type': 'application/json'},
          body: jsonEncode({'path': directory.path, 'remove': remove}),
        );
        expect(response.statusCode, 202);
        expect(jsonDecode(response.body), containsPair('scanId', 1));
      }

      await edit(second);
      await edit(third);
      await edit(firstFolder, remove: true);
      expect(library.service.foldersNeedScan, isTrue);
      source.releaseIfNeeded();
      await initial;
      expect(source.runs, [false, true]);
      expect(library.service.foldersNeedScan, isFalse);
      final result = await index(memberCookie);
      expect(result, containsPair('scanning', false));
      expect(result, containsPair('count', 2));
      expect(result['folders'], [second.path, third.path]);
      expect(jsonEncode(result['tracks']), isNot(contains('/one.wav')));

      // A folder change when idle starts one task; simply reading it is free.
      final response = await client.post(
        base.resolve('/api/library/folders?async=1'),
        headers: {'cookie': adminCookie, 'content-type': 'application/json'},
        body: jsonEncode({'path': second.path, 'remove': true}),
      );
      expect(response.statusCode, 202);
      // The asynchronous folder edit has already started its full scan.
      // Calling scan() is not a read: if the task finished before this
      // response arrived, it would legitimately start another pass.
      final deadline = DateTime.now().add(const Duration(seconds: 5));
      var current = await status(memberCookie);
      while (current['scanning'] == true && DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        current = await status(memberCookie);
      }
      expect(current, containsPair('scanning', false));
      expect(current, containsPair('outcome', 'complete'));
      expect(await index(memberCookie), containsPair('count', 1));
      expect(source.runs, [false, true, true]);
    },
  );
}

class _GatedSource extends LocalSource {
  _GatedSource({required super.folders, required super.cacheDir});
  Completer<void>? gate;
  final runs = <bool>[];

  void releaseIfNeeded() {
    if (gate case final gate? when !gate.isCompleted) gate.complete();
  }

  @override
  Future<void> scan({
    void Function(int files)? onProgress,
    Duration stall = const Duration(seconds: 30),
    Iterable<LocalEntry> cached = const [],
    bool forceFull = false,
  }) async {
    runs.add(forceFull);
    final pending = gate;
    if (pending != null) {
      final oldFolders = folders;
      await pending.future;
      final newestFolders = folders;
      folders = oldFolders;
      final scan = super.scan(
        onProgress: onProgress,
        stall: stall,
        cached: cached,
        forceFull: forceFull,
      );
      folders = newestFolders;
      await scan;
      return;
    }
    await super.scan(
      onProgress: onProgress,
      stall: stall,
      cached: cached,
      forceFull: forceFull,
    );
  }
}

Future<File> _writeWav(File file) {
  // Ten milliseconds of mono PCM. Real filesystem scanner, no personal media.
  final wav = ByteData(204)
    ..setUint32(0, 0x52494646)
    ..setUint32(4, 196, Endian.little)
    ..setUint32(8, 0x57415645)
    ..setUint32(12, 0x666d7420)
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little)
    ..setUint16(22, 1, Endian.little)
    ..setUint32(24, 8000, Endian.little)
    ..setUint32(28, 16000, Endian.little)
    ..setUint16(32, 2, Endian.little)
    ..setUint16(34, 16, Endian.little)
    ..setUint32(36, 0x64617461)
    ..setUint32(40, 160, Endian.little);
  return file.writeAsBytes(wav.buffer.asUint8List());
}
