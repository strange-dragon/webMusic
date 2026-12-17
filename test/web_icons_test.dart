import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The browser tab, the installed app and the iOS home screen each take their
/// icon from a file under web/. A wrong or missing one is easy to miss (the tab
/// icon once was Flutter's default logo), so the files are checked against what
/// the page and the manifest claim.
(int, int) pngSize(String path) {
  final b = File(path).readAsBytesSync();
  expect(b.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10], reason: '$path is a PNG');
  int be(int o) => (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];
  return (be(16), be(20));
}

void main() {
  final index = File('web/index.html').readAsStringSync();

  test('the page links a 32x32 tab icon and a 180x180 Apple touch icon', () {
    final icon = RegExp(r'rel="icon"[^>]*href="([^"]+)"').firstMatch(index);
    expect(icon, isNotNull);
    expect(pngSize('web/${icon!.group(1)}'), (32, 32));

    final touch = RegExp(r'rel="apple-touch-icon"[^>]*href="([^"]+)"').firstMatch(index);
    expect(touch, isNotNull);
    expect(pngSize('web/${touch!.group(1)}'), (180, 180));
  });

  test('every icon in the manifest exists at the size it declares', () {
    final manifest = jsonDecode(File('web/manifest.json').readAsStringSync()) as Map;
    final icons = manifest['icons'] as List;
    expect(icons, isNotEmpty);
    for (final icon in icons) {
      final size = '${icon['sizes']}'.split('x').map(int.parse).toList();
      expect(pngSize('web/${icon['src']}'), (size[0], size[1]), reason: '${icon['src']}');
    }
  });

  test('the page and the manifest carry the app\'s name, not Flutter\'s defaults', () {
    final manifest = jsonDecode(File('web/manifest.json').readAsStringSync()) as Map;
    expect(index, contains('<title>YesPlayMusic</title>'));
    expect(manifest['name'], 'YesPlayMusic');
    expect(manifest['theme_color'], isNot('#0175C2'), reason: "Flutter's default blue");
  });

  test('maskable icons are opaque, as the platform requires', () {
    for (final s in [192, 512]) {
      final b = File('web/icons/Icon-maskable-$s.png').readAsBytesSync();
      // IHDR colour type at byte 25: 2 = RGB, 6 = RGBA.
      expect(b[25], 2, reason: 'Icon-maskable-$s.png has no alpha channel');
    }
  });
}
