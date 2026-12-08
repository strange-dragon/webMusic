import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The app is compiled to JavaScript, where an int shift of 32 or more gives 0
/// (`1 << 32 == 0`). `Random.nextInt(1 << 32)` therefore threw a RangeError on
/// every plugin call and `clamp(0, 1 << 62)` collapsed to `clamp(0, 0)`.
/// Write such limits as literals instead (0x100000000, 0x1FFFFFFFFFFFFF).
void main() {
  test('no int shifts of 32 bits or more in app code', () {
    final shift = RegExp(r'<<\s*(3[2-9]|[4-9]\d)\b');
    final offenders = <String>[];
    for (final root in ['lib', 'packages/ypm_core/lib']) {
      final dir = Directory(root);
      if (!dir.existsSync()) continue;
      for (final f in dir.listSync(recursive: true).whereType<File>()) {
        if (!f.path.endsWith('.dart')) continue;
        final lines = f.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final code = lines[i].split('//').first;
          if (shift.hasMatch(code)) offenders.add('${f.path}:${i + 1}');
        }
      }
    }
    expect(offenders, isEmpty, reason: 'web ints are 32-bit in shifts');
  });
}
