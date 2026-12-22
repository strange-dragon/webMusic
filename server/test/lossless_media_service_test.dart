import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:crypto/crypto.dart';
import 'package:ypm_server/services/cache_service.dart';
import 'package:ypm_server/src/config.dart';
import 'package:ypm_server/services/lossless_media_service.dart';

Uint8List _wave(int bits, {bool floating = false}) {
  const ch = 2, rate = 96000, frames = 2048;
  final n = bits ~/ 8,
      data = ByteData(44 + frames * ch * n),
      bytes = data.buffer.asUint8List();
  void tag(int at, String s) => bytes.setRange(at, at + s.length, s.codeUnits);
  tag(0, 'RIFF');
  data.setUint32(4, bytes.length - 8, Endian.little);
  tag(8, 'WAVEfmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, floating ? 3 : 1, Endian.little);
  data.setUint16(22, ch, Endian.little);
  data.setUint32(24, rate, Endian.little);
  data.setUint32(28, rate * n * ch, Endian.little);
  data.setUint16(32, n * ch, Endian.little);
  data.setUint16(34, bits, Endian.little);
  tag(36, 'data');
  data.setUint32(40, frames * ch * n, Endian.little);
  for (var i = 0; i < frames * ch; i++) {
    final v = (i * 1103515245 + 12345) & 0xffffffff;
    if (floating) {
      data.setFloat32(44 + i * 4, (v - 2147483648) / 2147483648, Endian.little);
    } else {
      for (var b = 0; b < n; b++) bytes[44 + i * n + b] = (v >> (8 * b)) & 255;
    }
  }
  return bytes;
}

void main() {
  final ff = Platform.environment['YPM_TEST_FFMPEG'] ?? '/usr/bin/ffmpeg';
  final fp = Platform.environment['YPM_TEST_FFPROBE'] ?? '/usr/bin/ffprobe';
  final available = File(ff).existsSync() && File(fp).existsSync();
  final explicit =
      Platform.environment.containsKey('YPM_TEST_FFMPEG') ||
      Platform.environment.containsKey('YPM_TEST_FFPROBE');
  if (explicit && !available)
    throw StateError('Configured test FFmpeg/ffprobe executable missing');
  late Directory dir;
  late LosslessMediaService svc;
  var calls = 0, allowed = true;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ypm-codec-test-');
    svc = LosslessMediaService(
      cacheDirectory: Directory('${dir.path}/cache'),
      ffmpegPath: ff,
      ffprobePath: fp,
      maxInputBytes: 1 << 20,
      maxOutputBytes: 2 << 20,
      cacheBytes: 4 << 20,
    );
    calls = 0;
    allowed = true;
  });
  tearDown(() async {
    await dir.delete(recursive: true);
  });
  Future<LosslessAsset> get(
    Uint8List data,
    String identity,
    Set<String> profiles, {
    int user = 1,
  }) => svc.prepare(
    userId: user,
    source: 'fixture',
    trackId: 'track',
    quality: 'original',
    sourceIdentity: identity,
    profiles: profiles,
    authorized: () async => allowed,
    stage: (work, limit, deadline) async {
      calls++;
      return File('${work.path}/input').writeAsBytes(data);
    },
  );
  test('private representations are outside legacy user cache clear and library reads, even with an overlapping music root', () async {
    final config = ServerConfig(
      host: '127.0.0.1',
      port: 0,
      dataDir: dir.path,
      musicDir: dir.path,
      musicDirs: [dir.path],
      webDir: dir.path,
      publicUrl: '',
      repoUrl: '',
    );
    await config.prepare();
    svc = LosslessMediaService(
      cacheDirectory: Directory(config.privatePlaybackCacheDir),
    );
    final bad = Uint8List.fromList([1, 2, 3]);
    await expectLater(
      get(bad, 'unsupported', {'flac'}),
      throwsA(isA<LosslessMediaError>()),
    );
    expect((await svc.cacheDirectory.stat()).mode & 63, 0);
    final keep = await File('${svc.cacheDirectory.path}/internal.flac')
        .writeAsBytes([7, 8]);
    expect(await config.allowsPath(keep.path), false);
    final legacy = await File('${config.audioCacheDir}/legacy')
        .writeAsString('legacy');
    await CacheService(config: config).clear('all');
    expect(await keep.readAsBytes(), [7, 8]);
    expect(await legacy.exists(), false);
  }, skip: Platform.isLinux ? false : 'Linux private cache mode');
  test('cold metadata requests perform no staging or conversion', () async {
    var staged = 0;
    await expectLater(
      svc.prepare(
        userId: 1,
        source: 'synthetic',
        trackId: 'id',
        quality: '',
        sourceIdentity: 'one',
        profiles: {'flac'},
        cachedOnly: true,
        authorized: () async => true,
        stage: (dir, limit, end) async {
          staged++;
          throw StateError('unused');
        },
      ),
      throwsA(
        isA<LosslessMediaError>().having(
          (e) => e.code,
          'code',
          'lossless_not_prepared',
        ),
      ),
    );
    expect(staged, 0);
    expect(await svc.cacheDirectory.list().isEmpty, true);
  });
  test(
    'Ogg-FLAC with unset STREAMINFO sample count remains seekable and exact',
    () async {
      // Synthetic Ogg-FLAC, 3000 constant stereo frames at 44.1kHz, with
      // duration in Ogg granules instead of the embedded FLAC STREAMINFO.
      final source = base64Decode(
        'T2dnUwACAAAAAAAAAAAdQHZXAAAAABDos+wBM39GTEFDAQAAAWZMYUMAAAAiEgASAAAAAABKWArEQvAAAAAAAAAAAAAAAAAAAAAAAAAAAE9nZ1MAAAAAAAAAAAAAHUB2VwEAAAAkiio5ATaEAAAyDAAAAExhdmY2MS43LjEwMwEAAAAaAAAAZW5jb2Rlcj1MYXZjNjEuMTkuMTAxIGZsYWNPZ2dTAAS4CwAAAAAAAB1AdlcCAAAAby/lDwEQ//h5GAALt50BRI0AvN9WhQ==',
      );
      final asset = await get(source, 'flac-in-ogg', {'flac'});
      try {
        final reference = ByteData(4 * 3000);
        for (var i = 0; i < 3000; i++) {
          reference.setInt16(i * 4, 0x1234, Endian.little);
          reference.setInt16(i * 4 + 2, -0x4321, Endian.little);
        }
        final decoded = await Process.run(ff, [
          '-v',
          'error',
          '-i',
          asset.file.path,
          '-c:a',
          'pcm_s16le',
          '-f',
          'hash',
          '-hash',
          'sha256',
          'pipe:1',
        ]);
        expect(decoded.exitCode, 0);
        expect(
          (decoded.stdout as String).trim(),
          'SHA256=${sha256.convert(reference.buffer.asUint8List())}',
        );
        final probe = await Process.run(fp, [
          '-v',
          'error',
          '-select_streams',
          'a',
          '-show_entries',
          'stream=duration_ts',
          '-of',
          'json',
          asset.file.path,
        ]);
        expect(probe.exitCode, 0);
        expect(
          jsonDecode(probe.stdout as String)['streams'][0]['duration_ts'],
          3000,
        );
      } finally {
        await asset.release();
      }
    },
    skip: available ? false : 'Requires local FFmpeg + ffprobe',
  );
  test('only explicit supported client profiles are accepted', () {
    expect(LosslessMediaService.parseProfiles('flac,pcm24'), {'flac', 'pcm24'});
    for (final v in [null, '', 'flac,flac', 'mp3', 'pcm16,', 'float16']) {
      expect(
        () => LosslessMediaService.parseProfiles(v),
        throwsA(isA<LosslessMediaError>()),
      );
    }
  });
  test('24-bit at 96kHz survives FLAC bit for bit, two requests share one job, no caller can bypass authorization', () async {
    final raw = _wave(24);
    final both = await Future.wait([
      get(raw, '24', {'flac'}),
      get(raw, '24', {'flac'}),
    ]);
    expect(calls, 1);
    expect(both.first.file.path, both.last.file.path);
    final asset = both.first;
    expect(asset.contentType, 'audio/flac');
    final decoded = await Process.run(ff, [
      '-nostdin',
      '-v',
      'error',
      '-i',
      asset.file.path,
      '-c:a',
      'pcm_s24le',
      '-f',
      'hash',
      '-hash',
      'sha256',
      'pipe:1',
    ]);
    // Synthetic, nonzero low bits guard against a 16-bit intermediate.
    expect(decoded.exitCode, 0);
    expect(
      (decoded.stdout as String).trim(),
      'SHA256=${sha256.convert(raw.sublist(44))}',
    );
    for (final a in both) {
      await a.release();
    }
    final hit = await get(raw, '24', {'flac'});
    expect(calls, 1);
    await hit.release();
    allowed = false;
    await expectLater(
      get(raw, '24', {'flac'}),
      throwsA(isA<LosslessMediaError>()),
    );
    expect(calls, 1);
  }, skip: available ? false : 'Requires local FFmpeg + ffprobe');

  test('integer 32-bit and float32 select only exact PCM WAV; FLAC-only fails without truncation', () async {
    for (final floating in [false, true]) {
      final data = _wave(32, floating: floating), identity = '32/$floating';
      await expectLater(
        get(data, identity, {'flac'}),
        throwsA(
          isA<LosslessMediaError>().having(
            (e) => e.code,
            'code',
            'lossless_profile_unavailable',
          ),
        ),
      );
      final profile = floating ? 'float32' : 'pcm32';
      final a = await get(data, identity, {profile, 'flac'});
      expect(a.contentType, 'audio/wav');
      final fmt = floating ? 'f32le' : 's32le';
      final out = await Process.run(ff, [
        '-v',
        'error',
        '-i',
        a.file.path,
        '-c:a',
        'pcm_$fmt',
        '-f',
        'hash',
        '-hash',
        'sha256',
        'pipe:1',
      ]);
      expect(out.exitCode, 0);
      expect(
        (out.stdout as String).trim(),
        'SHA256=${sha256.convert(data.sublist(44))}',
      );
      await a.release();
    }
  }, skip: available ? false : 'Requires local FFmpeg + ffprobe');
  test(
    'DSD is not silently turned into PCM, and failed work is removed',
    () async {
      final d = Uint8List.fromList([
        ...('DSD '.codeUnits),
        ...List.filled(80, 0),
      ]);
      await expectLater(
        get(d, 'DSD', {'flac', 'float32'}),
        throwsA(isA<LosslessMediaError>()),
      );
      expect(await svc.cacheDirectory.list().isEmpty, true);
    },
  );
}
