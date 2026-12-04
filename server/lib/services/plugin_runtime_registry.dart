import '../plugin/plugin_source.dart';
import '../util/keyed_mutex.dart';

/// Owns active per-account plugin isolates and their lifecycle locks.
///
/// It deliberately knows nothing about Shelf routes or HTTP requests. The
/// route layer supplies startup policy and adapts lifecycle results to JSON.
class PluginRuntimeRegistry {
  final KeyedMutex _locks = KeyedMutex();
  final Map<String, PluginSource> _running = {};
  final Map<String, bool> _allowRequested = {};

  String _key(String pluginId, int userId) => '$pluginId::$userId';

  Future<T> protect<T>(String pluginId, Future<T> Function() action) =>
      _locks.protect(pluginId, action);

  Future<void> waitForIdle() => _locks.waitForIdle();

  PluginSource? find(String pluginId, int userId) =>
      _running[_key(pluginId, userId)];

  bool? requestedProgramPermission(String pluginId, int userId) =>
      _allowRequested[_key(pluginId, userId)];

  bool isCurrent(PluginSource source) =>
      identical(find(source.manifest.id, source.userId), source);

  void register(
    String pluginId,
    int userId,
    PluginSource source,
    bool allowPrograms, {
    required void Function(PluginSource) onStopped,
  }) {
    final key = _key(pluginId, userId);
    source.onStopped = onStopped;
    _running[key] = source;
    _allowRequested[key] = allowPrograms;
  }

  PluginSource? remove(String pluginId, int userId) {
    final key = _key(pluginId, userId);
    _allowRequested.remove(key);
    return _running.remove(key);
  }

  PluginSource? removeKey(String key) {
    _allowRequested.remove(key);
    return _running.remove(key);
  }

  List<String> keysForUser(int userId) => [
    for (final key in _running.keys)
      if (key.endsWith('::$userId')) key,
  ];

  List<PluginSource> get activeSources => _running.values.toList();

  bool containsSource(PluginSource source) =>
      _running.values.any((candidate) => identical(candidate, source));

  Future<void> closePlugin(String pluginId) async {
    final prefix = '$pluginId::';
    final keys = _running.keys.where((key) => key.startsWith(prefix)).toList();
    for (final key in keys) {
      final source = removeKey(key);
      if (source != null) await source.close();
    }
  }

  Future<void> stopAll() async {
    await waitForIdle();
    final sources = _running.values.toList();
    _running.clear();
    _allowRequested.clear();
    for (final source in sources) {
      await source.close();
    }
  }
}
