import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:ypm_server/services/lossless_local_input.dart';

void main() {
  final linux =
      Platform.isLinux &&
      {Abi.linuxX64, Abi.linuxArm64}.contains(Abi.current());
  if (!linux) {
    test('unsupported ABI never opens a local input', () {
      expect(
        () => LosslessLocalInput.open(File('not-opened'), maxBytes: 16),
        throwsA(
          isA<LosslessLocalInputException>().having(
            (e) => e.code,
            'code',
            'staging_unavailable',
          ),
        ),
      );
    });
    return;
  }
  late Directory tmp, media, work;
  late File src;
  late Uint8List bytes;
  const max = 1024 * 1024;
  DateTime future() => DateTime.now().add(const Duration(minutes: 1));
  Matcher fails(String code) => throwsA(
    isA<LosslessLocalInputException>().having((e) => e.code, 'code', code),
  );
  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('webmusic-local-audio-');
    media = await tmp.createTemp('tracks-');
    work = await tmp.createTemp('job-');
    src = File('${media.path}/sample.wav');
    bytes = Uint8List.fromList(List.generate(130001, (i) => i % 251));
    await src.writeAsBytes(bytes);
  });
  tearDown(() async {
    await tmp.delete(recursive: true);
  });

  test('copy is private, byte-identical, independent, and handles are idempotently closed', () async {
    final pin = LosslessLocalInput.open(src, maxBytes: max);
    addTearDown(pin.close);
    expect(await pin.isCurrent(), isTrue);
    final dst = await pin.stage(work, max, future());
    expect(await dst.readAsBytes(), bytes);
    expect(dst.path.startsWith('${work.path}/'), isTrue);
    expect((await dst.parent.stat()).mode & 0x3f, 0);
    expect(await FileSystemEntity.identical(src.path, dst.path), isFalse);
    final next = LosslessLocalInput.open(src, maxBytes: max);
    try {
      expect(next.identity, pin.identity);
    } finally {
      next.close();
    }
    pin.close();
    pin.close();
    expect(await pin.isCurrent(), isFalse);
    await expectLater(pin.stage(work, max, future()), fails('source_changed'));
  });

  test(
    'source replacement and in-place modification invalidate existing pins',
    () async {
      final old = LosslessLocalInput.open(src, maxBytes: max);
      addTearDown(old.close);
      await src.rename('${media.path}/older.wav');
      await src.writeAsBytes(bytes);
      expect(await old.isCurrent(), isFalse);
      await expectLater(
        old.stage(work, max, future()),
        fails('source_changed'),
      );
      final now = LosslessLocalInput.open(src, maxBytes: max);
      addTearDown(now.close);
      expect(now.identity, isNot(old.identity));
      await src.writeAsBytes([9], mode: FileMode.append);
      expect(await now.isCurrent(), isFalse);
      expect(await work.list().toList(), isEmpty);
    },
  );

  test('only canonical regular files qualify; hard links do not require single linkage', () async {
    final link = await Link('${media.path}/alias.wav').create(src.path);
    final dirLink = await Link('${tmp.path}/alias-dir').create(media.path);
    for (final f in [
      File(link.path),
      File('${dirLink.path}/sample.wav'),
      File(media.path),
      File('${media.path}/../${media.path.split('/').last}/sample.wav'),
    ]) {
      expect(
        () => LosslessLocalInput.open(f, maxBytes: max),
        fails('source_changed'),
      );
    }
    final hard = File('${media.path}/hard.wav');
    expect((await Process.run('ln', [src.path, hard.path])).exitCode, 0);
    final input = LosslessLocalInput.open(hard, maxBytes: max);
    addTearDown(input.close);
    expect(await (await input.stage(work, max, future())).readAsBytes(), bytes);
  });

  test(
    'size, deadline and close cancel without publishing partial copies',
    () async {
      expect(
        () => LosslessLocalInput.open(src, maxBytes: 1),
        fails('input_too_large'),
      );
      final pin = LosslessLocalInput.open(src, maxBytes: max);
      addTearDown(pin.close);
      await expectLater(pin.stage(work, 1, future()), fails('input_too_large'));
      await expectLater(
        pin.stage(work, max, DateTime(2000)),
        fails('stage_timeout'),
      );
      final pending = pin.stage(work, max, future());
      pin.close();
      await expectLater(pending, fails('source_changed'));
      expect(await work.list().toList(), isEmpty);
    },
  );
}
