// Builds a tiny WAV file (with an INFO chunk) for tests that need real audio on disk.

import 'dart:io';
import 'dart:typed_data';

File wav(
  String path, {
  int ms = 1000,
  Map<String, String> info = const {},
  List<int> cover = const [],
}) {
  const rate = 8000;
  final b = BytesBuilder();
  void u32(int v) =>
      b.add((ByteData(4)..setUint32(0, v, Endian.little)).buffer.asUint8List());
  void u16(int v) =>
      b.add((ByteData(2)..setUint16(0, v, Endian.little)).buffer.asUint8List());

  final list = BytesBuilder()..add('INFO'.codeUnits);
  for (final e in info.entries) {
    final v = [...e.value.codeUnits, 0];
    list.add(e.key.codeUnits);
    list.add(
      (ByteData(4)..setUint32(0, v.length, Endian.little)).buffer.asUint8List(),
    );
    list.add(v);
    if (v.length.isOdd) list.addByte(0);
  }
  final listBytes = list.takeBytes();
  final id3 = BytesBuilder();
  if (cover.isNotEmpty) {
    final picture = [0, ...'image/jpeg'.codeUnits, 0, 3, 0, ...cover];
    id3.add([
      ...'ID3'.codeUnits,
      3,
      0,
      0,
      0,
      0,
      0,
      10 + picture.length,
      ...'APIC'.codeUnits,
      0,
      0,
      0,
      picture.length,
      0,
      0,
      ...picture,
    ]);
  }
  final id3Bytes = id3.takeBytes();
  final id3Padding = id3Bytes.length.isOdd ? 1 : 0;
  final data = rate * ms ~/ 1000 * 2;

  b.add('RIFF'.codeUnits);
  u32(
    4 +
        (8 + 16) +
        (info.isEmpty ? 0 : 8 + listBytes.length) +
        (cover.isEmpty ? 0 : 8 + id3Bytes.length + id3Padding) +
        8 +
        data,
  );
  b.add('WAVE'.codeUnits);
  b.add('fmt '.codeUnits);
  u32(16);
  u16(1); // PCM
  u16(1); // mono
  u32(rate);
  u32(rate * 2);
  u16(2);
  u16(16);
  if (info.isNotEmpty) {
    b.add('LIST'.codeUnits);
    u32(listBytes.length);
    b.add(listBytes);
  }
  if (cover.isNotEmpty) {
    b.add('ID3 '.codeUnits);
    u32(id3Bytes.length);
    b.add(id3Bytes);
    if (id3Padding != 0) b.addByte(0);
  }
  b.add('data'.codeUnits);
  u32(data);
  b.add(Uint8List(data));
  final f = File(path)..parent.createSync(recursive: true);
  f.writeAsBytesSync(b.takeBytes());
  return f;
}

