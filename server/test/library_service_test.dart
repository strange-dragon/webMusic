import 'dart:async';
import 'dart:io';

import 'package:test/test.dart';
import 'package:ypm_core/ypm_core.dart';
import 'package:ypm_server/library/library_service.dart';
import 'package:ypm_server/library/local_source.dart';
import 'package:ypm_server/src/config.dart';
import 'package:ypm_server/src/db.dart';

void main() {
  late Directory tmp;
  late ServerConfig config;
  late Db db;
  late LibraryService library;
  late _CoverSource source;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('webmusic_library_service_');
    config = ServerConfig(
      host: '127.0.0.1',
      port: 0,
      dataDir: tmp.path,
      musicDir: tmp.path,
      musicDirs: [tmp.path],
      webDir: tmp.path,
      publicUrl: '',
      repoUrl: 'https://github.com/strange-dragon/webMusic',
    );
    await config.prepare();
    db = Db.open(config);
    source = _CoverSource(
      folders: [tmp.path],
      cacheDir: config.coverCacheDir,
    );
    library = LibraryService(config: config, source: source, db: db);
  });

  tearDown(() async {
    db.close();
    await tmp.delete(recursive: true);
  });

  test('domain operations are usable without an HTTP router', () async {
    expect(library.hydrate(), 0);
    expect(library.libraryPayload()['count'], 0);
    expect(library.scanStatus()['scanning'], isFalse);
    expect(library.stats(), {'tracks': 0, 'bytes': 0});

    final result = await library.search('', SearchKind.tracks);
    expect(result['tracks'], isEmpty);
    expect(result['albums'], isEmpty);
    expect(result['artists'], isEmpty);
    expect(result['total'], 0);
  });

  test('a completed scan starts one bounded cover job and exposes its refresh state', () async {
    source.forceCoverJob = true;
    source.coverJob = Completer<int>();

    final result = await library.scan();

    expect(result['scanning'], isTrue);
    expect(result['coverPending'], isTrue);
    expect(source.coverStarts, 1);

    source.coverJob!.complete(1);
    await Future<void>.delayed(const Duration(milliseconds: 1));

    expect(library.scanStatus()['scanning'], isFalse);
    expect(library.libraryPayload()['coverPending'], isFalse);
  });

  test('filesystem operations enforce the service boundary', () async {
    await expectLater(
      library.cover(''),
      throwsA(
        isA<LibraryServiceException>().having(
          (error) => error.statusCode,
          'statusCode',
          400,
        ),
      ),
    );
    await expectLater(
      library.lyrics(''),
      throwsA(
        isA<LibraryServiceException>().having(
          (error) => error.statusCode,
          'statusCode',
          400,
        ),
      ),
    );
    await expectLater(
      library.updateFolder('', remove: false),
      throwsA(
        isA<LibraryServiceException>().having(
          (error) => error.statusCode,
          'statusCode',
          400,
        ),
      ),
    );

    expect(await library.resolveFile('plugin', 'ignored'), isNull);
    expect(
      await library.resolveFile('local', '${tmp.path}/missing.mp3'),
      isNull,
    );
  });
}


class _CoverSource extends LocalSource {
  _CoverSource({required super.folders, required super.cacheDir});

  bool forceCoverJob = false;
  Completer<int>? coverJob;
  int coverStarts = 0;

  @override
  bool get hasMissingCovers => forceCoverJob || super.hasMissingCovers;

  @override
  Future<int> startMissingCoverFetch({
    int maxAlbums = LocalSource.maxMissingCoverLookups,
    Duration budget = LocalSource.missingCoverBudget,
  }) {
    coverStarts++;
    final pending = coverJob;
    if (pending != null) return pending.future;
    return super.startMissingCoverFetch(
      maxAlbums: maxAlbums,
      budget: budget,
    );
  }
}
