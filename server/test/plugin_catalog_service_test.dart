import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:ypm_server/services/plugin_catalog_service.dart';

void main() {
  late Directory temp;
  late PluginCatalogService catalog;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('webmusic_plugin_catalog_');
    catalog = PluginCatalogService(pluginDirectory: temp.path);
  });

  tearDown(() async {
    await temp.delete(recursive: true);
  });

  Future<Directory> plugin(String directory, String id) async {
    final dir = Directory(p.join(temp.path, directory));
    await dir.create(recursive: true);
    await File(p.join(dir.path, 'plugin.json')).writeAsString(
      jsonEncode({'id': id, 'name': directory}),
    );
    return dir;
  }

  test('discovers installed plugin directories in stable order', () async {
    await plugin('zeta', 'source.zeta');
    await plugin('alpha', 'source.alpha');
    await Directory(p.join(temp.path, '.staging-123')).create();
    await Directory(p.join(temp.path, 'not-a-plugin')).create();

    final result = await catalog.discover();

    expect(
      result.entries.map((entry) => p.basename(entry.directory)).toList(),
      ['alpha', 'zeta'],
    );
    expect(result.entries.map((entry) => entry.id).toList(), [
      'source.alpha',
      'source.zeta',
    ]);
    expect(result.failed, isEmpty);
  });

  test('reports duplicate manifest IDs without hiding the first source', () async {
    await plugin('first', 'duplicate.source');
    final second = await plugin('second', 'duplicate.source');

    final result = await catalog.discover();

    expect(result.entries, hasLength(1));
    expect(result.entries.single.directory, p.join(temp.path, 'first'));
    expect(
      result.failed[second.path],
      '与另一个插件的 id 重复：duplicate.source',
    );
    expect(result.presentIds, {'duplicate.source'});
  });

  test('uses the directory name when a manifest cannot provide an id', () async {
    final dir = Directory(p.join(temp.path, 'broken-plugin'));
    await dir.create();
    await File(p.join(dir.path, 'plugin.json')).writeAsString('{invalid');

    final result = await catalog.discover();

    expect(result.entries.single.id, 'broken-plugin');
  });
}
