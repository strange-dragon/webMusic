// Plugin manifest (plugin.json) — the one piece of the plugin system both sides
// need: the server parses and validates it when installing, the browser needs
// the same model to render settings, navigation and search kinds.
//
// Error messages are produced through a small translator so each side can localise
// them with its own tables without duplicating the validation rules.

import 'dart:convert';

import 'package:path/path.dart' as p;

import 'models.dart';

/// `(key, args) -> message`. Falls back to English when not supplied.
typedef ManifestText = String Function(String key, List<String> args);

String _en(String key, List<String> a) => switch (key) {
  'json' => 'plugin.json is not valid JSON: ${a.isEmpty ? '' : a.first}',
  'object' => 'plugin.json must be a JSON object',
  'idChars' => 'Plugin id may only contain a-z, 0-9, dot, dash and underscore (got "${a.first}")',
  'idLocal' => '"local" is reserved for the built-in local library',
  'noName' => 'plugin.json is missing "name"',
  'main' => 'Plugin entry "${a.first}" must be a .js/.mjs file inside the plugin folder',
  'icon' => 'Plugin icon "${a.first}" must be a .png/.jpg/.webp inside the plugin folder',
  'player' => 'permissions.player contains unsupported value "${a.first}"; only "state" and "lyrics" are supported',
  _ => key,
};

class PluginManifest {
  const PluginManifest({
    required this.info,
    required this.main,
    this.minAppVersion = '',
    this.network = const [],
    this.process = const [],
    this.ipc = const [],
    this.player = const [],
    this.localLibrary = false,
    this.description = '',
    this.author = '',
    this.icon = '',
    this.repository = '',
    this.raw = const {},
  });

  final SourceInfo info;
  String get id => info.id;
  final String main, minAppVersion;
  final List<String> network, process, ipc, player;
  final bool localLibrary;

  /// One or two sentences shown on the plugin card; optional.
  final String description, author;

  /// Relative path to a .png/.jpg/.webp inside the plugin folder.
  final String icon;

  /// Optional GitHub repository, used for update checks when no origin is known.
  final String repository;

  /// The original JSON, forwarded to the plugin runtime.
  final Map<String, Object?> raw;

  static final _id = RegExp(r'^[a-z0-9][a-z0-9._-]{0,63}$');

  /// A relative path inside the plugin folder: not absolute, no drive letter, no `..` segment.
  static bool _safeRelative(String path) {
    final unified = path.replaceAll(r'\', '/');
    if (unified.startsWith('/') || p.isAbsolute(path)) return false;
    final segs = unified.split('/');
    return !segs.any((x) => x == '..' || x.contains(':'));
  }

  /// Parses and validates. Throws [FormatException] with a user-showable message.
  factory PluginManifest.parse(String text, {ManifestText? tr}) {
    final t = tr ?? _en;
    final Object? j;
    try {
      j = jsonDecode(text);
    } on FormatException catch (e) {
      throw FormatException(t('json', [e.message]));
    }
    if (j is! Map<String, Object?>) throw FormatException(t('object', const []));
    return PluginManifest.fromJson(j, tr: tr);
  }

  /// Validates an already decoded plugin.json.
  factory PluginManifest.fromJson(Map<String, Object?> j, {ManifestText? tr}) {
    final t = tr ?? _en;
    final info = SourceInfo.fromJson(j);
    if (!_id.hasMatch(info.id)) throw FormatException(t('idChars', [info.id]));
    if (info.id == 'local') throw FormatException(t('idLocal', const []));
    if (info.name.isEmpty) throw FormatException(t('noName', const []));
    final main = j['main'] is String ? j['main'] as String : 'index.js';
    if (!_safeRelative(main) || !RegExp(r'\.(m?js)$').hasMatch(main)) {
      throw FormatException(t('main', [main]));
    }
    final icon = j['icon'] is String ? (j['icon'] as String).trim() : '';
    if (icon.isNotEmpty &&
        (!_safeRelative(icon) ||
            !RegExp(
              r'\.(png|jpe?g|webp)$',
              caseSensitive: false,
            ).hasMatch(icon))) {
      throw FormatException(t('icon', [icon]));
    }
    final perms = j['permissions'] is Map ? j['permissions'] as Map : const {};
    List<String> strings(Object? v) => v is List
        ? [
            for (final x in v)
              if (x is String) x,
          ]
        : const [];
    List<String> player(Object? v) {
      if (v == null) return const [];
      const valid = {'state', 'lyrics'};
      if (v is! List) throw FormatException(t('player', ['$v']));
      final out = <String>[];
      for (final x in v) {
        if (x is! String || !valid.contains(x)) {
          throw FormatException(t('player', ['$x']));
        }
        if (!out.contains(x)) out.add(x);
      }
      return out;
    }
    return PluginManifest(
      info: info,
      main: p.normalize(main),
      minAppVersion: j['minAppVersion'] is String
          ? j['minAppVersion'] as String
          : '',
      network: strings(perms['network']),
      process: perms['process'] == true
          ? const ['*']
          : strings(perms['process']),
      ipc: strings(perms['ipc']),
      player: player(perms['player']),
      localLibrary: perms['localLibrary'] == true,
      description: j['description'] is String
          ? (j['description'] as String).trim()
          : '',
      author: switch (j['author']) {
        final String a => a.trim(),
        {'name': final String a} => a.trim(),
        _ => '',
      },
      icon: icon.isEmpty ? '' : p.normalize(icon),
      repository: switch (j['repository']) {
        final String r => r.trim(),
        {'url': final String r} => r.trim(),
        _ => '',
      },
      raw: j,
    );
  }

  /// The JSON this manifest came from (what the plugin runtime receives).
  Map<String, Object?> toJson() => raw;
}

/// Whether [host] is within [allowed] (permissions.network). [settingHost] replaces
/// `{setting:key}` with the host name of that address in settings.
bool hostAllowed(
  String host,
  List<String> allowed, {
  String? Function(String key)? settingHost,
}) {
  host = host.toLowerCase();
  if (host.isEmpty) return false;
  for (var a in allowed) {
    a = a.trim().toLowerCase();
    if (a == '*') return true;
    final m = RegExp(r'^\{setting:([^{}]+)\}$').firstMatch(a);
    if (m != null) {
      final h = settingHost?.call(m[1]!);
      if (h != null && h.isNotEmpty && h.toLowerCase() == host) return true;
      continue;
    }
    if (a.startsWith('*.')) {
      if (host.endsWith(a.substring(1))) return true;
      continue;
    }
    if (a == host) return true;
  }
  return false;
}
