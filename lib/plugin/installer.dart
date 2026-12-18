// Plugin install/update, web edition.
//
// Downloading, unpacking, zip-bomb limits and permission checks all happen on the
// server; the browser only sends the link (or picks a file to upload) and gets a
// staged package description back. Everything the UI needs to show a preview card
// — manifest, exported ops, origin, release, publish date — travels in that JSON.

import '../backend/api.dart';
import '../l10n/l10n.dart';
import '../version.dart';
import 'manifest.dart';

/// Installation failed; [message] can be shown to the user as-is.
class InstallError implements Exception {
  InstallError(this.message);
  final String message;

  @override
  String toString() => message;
}

/// A GitHub location entered by the user.
class GitHubRef {
  const GitHubRef(this.owner, this.repo, {this.tag, this.ref, this.path = ''});
  final String owner, repo;
  final String? tag, ref;
  final String path;

  String get slug => '$owner/$repo';
}

/// Parses the link the user entered into a GitHub location; null when it isn't one.
GitHubRef? parseGitHub(String input) {
  var s = input.trim();
  if (RegExp(r'^[\w-]+/[\w.-]+$').hasMatch(s)) s = 'github.com/$s';
  if (!s.contains('://')) s = 'https://$s';
  final u = Uri.tryParse(s);
  if (u == null) return null;
  final host = u.host.toLowerCase();
  if (host != 'github.com' && host != 'www.github.com') return null;
  final seg = u.pathSegments.where((x) => x.isNotEmpty).toList();
  if (seg.length < 2) return null;
  final owner = seg[0], repo = seg[1].replaceFirst(RegExp(r'\.git$'), '');
  if (seg.length == 2) return GitHubRef(owner, repo);
  switch (seg[2]) {
    case 'releases':
      if (seg.length >= 5 && seg[3] == 'tag') {
        return GitHubRef(owner, repo, tag: seg[4]);
      }
      if (seg.length == 3 || (seg.length == 4 && seg[3] == 'latest')) {
        return GitHubRef(owner, repo);
      }
      return null;
    case 'tree' when seg.length >= 4:
      return GitHubRef(owner, repo, ref: seg[3], path: seg.skip(4).join('/'));
    case 'blob' when seg.length >= 5:
      final rest = seg.skip(4).toList();
      if (rest.last == 'plugin.json') rest.removeLast();
      return GitHubRef(owner, repo, ref: seg[3], path: rest.join('/'));
  }
  return null;
}

/// Whether two install links are the same plugin.
bool sameOrigin(String a, String b) {
  if (a.isEmpty || b.isEmpty) return a.isEmpty && b.isEmpty;
  final ga = parseGitHub(a), gb = parseGitHub(b);
  return ga != null &&
      gb != null &&
      ga.slug.toLowerCase() == gb.slug.toLowerCase();
}

/// An install link as shown to the user: github.com/owner/repo, or host+path.
String originLabel(String origin) {
  if (origin.isEmpty) return '';
  final gh = parseGitHub(origin);
  if (gh != null) return 'github.com/${gh.slug}';
  final u = Uri.tryParse(origin);
  return u == null || u.host.isEmpty ? origin : '${u.host}${u.path}';
}

/// Whether [next] asks for permissions [current] doesn't have.
bool permissionsGrow(PluginManifest current, PluginManifest next) {
  final hosts = current.network.toSet(),
      programs = current.process.toSet(),
      ipc = current.ipc.toSet();
  final net =
      !hosts.contains('*') && next.network.any((h) => !hosts.contains(h));
  final proc =
      !programs.contains('*') && next.process.any((x) => !programs.contains(x));
  final player = current.player.toSet();
  final playerAccess = next.player.any((x) => !player.contains(x));
  return net || proc || next.ipc.any((x) => !ipc.contains(x)) || playerAccess ||
      (next.localLibrary && !current.localLibrary);
}

