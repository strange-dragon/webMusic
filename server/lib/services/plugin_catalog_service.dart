import 'dart:io';

import 'package:path/path.dart' as p;

import '../plugin/plugin_source.dart';

/// A plugin directory discovered on disk. The manifest id, rather than the
/// directory name, is the stable source identifier used by the existing UI.
class PluginCatalogEntry {
  const PluginCatalogEntry({required this.id, required this.directory});

  final String id;
  final String directory;
}

/// Result of scanning the server-wide plugin directory.
///
/// Duplicate IDs are reported against the later directory in sorted order,
/// matching the browser edition's existing source-catalog behavior.
class PluginCatalogSnapshot {
  const PluginCatalogSnapshot({
    required this.entries,
    required this.failed,
  });

  final List<PluginCatalogEntry> entries;
  final Map<String, String> failed;

  Set<String> get presentIds => {for (final entry in entries) entry.id};
}

class PluginCatalogService {
  const PluginCatalogService({required this.pluginDirectory});

  final String pluginDirectory;

  Future<PluginCatalogSnapshot> discover() async {
    final root = Directory(pluginDirectory);
    await root.create(recursive: true);

    final directories = [
      for (final entry in root.listSync())
        if (entry is Directory && !p.basename(entry.path).startsWith('.'))
          entry.path,
    ]..sort();

    final entries = <PluginCatalogEntry>[];
    final failed = <String, String>{};
    final present = <String>{};

    for (final directory in directories) {
      if (!File(p.join(directory, 'plugin.json')).existsSync()) continue;
      final id = pluginIdIn(directory);
      if (!present.add(id)) {
        failed[directory] = '与另一个插件的 id 重复：$id';
        continue;
      }
      entries.add(PluginCatalogEntry(id: id, directory: directory));
    }

    return PluginCatalogSnapshot(entries: entries, failed: failed);
  }
}
