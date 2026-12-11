// The plugin store: which plugins can be installed, from GitHub.
//
// The list is the eight official plugins plus every repository carrying the
// `yesplaymusic-plugin` topic. Each repository is checked by reading the
// `plugin.json` in its root, which also gives the plugin's real id, version
// and the oldest app version it needs; a repository without one is not listed
// (it can still be installed by pasting its link). The answer is cached, so
// opening the store does not hit GitHub's rate limits.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

import '../version.dart';

/// Repositories of the official plugins, in the order they are shown.
const officialPluginRepos = [
  'qier222/ypm-plugin-jellyfin',
  'qier222/ypm-plugin-plex',
  'qier222/ypm-plugin-subsonic',
  'qier222/ypm-plugin-emby',
  'qier222/ypm-plugin-webdav',
  'qier222/ypm-plugin-lastfm',
  'qier222/ypm-plugin-listenbrainz',
  'qier222/ypm-plugin-discord',
];

class StorePlugin {
  const StorePlugin({
    required this.repo,
    required this.id,
    required this.name,
    required this.description,
    required this.author,
    required this.version,
    required this.minAppVersion,
    required this.compatible,
    required this.official,
    required this.stars,
    required this.updatedAt,
    this.iconUrl = '',
  });

  /// `owner/name` on GitHub.
  final String repo;

  /// The id in the plugin's own manifest: what an installed plugin is matched by.
  final String id;
  final String name, description, author, version, minAppVersion, updatedAt;
  final String iconUrl;
  final bool compatible, official;
  final int stars;

  String get link => 'https://github.com/$repo';

  Map<String, Object?> toJson() => {
    'repo': repo,
    'link': link,
    'id': id,
    'name': name,
    'description': description,
    'author': author,
    'version': version,
    'minAppVersion': minAppVersion,
    'compatible': compatible,
    'official': official,
    'stars': stars,
    'updatedAt': updatedAt,
    if (iconUrl.isNotEmpty) 'iconUrl': iconUrl,
  };
}

class StoreResult {
  const StoreResult({
    required this.plugins,
    required this.fetchedAt,
    this.error = '',
  });

  final List<StorePlugin> plugins;
  final DateTime fetchedAt;

  /// Why the community part of the list may be missing; empty when complete.
  final String error;

  Map<String, Object?> toJson() => {
    'plugins': [for (final p in plugins) p.toJson()],
    'fetchedAt': fetchedAt.millisecondsSinceEpoch,
    if (error.isNotEmpty) 'error': error,
  };
}

class PluginStoreService {
  PluginStoreService({
    http.Client? client,
    this.ttl = const Duration(minutes: 15),
    this.minRefreshGap = const Duration(seconds: 60),
    DateTime Function()? now,
    String? githubToken,
  }) : _client = client ?? http.Client(),
       _now = now ?? DateTime.now,
       _token = githubToken ?? Platform.environment['YPM_GITHUB_TOKEN'] ?? '';

  static final _log = Logger('PluginStoreService');
  static const topic = 'yesplaymusic-plugin';

  final http.Client _client;
  final Duration ttl, minRefreshGap;
  final DateTime Function() _now;
  final String _token;

  StoreResult? _cache;
  Future<StoreResult>? _inflight;

  static final _repoPattern = RegExp(r'^[A-Za-z0-9_.-]{1,100}/[A-Za-z0-9_.-]{1,100}$');
  static final _refPattern = RegExp(r'^[A-Za-z0-9_./-]{1,100}$');
  static final _idPattern = RegExp(r'^[A-Za-z0-9_.-]{1,80}$');
  static final _filePattern = RegExp(r'^[A-Za-z0-9_-][A-Za-z0-9_./-]{0,98}$');

  /// `owner/name` without path tricks ("a/..", "./b").
  static bool _validRepo(String full) =>
      _repoPattern.hasMatch(full) &&
      !full.split('/').any((part) => part == '.' || part == '..');

  /// The store list. [refresh] asks for a fresh one, but not more often than
  /// [minRefreshGap].
  Future<StoreResult> load({bool refresh = false}) {
    final cached = _cache;
    if (cached != null) {
      final age = _now().difference(cached.fetchedAt);
      if (age < (refresh ? minRefreshGap : ttl)) return Future.value(cached);
    }
    return _inflight ??= _build().whenComplete(() => _inflight = null);
  }

  Map<String, String> get _headers => {
    'User-Agent': 'webMusic-plugin-store (https://github.com/strange-dragon/webMusic)',
    'Accept': 'application/vnd.github+json',
    if (_token.isNotEmpty) 'Authorization': 'Bearer $_token',
  };

