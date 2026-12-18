// Installing plugins from links.
//
// Supported links:
//   - GitHub repo: github.com/owner/repo (or owner/repo). With a release, installs the latest
//     Release (preferring a .zip asset in the Release, otherwise the source archive); without one, the default branch.
//   - GitHub Release page: github.com/owner/repo/releases/tag/v1.2.0
//   - GitHub directory or file: github.com/owner/repo/tree/main/plugins/x,
//     .../blob/main/plugins/x/plugin.json
//   - .zip link: extracted, then the directory containing plugin.json is used.
//   - plugin.json link: downloads it, the entry main points to, and files the entry imports relatively.
//
// Downloads go to .staging-* under the plugin directory first (starting with ., so plugin loading skips it),
// and only move to plugins/<id>/ after the user has reviewed permissions and capabilities and clicked "Install".
// No plugin code runs before confirmation: capabilities are read from the exports in the source.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

import '../l10n/l10n.dart';
import '../net/proxy.dart';
import '../net/public_url.dart';
import '../version.dart';
import 'manifest.dart';
import 'plugin_source.dart';

/// A plugin downloaded but not yet installed.
class PluginPackage {
  PluginPackage._({
    required this.dir,
    required this.stage,
    required this.manifest,
    required this.ops,
    required this.origin,
    required this.source,
    this.release = '',
    this.published,
  });

  /// The directory containing plugin.json (inside the staging directory).
  final String dir;

  /// Staging directory, deleted after installing or giving up.
  final String stage;
  final PluginManifest manifest;

  /// Features (Ops) exported in the source that the app recognises.
  final Set<String> ops;

  /// The (normalised) link remembered for update checks; empty when installed from a local folder.
  final String origin;

  /// The origin shown to the user: github.com/owner/repo, or the link's host and path.
  final String source;

  /// The Release tag; empty when a branch or another link was installed.
  final String release;
  final DateTime? published;

  /// Why it can't be installed on the current app version.
  String? get blocked =>
      manifest.minAppVersion.isNotEmpty &&
          compareVersions(appVersion, manifest.minAppVersion) < 0
      ? L.pluginErrMinAppVersion(manifest.minAppVersion, appVersion)
      : null;

  Future<void> discard() async {
    try {
      await Directory(stage).delete(recursive: true);
    } catch (_) {}
  }
}

/// Installation failed; [message] can be shown to the user as-is.
class InstallError implements Exception {
  InstallError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// A location on GitHub. [ref] is a branch or commit, [tag] a Release; when both are empty the latest Release is used.
class GitHubRef {
  const GitHubRef(this.owner, this.repo, {this.tag, this.ref, this.path = ''});
  final String owner, repo;
  final String? tag, ref;
  final String path;

