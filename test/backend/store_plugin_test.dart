import 'package:flutter_test/flutter_test.dart';
import 'package:yesplaymusic/backend/api.dart';

StorePlugin plugin(String repo, {Object? installedOrigin = #none}) => StorePlugin.fromJson({
  'repo': repo,
  'link': 'https://github.com/$repo',
  'id': 'netease',
  'name': 'NetEase',
  'version': '1.0.0',
  if (installedOrigin != #none) 'installedOrigin': installedOrigin,
});

void main() {
  test('a plugin with no installed counterpart is neither installed nor in conflict', () {
    final p = plugin('alice/ypm-plugin-netease');
    expect(p.installedOrigin, isNull);
    expect(p.isInstalled, isFalse);
    expect(p.conflicts, isFalse);
  });

  test('an unknown origin counts as the same plugin (installed before it was recorded)', () {
    final p = plugin('alice/ypm-plugin-netease', installedOrigin: '');
    expect(p.isInstalled, isTrue);
    expect(p.conflicts, isFalse);
  });

  test('the origin must match the repository, ignoring case', () {
    expect(plugin('Alice/Ypm-Plugin-NetEase', installedOrigin: 'alice/ypm-plugin-netease').isInstalled, isTrue);
  });

  test('another plugin with the same id installed is a conflict, not "installed"', () {
    final p = plugin('bob/ypm-plugin-netease', installedOrigin: 'alice/ypm-plugin-netease');
    expect(p.isInstalled, isFalse);
    expect(p.conflicts, isTrue);
  });
}