  Future<StoreResult> _build() async {
    final repos = <String, _Repo>{
      for (final r in officialPluginRepos) r: _Repo(r),
    };
    var error = '';
    try {
      final res = await _client
          .get(
            Uri.https('api.github.com', '/search/repositories', {
              'q': 'topic:$topic',
              'sort': 'stars',
              'per_page': '50',
            }),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final j = jsonDecode(utf8.decode(res.bodyBytes));
        for (final item in (j is Map ? j['items'] as List? : null) ?? const []) {
          if (item is! Map) continue;
          final full = '${item['full_name'] ?? ''}';
          if (!_validRepo(full) || item['archived'] == true) continue;
          final repo = repos.putIfAbsent(full, () => _Repo(full));
          repo.stars = (item['stargazers_count'] as num?)?.toInt() ?? 0;
          final pushed = '${item['pushed_at'] ?? ''}';
          repo.updatedAt = pushed.length >= 10 ? pushed.substring(0, 10) : '';
          final branch = '${item['default_branch'] ?? ''}';
          if (_refPattern.hasMatch(branch)) repo.branch = branch;
        }
      } else {
        error = 'GitHub 返回 ${res.statusCode}';
      }
    } on Exception catch (e) {
      error = '无法连接 GitHub';
      _log.warning('Plugin topic search failed: $e');
    }

    // Read the manifests, a few at a time.
    final found = <String, StorePlugin>{};
    final queue = repos.values.toList();
    Future<void> worker() async {
      while (queue.isNotEmpty) {
        final repo = queue.removeLast();
        final plugin = await _manifestOf(repo);
        if (plugin != null) found[repo.full] = plugin;
      }
    }

    await Future.wait([for (var i = 0; i < 8; i++) worker()]);

    final official = [
      for (final r in officialPluginRepos)
        if (found[r] != null) found[r]!,
    ];
    final community = [
      for (final e in found.entries)
        if (!officialPluginRepos.contains(e.key)) e.value,
    ]..sort((a, b) {
        final c = b.stars.compareTo(a.stars);
        return c != 0 ? c : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

    var plugins = [...official, ...community];
    // A failed search must not wipe a good earlier list.
    final previous = _cache;
    if (error.isNotEmpty && previous != null && previous.plugins.length > plugins.length) {
      plugins = previous.plugins;
    }
    final result = StoreResult(plugins: plugins, fetchedAt: _now(), error: error);
    _cache = result;
    return result;
  }

  Future<StorePlugin?> _manifestOf(_Repo repo) async {
    try {
      final res = await _client
          .get(
            Uri.https(
              'raw.githubusercontent.com',
              '/${repo.full}/${repo.branch}/plugin.json',
            ),
            headers: {'User-Agent': _headers['User-Agent']!},
          )
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200 || res.bodyBytes.length > 256 * 1024) return null;
      final m = jsonDecode(utf8.decode(res.bodyBytes));
      if (m is! Map) return null;
      return parseManifest(repo.full, m, branch: repo.branch, stars: repo.stars, updatedAt: repo.updatedAt);
    } on Exception catch (e) {
      _log.fine('No manifest for ${repo.full}: $e');
      return null;
    }
  }

  /// Turns a repository's plugin.json into a store entry; null when it is not
  /// a usable manifest. (Public for tests.)
  static StorePlugin? parseManifest(
    String repo,
    Map<dynamic, dynamic> m, {
    String branch = 'HEAD',
    int stars = 0,
    String updatedAt = '',
  }) {
    final id = '${m['id'] ?? ''}'.trim();
    final name = '${m['name'] ?? ''}'.trim();
    final version = '${m['version'] ?? ''}'.trim();
    if (!_idPattern.hasMatch(id) || name.isEmpty || version.isEmpty) return null;

    var description = '';
    final d = m['description'];
    if (d is String) {
      description = d.trim();
    } else if (d is Map) {
      // Localized: prefer Chinese, then English, then whatever comes first.
      for (final key in ['zh', 'zh-CN', 'en']) {
        if (d[key] is String && (d[key] as String).trim().isNotEmpty) {
          description = (d[key] as String).trim();
          break;
        }
      }
      if (description.isEmpty && d.isNotEmpty) description = '${d.values.first}'.trim();
    }
    if (description.length > 300) description = '${description.substring(0, 300)}…';

    final min = '${m['minAppVersion'] ?? ''}'.trim();
    final icon = '${m['icon'] ?? ''}';
    final safeIcon = _filePattern.hasMatch(icon) && !icon.contains('..');
    final owner = repo.split('/').first;
    return StorePlugin(
      repo: repo,
      id: id,
      name: name,
      description: description,
      author: '${m['author'] ?? owner}'.trim(),
      version: version,
      minAppVersion: min,
      compatible: min.isEmpty || compareVersions(appVersion, min) >= 0,
      official: officialPluginRepos.contains(repo),
      stars: stars,
      updatedAt: updatedAt,
      iconUrl: safeIcon
          ? 'https://raw.githubusercontent.com/$repo/$branch/$icon'
          : '',
    );
  }

  void dispose() => _client.close();
}

class _Repo {
  _Repo(this.full);
  final String full;
  String branch = 'HEAD';
  int stars = 0;
  String updatedAt = '';
}