  String get slug => '$owner/$repo';
}

/// Parses the link the user entered into a GitHub location; returns null when it isn't a GitHub repo link.
GitHubRef? parseGitHub(String input) {
  var s = input.trim();
  // owner/repo shorthand; GitHub usernames have no dots, which tells it apart from github.com/owner
  if (RegExp(r'^[\w-]+/[\w.-]+$').hasMatch(s)) s = 'github.com/$s';
  if (!s.contains('://')) s = 'https://$s';
  final u = Uri.tryParse(s);
  if (u == null ||
      !(u.isScheme('https') || u.isScheme('http')) ||
      u.userInfo.isNotEmpty ||
      u.hasQuery ||
      u.hasFragment) return null;
  final host = u.host.toLowerCase();
  if ((host != 'github.com' && host != 'www.github.com') ||
      (u.hasPort && u.port != (u.isScheme('https') ? 443 : 80))) return null;
  final seg = u.pathSegments.where((x) => x.isNotEmpty).toList();
  if (seg.length < 2) return null;
  final owner = seg[0], repo = seg[1].replaceFirst(RegExp(r'\.git$'), '');
  if (!RegExp(r'^[A-Za-z0-9](?:[A-Za-z0-9-]{0,37}[A-Za-z0-9])?$')
          .hasMatch(owner) ||
      repo.length > 100 ||
      repo == '.' ||
      repo == '..' ||
      !RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(repo)) return null;
  bool safePath(List<String> parts) => parts.every((part) =>
      part.isNotEmpty &&
      part != '.' &&
      part != '..' &&
      !part.contains(':') &&
      !part.contains(String.fromCharCode(92)) &&
      !part.contains(String.fromCharCode(0)));
  if (seg.length == 2) return GitHubRef(owner, repo);
  switch (seg[2]) {
    case 'releases':
      if (seg.length == 5 && seg[3] == 'tag') {
        return GitHubRef(owner, repo, tag: seg[4]);
      }
      if (seg.length == 3 || (seg.length == 4 && seg[3] == 'latest')) {
        return GitHubRef(owner, repo);
      }
      return null; // releases/download/... is a direct asset link
    case 'tree' when seg.length >= 4:
      final path = seg.skip(4).toList();
      if (!safePath(path)) return null;
      return GitHubRef(owner, repo, ref: seg[3], path: path.join('/'));
    case 'blob' when seg.length >= 5:
      final rest = seg.skip(4).toList();
      if (!safePath(rest)) return null;
      if (rest.last == 'plugin.json') rest.removeLast();
      return GitHubRef(owner, repo, ref: seg[3], path: rest.join('/'));
  }
  return null;
}

/// Whether two install links are the same plugin: the same GitHub repo (any branch, Release or path),
/// or otherwise the same link. Two local-folder installs (both empty) count as the same.
bool sameOrigin(String a, String b) {
  if (a == b) return true;
  final ga = parseGitHub(a), gb = parseGitHub(b);
  return ga != null &&
      gb != null &&
      ga.slug.toLowerCase() == gb.slug.toLowerCase();
}

/// An install link as shown to the user: github.com/owner/repo, or the link's host and path. Empty stays empty.
String originLabel(String origin) {
  if (origin.isEmpty) return '';
  final gh = parseGitHub(origin);
  if (gh != null) return 'github.com/${gh.slug}';
  final u = Uri.tryParse(origin);
  return u == null || u.host.isEmpty ? origin : '${u.host}${u.path}';
}

/// Whether [next] asks for permissions [current] doesn't have: a network host, program, or IPC name not granted before.
/// Such an update must be reviewed by the user, so it's never installed automatically.
bool permissionsGrow(PluginManifest current, PluginManifest next) {
  final hosts = current.network.toSet(),
      programs = current.process.toSet(),
      ipc = current.ipc.toSet();
  final net =
      !hosts.contains('*') && next.network.any((h) => !hosts.contains(h));
  final proc =
      !programs.contains('*') && next.process.any((x) => !programs.contains(x));
  final localIpc = next.ipc.any((x) => !ipc.contains(x));
  return net || proc || localIpc || (next.localLibrary && !current.localLibrary);
}

const _maxBytes = 50 * 1024 * 1024;

/// Limits on total extracted size and file count, against zip bombs.
const _maxUnzippedBytes = 200 * 1024 * 1024;
const _maxUnzippedFiles = 5000;

/// Downloads the plugin into [pluginsRoot]/.staging-* and reads plugin.json and the exported features.
Future<PluginPackage> fetchPlugin(
  String input, {
  required String pluginsRoot,
}) async {
  input = input.trim();
  if (input.isEmpty) throw InstallError(L.pluginErrEmptyLink);
  final stage = p.join(
    pluginsRoot,
    '.staging-${DateTime.now().microsecondsSinceEpoch}',
  );
  await Directory(stage).create(recursive: true);

  try {
    final gh = parseGitHub(input);
    if (gh != null) {
      return await _fromGitHub(_guardedClient(Uri.parse('https://api.github.com'), skipGuard: true), gh, stage);
    }

    final url = input.contains('://') ? input : 'https://$input';
    final u = Uri.tryParse(url);
    if (u == null ||
        u.host.isEmpty ||
        !(u.isScheme('https') || u.isScheme('http'))) {
      throw InstallError(L.pluginErrInvalidLink);
    }

    // SSRF guard for arbitrary URLs.
    final validation = await _validatePublicUrl(u);
    if (validation != null) throw validation;

    final http = _guardedClient(u);
    try {
      if (u.path.toLowerCase().endsWith('.zip')) {
        await _unzip(await _get(http, u), stage);
        return await _package(
          stage,
          stage,
          origin: u.toString(),
          source: '${u.host}${u.path}',
        );
      }
      final dir = p.join(stage, 'plugin');
      await _fetchLoose(http, u, dir);
      return await _package(
        stage,
        dir,
        origin: u.toString(),
        source: '${u.host}${u.path}',
      );
    } finally {
      http.close(force: true);
    }
  } catch (e) {
    try {
      await Directory(stage).delete(recursive: true);
    } catch (_) {}
    if (e is InstallError) rethrow;
    if (e is SocketException || e is HttpException || e is HandshakeException) {
      throw InstallError(
        L.pluginErrDownloadNetwork('${e is SocketException ? e.message : e}'),
      );
    }
    throw InstallError('$e');
  }
}

/// Validates that [uri] points to a public address, preventing SSRF.
/// Returns null if valid, or an InstallError if rejected.
Future<InstallError?> _validatePublicUrl(Uri uri) async {
  if (!PublicUrlGuard.isSchemeAllowed(uri.scheme)) {
    return InstallError(L.pluginErrInvalidLink);
  }
  if (uri.userInfo.isNotEmpty || uri.hasFragment) {
    return InstallError(L.pluginErrInvalidLink);
  }
  // Check DNS resolution — throws if any address is non-public.
  // We do this before the actual request so the connectionFactory pinning
  // also applies to the real fetch.
  if (!await PublicUrlGuard.allows(uri)) {
    return InstallError(L.pluginErrNonPublicUrl);
  }
  return null;
}

/// Wraps _client() but pins connections to validated public addresses.
/// For GitHub API calls we skip the guard (known public host).
HttpClient _guardedClient(Uri uri, {bool skipGuard = false}) {
  final proxy = systemProxy();
  final http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15)
    ..userAgent = 'YesPlayMusic/$appVersion';
  if (proxy != null) http.findProxy = proxy.findProxy;
  if (!skipGuard) {
    PublicUrlGuard.configurePinnedConnections(http);
  }
  return http;
}