/// A downloaded-but-not-yet-installed plugin, staged on the server.
class PluginPackage {
  PluginPackage({
    required this.token,
    required this.manifest,
    required this.ops,
    required this.origin,
    required this.source,
    this.release = '',
    this.published,
  });

  /// Handle for the staging directory on the server.
  final String token;

  /// Staging directory on the server (shown on the preview card).
  String get dir => token;

  final PluginManifest manifest;

  /// Features (Ops) exported in the source that the app recognises.
  final Set<String> ops;

  /// The link remembered for update checks; empty when uploaded as a zip.
  final String origin;

  /// The origin shown to the user: github.com/owner/repo, or the link's host.
  final String source;

  /// Release tag; empty when a branch or another link was installed.
  final String release;
  final DateTime? published;

  /// Why it can't be installed on the current app version.
  String? get blocked =>
      manifest.minAppVersion.isNotEmpty &&
          compareVersions(appVersion, manifest.minAppVersion) < 0
      ? L.pluginErrMinAppVersion(manifest.minAppVersion, appVersion)
      : null;

  /// Drops the server-side staging directory.
  Future<void> discard() async {
    try {
      await Api.instance.postJson('/api/plugins/discard', {'token': token});
    } catch (_) {}
  }

  factory PluginPackage.fromJson(Map<String, Object?> j) {
    final raw = j['manifest'];
    final m = raw is Map<String, Object?>
        ? PluginManifest.fromJson(raw)
        : (throw InstallError(L.pluginErrManifestObject));
    return PluginPackage(
      token: '${j['token'] ?? ''}',
      manifest: m,
      ops: {
        for (final x in (j['ops'] as List? ?? const []))
          if (x is String) x,
      },
      origin: '${j['origin'] ?? ''}',
      source: '${j['source'] ?? ''}',
      release: '${j['release'] ?? ''}',
      published: DateTime.tryParse('${j['published'] ?? ''}'),
    );
  }
}

Future<PluginPackage> _post(String path, Map<String, Object?> body) async {
  final Map<String, Object?> j;
  try {
    j = await Api.instance.postJson(path, body);
  } on ApiException catch (e) {
    throw InstallError(e.message);
  }
  final pkg = j['package'];
  if (pkg is! Map<String, Object?>) {
    throw InstallError('${j['error'] ?? L.pluginErrNotObject('', 'install')}');
  }
  return PluginPackage.fromJson(pkg);
}

/// Downloads [link] into the server's staging area so the user can review it.
Future<PluginPackage> fetchPlugin(
  String link, {
  required String pluginsRoot,
}) => _post('/api/plugins/fetch', {'link': link});

/// Reads a plugin from a folder *on the server* (a share the admin mounted).
/// The browser can't browse that filesystem, so the path comes from the user.
Future<PluginPackage> fetchPluginFromFolder(
  String folder, {
  required String pluginsRoot,
}) => _post('/api/plugins/fetch', {'folder': folder});

/// Moves a staged package into the plugin directory. Returns the plugin id.
Future<String> installPlugin(
  PluginPackage pkg, {
  required String pluginsRoot,
  String? replace,
}) async {
  final Map<String, Object?> j;
  try {
    j = await Api.instance.postJson('/api/plugins/install', {
      'token': pkg.token,
      'replace': ?replace,
    });
  } on ApiException catch (e) {
    throw InstallError(e.message);
  }
  return '${j['id'] ?? pkg.manifest.id}';
}

/// The latest release tag of [gh], or null when there is none.
Future<String?> latestGitHubVersion(GitHubRef gh, {bool strict = false}) async {
  try {
    final j = await Api.instance.postJson('/api/plugins/latest-version', {
      'owner': gh.owner,
      'repo': gh.repo,
      if (gh.tag != null) 'tag': gh.tag,
      'strict': strict,
    });
    final v = j['version'];
    return v is String && v.isNotEmpty ? v : null;
  } catch (_) {
    return null;
  }
}
