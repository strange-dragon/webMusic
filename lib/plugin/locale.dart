// Plugin localisation: translates the static text inside plugin.json (name,
// description, setting labels, navigation titles).
//
// The tables live in `locales/<language>.json` next to the plugin, which only the
// server can read, so the browser asks for them and caches the answer. The lookup
// itself stays synchronous — the UI calls it while building — so a miss kicks off
// a fetch and reports through [onTableLoaded] once the text can be translated.

import 'dart:async';

import '../backend/api.dart';

/// Called after a table arrives, so the caller can rebuild the affected widgets.
void Function()? onTableLoaded;

final Map<(String, String), Map<String, String>> _cache = {};
final Set<(String, String)> _loading = {};

/// Translation table for [id] in [language]; empty while it is still loading.
Map<String, String> pluginLocale(String id, String language) {
  if (id.isEmpty || language.isEmpty) return const {};
  final key = (id, language);
  final hit = _cache[key];
  if (hit != null) return hit;
  if (_loading.add(key)) {
    loadPluginLocale(id, language).then((map) {
      _cache[key] = map;
      _loading.remove(key);
      onTableLoaded?.call();
    });
  }
  return const {};
}

/// Fetches (and caches) the table; awaits the network.
Future<Map<String, String>> loadPluginLocale(String id, String language) async {
  if (id.isEmpty || language.isEmpty) return const {};
  final key = (id, language);
  final hit = _cache[key];
  if (hit != null) return hit;
  try {
    final j = await Api.instance.getJson(
      '/api/plugins/${Uri.encodeComponent(id)}/locale',
      query: {'lang': language},
    );
    final raw = j['table'];
    final map = <String, String>{
      if (raw is Map)
        for (final e in raw.entries) '${e.key}': '${e.value}',
    };
    _cache[key] = map;
    return map;
  } catch (_) {
    _cache[key] = const {};
    return const {};
  }
}

/// Translates a plugin's static text on the UI isolate.
String pluginTranslate(String id, String language, String text) {
  if (text.isEmpty || id.isEmpty) return text;
  return pluginLocale(id, language)[text] ?? text;
}

/// Clears the cache (called when a plugin is reloaded, updated or uninstalled).
void clearPluginLocaleCache([String? id]) {
  if (id == null) {
    _cache.clear();
  } else {
    _cache.removeWhere((k, _) => k.$1 == id);
  }
}