/// Installs from a local folder: copies to the staging directory and goes through the same confirmation as link installs.
Future<PluginPackage> fetchPluginFromFolder(
  String folder, {
  required String pluginsRoot,
}) async {
  final source = p.normalize(p.absolute(folder));
  final root = p.normalize(p.absolute(pluginsRoot));
  if (p.equals(source, root) ||
      p.isWithin(source, root) ||
      p.isWithin(root, source)) {
    throw InstallError('插件源目录不能与插件安装目录重叠');
  }
  final stage = p.join(
    pluginsRoot,
    '.staging-${DateTime.now().microsecondsSinceEpoch}',
  );
  try {
    await _copyDir(source, p.join(stage, 'plugin'));
    return await _package(stage, stage, origin: '', source: folder);
  } catch (e) {
    try {
      await Directory(stage).delete(recursive: true);
    } catch (_) {}
    if (e is InstallError) rethrow;
    throw InstallError('$e');
  }
}

/// Installs [pkg] into `plugins/<id>/`. Existing directories are moved aside
/// first and restored if the new package cannot be moved into place.
Future<String> installPlugin(
  PluginPackage pkg, {
  required String pluginsRoot,
  String? replace,
}) async {
  final root = p.normalize(p.absolute(pluginsRoot));
  final target = p.join(root, pkg.manifest.id);
  final stage = p.normalize(p.absolute(pkg.stage));
  final source = p.normalize(p.absolute(pkg.dir));
  if (!p.isWithin(root, stage) ||
      !(p.equals(stage, source) || p.isWithin(stage, source)) ||
      !await Directory(source).exists()) {
    throw InstallError('安装暂存目录无效');
  }
  final realRoot = await Directory(root).resolveSymbolicLinks();
  final realStage = await Directory(stage).resolveSymbolicLinks();
  final realSource = await Directory(source).resolveSymbolicLinks();
  if (!p.isWithin(realRoot, realStage) ||
      !(p.equals(realStage, realSource) || p.isWithin(realStage, realSource))) {
    throw InstallError('安装暂存目录无效');
  }
  if (replace != null) {
    final old = p.normalize(p.absolute(replace));
    if (!p.isWithin(root, old) ||
        p.equals(old, root) ||
        p.basename(old).startsWith('.') ||
        !await Directory(old).exists() ||
        pluginIdIn(old) != pkg.manifest.id) {
      throw InstallError('要替换的插件目录与插件 ID 不匹配');
    }
  }

  final candidates = <String>{
    if (replace != null) p.normalize(p.absolute(replace)),
    target,
  };
  for (final path in candidates) {
    final type = FileSystemEntity.typeSync(path, followLinks: false);
    if (type != FileSystemEntityType.notFound &&
        type != FileSystemEntityType.directory) {
      throw InstallError('现有插件路径不是安全的目录');
    }
  }
  final existing = candidates
      .where((path) => Directory(path).existsSync())
      .toList();
  final backups = <String, String>{};
  var installStarted = false;
  try {
    for (var i = 0; i < existing.length; i++) {
      final path = existing[i];
      if (!p.isWithin(root, path) ||
          p.equals(path, root) ||
          FileSystemEntity.isLinkSync(path)) {
        throw InstallError('现有插件目录无效');
      }
      final backup = p.join(
        root,
        '.backup-${pkg.manifest.id}-${DateTime.now().microsecondsSinceEpoch}-$i',
      );
      await Directory(path).rename(backup);
      backups[path] = backup;
    }
    installStarted = true;
    try {
      await Directory(source).rename(target);
    } on FileSystemException {
      await _copyDir(source, target);
    }
  } catch (_) {
    if (installStarted && await Directory(target).exists()) {
      try { await Directory(target).delete(recursive: true); } catch (_) {}
    }
    for (final entry in backups.entries.toList().reversed) {
      if (await Directory(entry.value).exists()) {
        await Directory(entry.value).rename(entry.key);
      }
    }
    rethrow;
  }

  for (final backup in backups.values) {
    try { await Directory(backup).delete(recursive: true); } catch (_) {}
  }
  await pkg.discard();
  return target;
}

/// Version of the GitHub repo's latest Release (without v); null when there's no Release or it can't be fetched.
/// With [strict], a failed request throws [InstallError] instead of returning null.
Future<String?> latestGitHubVersion(GitHubRef gh, {bool strict = false}) async {
  final http = _client();
  try {
    if (!RegExp(r'^[A-Za-z0-9](?:[A-Za-z0-9-]{0,37}[A-Za-z0-9])?$')
            .hasMatch(gh.owner) ||
        gh.repo.length > 100 ||
        gh.repo == '.' ||
        gh.repo == '..' ||
        !RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(gh.repo)) {
      throw InstallError(L.pluginErrInvalidLink);
    }
    final j = await _json(
      http,
      Uri.https(
        'api.github.com',
        '/repos/${gh.owner}/${gh.repo}/releases/latest',
      ),
      allow404: true,
    );
    final tag = '${j?['tag_name'] ?? ''}';
    return tag.isEmpty ? null : tag.replaceFirst(RegExp(r'^v'), '');
  } catch (e) {
    if (strict) throw e is InstallError ? e : InstallError('$e');
    return null;
  } finally {
    http.close(force: true);
  }
}

// ───────────── GitHub ─────────────

Future<PluginPackage> _fromGitHub(
  HttpClient http,
  GitHubRef gh,
  String stage,
) async {
  final api = 'https://api.github.com/repos/${gh.slug}';
  Uri zip;
  var tag = '';
  DateTime? published;
  if (gh.ref != null) {
    zip = Uri.parse('$api/zipball/${Uri.encodeComponent(gh.ref!)}');
  } else {
    final rel = await _json(
      http,
      Uri.parse(
        gh.tag == null
            ? '$api/releases/latest'
            : '$api/releases/tags/${Uri.encodeComponent(gh.tag!)}',
      ),
      allow404: gh.tag == null,
    );
    if (rel == null) {
      // Never released: use the default branch. Check the repo exists first so the error message is accurate.
      if (await _json(http, Uri.parse(api), allow404: true) == null) {
        throw InstallError(L.pluginErrRepoNotFound(gh.slug));
      }
      zip = Uri.parse('$api/zipball');
    } else {
      tag = '${rel['tag_name'] ?? ''}';
      published = DateTime.tryParse('${rel['published_at'] ?? ''}');
      final assets = [
        for (final a in rel['assets'] as List? ?? const [])
          if (a is Map && '${a['name']}'.toLowerCase().endsWith('.zip')) a,
      ];
      zip = Uri.parse(
        assets.isNotEmpty
            ? '${assets.first['browser_download_url']}'
            : '${rel['zipball_url']}',
      );
    }
  }
  await _unzip(await _get(http, zip), stage);
  // GitHub source archives are wrapped in owner-repo-sha/; plugin.json is searched for down the path
  var root = stage;
  if (gh.path.isNotEmpty) {
    final top = Directory(stage).listSync().whereType<Directory>().toList();
    final base = top.length == 1 ? top.first.path : stage;
    root = p.join(base, gh.path);
    if (!File(p.join(root, 'plugin.json')).existsSync()) {
      throw InstallError(L.pluginErrNoManifestInPath(gh.path));
    }
  }
  return _package(
    stage,
    root,
    origin:
        'https://github.com/${gh.slug}'
        '${gh.ref != null ? '/tree/${gh.ref}${gh.path.isEmpty ? '' : '/${gh.path}'}' : ''}',
    source: 'github.com/${gh.slug}',
    release: tag,
    published: published,
  );
}

// ───────────── Loose files (plugin.json link) ─────────────

final _importRe = RegExp(
  r'''(?:import|export)\s*(?:[^'"]*?\sfrom\s*)?['"](\.{1,2}/[^'"]+)['"]''',
);

Future<void> _fetchLoose(HttpClient http, Uri manifestUrl, String dir) async {
  final text = utf8.decode(await _get(http, manifestUrl));
  final PluginManifest m;
  try {
    m = parseManifest(text);
  } on FormatException catch (e) {
    throw InstallError(e.message);
  }
  await Directory(dir).create(recursive: true);
  await File(p.join(dir, 'plugin.json')).writeAsString(text);
  // The entry and files it imports relatively; only inside the plugin directory
  var total = utf8.encode(text).length;
  final todo = [m.main], done = <String>{};
  while (todo.isNotEmpty && done.length < 200) {
    final rel = p.posix.normalize(todo.removeLast().replaceAll(r'\', '/'));
    if (!done.add(rel)) continue;
    final path = _inside(dir, rel);
    if (path == null) continue;
    final bytes = await _get(http, manifestUrl.resolve(rel));
    if (bytes.length > _maxUnzippedBytes - total) {
      throw InstallError(L.pluginErrTooLarge);
    }
    total += bytes.length;
    final out = File(path);
    await out.parent.create(recursive: true);
    await out.writeAsBytes(bytes);
    for (final mm in _importRe.allMatches(
      utf8.decode(bytes, allowMalformed: true),
    )) {
      todo.add(p.posix.join(p.posix.dirname(rel), mm[1]!));
    }
  }
  if (todo.isNotEmpty) throw InstallError(L.pluginErrTooLarge);
  // The icon is optional; never mind if it fails to download
  if (m.icon.isNotEmpty) {
    final rel = p.posix.normalize(m.icon.replaceAll(r'\', '/'));
    final path = _inside(dir, rel);
    final bytes = path == null
        ? null
        : await _tryGet(http, manifestUrl.resolve(rel));
    if (path != null && bytes != null) {
      if (bytes.length > _maxUnzippedBytes - total) {
        throw InstallError(L.pluginErrTooLarge);
      }
      total += bytes.length;
      final out = File(path);
      await out.parent.create(recursive: true);
      await out.writeAsBytes(bytes);
    }
  }
}

/// Places the `/`-separated relative path [rel] inside [dir]; returns null when it would land outside [dir] (`..`, absolute paths,
/// Windows drive letters or backslashes).
String? _inside(String dir, String rel) {
  final unified = rel.replaceAll(String.fromCharCode(92), '/');
  final segs = unified.split('/');
  if (unified.startsWith('/') ||
      unified.contains(String.fromCharCode(0)) ||
      RegExp(r'^[A-Za-z]:').hasMatch(unified) ||
      segs.any((x) => x == '..' || x.contains(':'))) {
    return null;
  }
  final path = p.normalize(
    p.joinAll([dir, ...segs.where((x) => x.isNotEmpty && x != '.')]),
  );
  return p.isWithin(dir, path) ? path : null;
}

// ───────────── Reading plugins ─────────────

Future<PluginPackage> _package(
  String stage,
  String searchRoot, {
  required String origin,
  required String source,
  String release = '',
  DateTime? published,
}) async {
  final dir = _findManifest(searchRoot);
  if (dir == null) throw InstallError(L.pluginErrNoManifestInLink);
  final PluginManifest m;
  try {
    m = parseManifest(
      await File(p.join(dir, 'plugin.json')).readAsString(),
    );
  } on FormatException catch (e) {
    throw InstallError(e.message);
  }
  if (!File(p.join(dir, m.main)).existsSync()) {
    throw InstallError(L.pluginErrMissingEntry(m.main));
  }
  return PluginPackage._(
    dir: dir,
    stage: stage,
    manifest: m,
    ops: exportsOf(dir, m.main),
    origin: origin,
    source: source,
    release: release,
    published: published,
  );
}

/// The shallowest directory containing plugin.json.
String? _findManifest(String root) {
  var level = [root];
  for (var depth = 0; depth < 4 && level.isNotEmpty; depth++) {
    level.sort();
    for (final d in level) {
      if (File(p.join(d, 'plugin.json')).existsSync()) return d;
    }
    level = [
      for (final d in level)
        for (final e in Directory(d).listSync())
          if (e is Directory &&
              !p.basename(e.path).startsWith('.') &&
              p.basename(e.path) != 'node_modules')
            e.path,
    ];
  }
  return null;
}

/// Reads from the source which app-recognised functions the entry module exports (without running the plugin).
/// Follows `export * from` / `export {…} from` into relative modules.
Set<String> exportsOf(String dir, String main) {
  final names = <String>{};
  final seen = <String>{};
  void scan(String rel) {
    final file = p.normalize(p.join(dir, rel));
    if (!p.isWithin(dir, file) || !seen.add(file) || seen.length > 50) return;
    final String src;
    try {
      src = File(file).readAsStringSync();
    } catch (_) {
      return;
    }
    final code = src
        .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '')
        .replaceAll(RegExp(r'(^|[^:])//.*', multiLine: true), r'$1');
    for (final m in RegExp(
      r'export\s+(?:async\s+)?function\s*\*?\s*([A-Za-z_$][\w$]*)',
    ).allMatches(code)) {
      names.add(m[1]!);
    }
    for (final m in RegExp(
      r'export\s+(?:const|let|var)\s+([A-Za-z_$][\w$]*)',
    ).allMatches(code)) {
      names.add(m[1]!);
    }
    for (final m in RegExp(
      r'''export\s*\{([^}]*)\}(?:\s*from\s*['"]([^'"]+)['"])?''',
    ).allMatches(code)) {
      for (final part in m[1]!.split(',')) {
        final w = part.trim().split(RegExp(r'\s+as\s+'));
        if (w.last.trim().isNotEmpty) names.add(w.last.trim());
      }
    }
    for (final m in RegExp(
      r'''export\s*\*\s*from\s*['"](\.{1,2}/[^'"]+)['"]''',
    ).allMatches(code)) {
      scan(p.join(p.dirname(rel), m[1]!));
    }
  }

  scan(main);
  return names.intersection(PluginSource.knownOps);
}

// ───────────── Download, extract ─────────────

HttpClient _client() {
  final proxy = systemProxy();
  final http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15)
    ..userAgent = 'YesPlayMusic/$appVersion';
  if (proxy != null) http.findProxy = proxy.findProxy;
  return http;
}

Future<Uint8List> _get(HttpClient http, Uri url) async =>
    (await _tryGet(http, url)) ??
    (throw InstallError(L.pluginErrNotFoundUrl('$url')));

/// Returns null on 404.
Future<Uint8List?> _tryGet(HttpClient http, Uri url) async {
  final req = await http.getUrl(url);
  if (url.host == 'api.github.com') {
    req.headers.set('Accept', 'application/vnd.github+json');
  }
  final res = await req.close().timeout(const Duration(seconds: 30));
  if (res.statusCode == 404) {
    await res.drain<void>();
    return null;
  }
  if (res.statusCode == 403 && url.host == 'api.github.com') {
    await res.drain<void>();
    throw InstallError(L.pluginErrGithubRateLimit);
  }
  if (res.statusCode != 200) {
    await res.drain<void>();
    throw InstallError(L.pluginErrDownloadHttp(res.statusCode));
  }
  if (res.contentLength > _maxBytes) {
    await res.drain<void>();
    throw InstallError(L.pluginErrTooLarge);
  }
  final out = BytesBuilder(copy: false);
  Future<Uint8List> readBody() async {
    await for (final chunk in res.timeout(const Duration(seconds: 60))) {
      out.add(chunk);
      if (out.length > _maxBytes) throw InstallError(L.pluginErrTooLarge);
    }
    return out.takeBytes();
  }
  return readBody().timeout(const Duration(minutes: 5));
}

Future<Map<String, Object?>?> _json(
  HttpClient http,
  Uri url, {
  bool allow404 = false,
}) async {
  final bytes = await _tryGet(http, url);
  if (bytes == null) {
    if (allow404) return null;
    throw InstallError(L.pluginErrNotFoundUrl('$url'));
  }
  final j = jsonDecode(utf8.decode(bytes));
  return j is Map<String, Object?> ? j : null;
}

void _preflightZip(Uint8List bytes) {
  // Inspect the central directory before archive's decoder materialises ZIP
  // symlink targets. The decoder eagerly expands those targets, so checking
  // ArchiveFile.isSymbolicLink afterwards is too late for a decompression bomb.
  if (bytes.length < 22) throw InstallError(L.pluginErrInvalidZip);
  final data = ByteData.sublistView(bytes);
  final minEocd = bytes.length - 22 - 0xffff;
  var eocd = -1;
  for (var i = bytes.length - 22; i >= (minEocd < 0 ? 0 : minEocd); i--) {
    if (data.getUint32(i, Endian.little) == 0x06054b50 &&
        i + 22 + data.getUint16(i + 20, Endian.little) == bytes.length) {
      eocd = i;
      break;
    }
  }
  if (eocd < 0) throw InstallError(L.pluginErrInvalidZip);

  final disk = data.getUint16(eocd + 4, Endian.little);
  final centralDisk = data.getUint16(eocd + 6, Endian.little);
  final diskEntries = data.getUint16(eocd + 8, Endian.little);
  final entryCount = data.getUint16(eocd + 10, Endian.little);
  final centralSize = data.getUint32(eocd + 12, Endian.little);
  final centralOffset = data.getUint32(eocd + 16, Endian.little);
  if (disk != 0 ||
      centralDisk != 0 ||
      diskEntries != entryCount ||
      entryCount == 0xffff ||
      centralSize == 0xffffffff ||
      centralOffset == 0xffffffff ||
      entryCount > _maxUnzippedFiles ||
      centralOffset + centralSize > eocd) {
    throw InstallError(L.pluginErrInvalidZip);
  }

  var cursor = centralOffset;
  var total = 0;
  for (var i = 0; i < entryCount; i++) {
    if (cursor + 46 > centralOffset + centralSize ||
        data.getUint32(cursor, Endian.little) != 0x02014b50) {
      throw InstallError(L.pluginErrInvalidZip);
    }
    final madeBy = data.getUint16(cursor + 4, Endian.little);
    final compressed = data.getUint32(cursor + 20, Endian.little);
    final uncompressed = data.getUint32(cursor + 24, Endian.little);
    final nameLength = data.getUint16(cursor + 28, Endian.little);
    final extraLength = data.getUint16(cursor + 30, Endian.little);
    final commentLength = data.getUint16(cursor + 32, Endian.little);
    final diskStart = data.getUint16(cursor + 34, Endian.little);
    final externalAttributes = data.getUint32(cursor + 38, Endian.little);
    final next = cursor + 46 + nameLength + extraLength + commentLength;
    if (next > centralOffset + centralSize ||
        diskStart != 0 ||
        compressed == 0xffffffff ||
        uncompressed == 0xffffffff ||
        uncompressed > _maxUnzippedBytes - total) {
      throw InstallError(L.pluginErrTooLarge);
    }
    // Unix file type 0120000 denotes a symbolic link.
    if ((madeBy >> 8) == 3 &&
        (((externalAttributes >> 16) & 0xf000) == 0xa000)) {
      throw InstallError(L.pluginErrInvalidZip);
    }
    total += uncompressed;
    cursor = next;
  }
  if (cursor != centralOffset + centralSize) {
    throw InstallError(L.pluginErrInvalidZip);
  }
}

Future<void> _unzip(Uint8List bytes, String dest) async {
  _preflightZip(bytes);
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw InstallError(L.pluginErrInvalidZip);
  }
  if (archive.files.length > _maxUnzippedFiles) {
    throw InstallError(L.pluginErrTooLarge);
  }

  var total = 0;
  var files = 0;
  final entries = <String, bool>{};
  for (final file in archive.files) {
    final raw = file.name.replaceAll(String.fromCharCode(92), '/');
    final segments = raw.split('/');
    if (raw.isEmpty ||
        raw.startsWith('/') ||
        RegExp(r'^[A-Za-z]:').hasMatch(raw) ||
        raw.contains(String.fromCharCode(0)) ||
        segments.any((part) => part == '..' || part.contains(':'))) {
      throw InstallError(L.pluginErrInvalidZip);
    }
    if (file.isSymbolicLink) {
      // Never materialise archive links: a later entry could write through one.
      throw InstallError(L.pluginErrInvalidZip);
    }
    final name = p.posix.normalize(raw);
    if (name == '.' || name.startsWith('../')) {
      throw InstallError(L.pluginErrInvalidZip);
    }
    final path = _inside(dest, name);
    if (path == null) throw InstallError(L.pluginErrInvalidZip);
    final isFile = file.isFile;
    final key = name.toLowerCase();
    if (entries.containsKey(key) ||
        entries.entries.any((entry) =>
            key.startsWith('${entry.key}/') && entry.value) ||
        (isFile && entries.keys.any((existing) => existing.startsWith('$key/')))) {
      throw InstallError(L.pluginErrInvalidZip);
    }
    entries[key] = isFile;

    if (isFile) {
      files++;
      if (files > _maxUnzippedFiles ||
          file.size < 0 ||
          file.size > _maxUnzippedBytes - total) {
        throw InstallError(L.pluginErrTooLarge);
      }
      final content = file.content;
      if (content.length != file.size ||
          content.length > _maxUnzippedBytes - total) {
        throw InstallError(L.pluginErrTooLarge);
      }
      total += content.length;
      await File(path).parent.create(recursive: true);
      await File(path).writeAsBytes(content, flush: true);
    } else {
      await Directory(path).create(recursive: true);
    }
  }
}

/// Copies regular files and directories only. Symlinks are skipped: a plugin folder
/// with a link like `data -> ~/.ssh` would otherwise copy files from outside it
/// into the plugin directory, where the plugin can read them.
Future<void> _copyDir(String from, String to) async {
  await Directory(to).create(recursive: true);
  var total = 0;
  var files = 0;
  await for (final entry in Directory(
    from,
  ).list(recursive: true, followLinks: false)) {
    final rel = p.relative(entry.path, from: from);
    if (entry is Directory) {
      await Directory(p.join(to, rel)).create(recursive: true);
    } else if (entry is File) {
      files++;
      final size = await entry.length();
      if (files > _maxUnzippedFiles ||
          size > _maxUnzippedBytes - total) {
        throw InstallError(L.pluginErrTooLarge);
      }
      total += size;
      final destination = p.join(to, rel);
      await File(destination).parent.create(recursive: true);
      await entry.copy(destination);
    }
  }
}

