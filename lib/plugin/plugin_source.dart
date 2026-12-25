// A plugin source as the browser sees it.
//
// The plugin runs on the server — QuickJS in its own isolate, with the host API,
// network permissions and per-user storage. What is left here is the part the UI
// talks to: the manifest, the settings, and one method per exported op, all
// funnelling through [invoke] which posts to /api/plugins. Keeping this class
// means the pages, AppState and the cached-data layer need no changes at all.

import 'dart:async';
import 'dart:math' as math;

import 'package:ypm_core/ypm_core.dart';

import '../backend/api.dart';
import '../l10n/l10n.dart';
import 'locale.dart';

/// Asks the host to do something the plugin cannot do itself (QR prompt).
/// On the web the server performs this and streams the prompt back
/// over the plugin channel, so the app only registers the handler.
typedef PluginAsk =
    Future<Object?> Function(
      PluginSource plugin,
      String op,
      Map<String, Object?> args,
    );

class PluginSource extends Source {
  PluginSource({
    required this.manifest,
    required this.dir,
    required this.exports,
    Map<String, String> settings = const {},
    this.allowPrograms = false,
    this.onLog,
  }) : _settings = Map<String, String>.from(settings);

  /// The user allowed this plugin to run local programs.
  final bool allowPrograms;

  final PluginManifest manifest;

  /// The plugin folder on the server; opaque here, used as a handle.
  final String dir;

  /// Ops the plugin exports (reported by the server when it loaded it).
  final Set<String> exports;

  final Map<String, String> _settings;

  /// Plugin console output relayed by the server.
  void Function(String level, String message)? onLog;

  /// Why the plugin stopped mid-run; null while running normally.
  String? stopped;

  /// Called when the plugin stops mid-run (not including [close]).
  void Function(PluginSource source)? onStopped;

  /// App UI language (BCP-47); plugins translate their static text with it.
  static String language = 'zh-CN';
  static String? _lastLanguageQueued;
  static Future<void> _languageQueue = Future<void>.value();

  /// The plugin runtime is shared by the NAS, not owned by a browser session.
  /// Only an administrator may update its language. Requests are serialized
  /// and identical pending values are coalesced to avoid cross-tab races.
  static Future<void> setRuntimeLanguage(String tag) {
    final value = tag.trim();
    if (Api.instance.user?.isAdmin != true || value.isEmpty) {
      return Future<void>.value();
    }
    if (_lastLanguageQueued == value) return _languageQueue;
    _lastLanguageQueued = value;
    _languageQueue = _languageQueue.then((_) async {
      try {
        await Api.instance.setPluginLanguage(value);
      } catch (_) {
        if (_lastLanguageQueued == value) _lastLanguageQueued = null;
      }
    });
    return _languageQueue;
  }

  /// Receives cache invalidations returned by the server for this browser session.
  static void Function(PluginSource plugin, List<String>? paths)? onCacheInvalidated;
  static Future<bool> Function(PluginSource plugin, Map<String, Object?> options)? onUiDialog;
  static void Function(String text)? onUiToast;
  static void Function(PluginSource plugin, String url)? onOpenUrl;
  static Map<String, Object?>? Function(PluginSource plugin, String permission)?
  onPlayerRequest;

  Future<void> _pollUiDialogs(String session, bool Function() active) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    while (active()) {
      try {
        final response = await Api.instance.pluginUiDialog(manifest.id, session);
        final raw = response['dialog'];
        if (raw is Map) {
          final options = raw.cast<String, Object?>();
          final id = options['id'];
          if (id is String) {
            final confirmed = await onUiDialog?.call(this, options) ?? false;
            await Api.instance.answerPluginUiDialog(
              manifest.id, session, id, confirmed,
            );
          }
        }
        final rawPlayer = response['playerRequest'];
        if (rawPlayer is Map) {
          final request = rawPlayer.cast<String, Object?>();
          final id = request['id'];
          final permission = request['permission'];
          if (id is String && permission is String) {
            final snapshot = onPlayerRequest?.call(this, permission);
            await Api.instance.answerPluginUiDialog(
              manifest.id,
              session,
              id,
              false,
              kind: 'player',
              snapshot: snapshot,
            );
          }
        }
      } catch (_) {
        if (!active()) break;
      }
      if (active()) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    }
  }

  /// Handler for prompts the plugin raises (QR sign-in etc.).
  static PluginAsk? onAsk;

  /// Absolute plugin directory on the NAS, reported by `/api/plugins/list`.
  static String serverPluginDir = '';

  @override
  SourceInfo get info => manifest.info;

  @override
  Set<String> get ops => exports;

  @override
  bool can(String op) {
    if (!super.can(op)) return false;
    for (final s in info.settings) {
      if (s.type == 'boolean' && s.op == op && setting(s.key) != 'true') {
        return false;
      }
    }
    return true;
  }

  /// Rebuilds a source from a /api/plugins payload entry.
  factory PluginSource.fromJson(Map<String, Object?> j) {
    final raw = j['manifest'];
    final m = PluginManifest.fromJson(
      raw is Map<String, Object?> ? raw : const {},
    );
    return PluginSource(
      manifest: m,
      dir: '${j['dir'] ?? m.id}',
      exports: {
        for (final x in (j['exports'] as List? ?? const []))
          if (x is String) x,
      },
      settings: {
        for (final e in (j['settings'] as Map? ?? const {}).entries)
          '${e.key}': '${e.value}',
      },
      allowPrograms: j['allowPrograms'] == true,
    )..stopped = j['stopped'] is String ? j['stopped'] as String : null;
  }

  static Future<PluginSource> start(
    String dir, {
    String dataRoot = '',
    void Function(String level, String message)? onLog,
    bool allowPrograms = false,
  }) async {
    // The server owns plugin lifecycles. Listing plugins also restarts a
    // stopped isolate when needed, without granting this browser permission to
    // perform a NAS-wide administrative reload.
    final j = await Api.instance.postJson('/api/plugins/list');
    final plugins = j['plugins'];
    if (plugins is List) {
      for (final entry in plugins) {
        if (entry is Map<String, Object?> && entry['dir'] == dir) {
          return PluginSource.fromJson(entry)..onLog = onLog;
        }
      }
    }
    final failures = j['failed'];
    final reason = failures is Map ? failures[dir] : null;
    throw SourceError(
      SourceErrorKind.setup,
      reason is String && reason.isNotEmpty ? reason : L.pluginErrStopped(dir),
    );
  }

  bool get _dead => stopped != null;

  /// Calls the plugin; every song in the result is tagged with this source's id.
  Future<Object?> invoke(String op, [Map<String, Object?>? params]) async {
    if (_dead) {
      throw SourceError(SourceErrorKind.failed, L.pluginErrStopped(info.name));
    }
    final session = List.generate(
      4,
      (_) => math.Random.secure().nextInt(0x100000000).toRadixString(16).padLeft(8, '0'),
    ).join();
    var polling = true;
    final poll = _pollUiDialogs(session, () => polling);
    final Map<String, Object?> j;
    try {
      j = await Api.instance.postJson(
        '/api/plugins/${Uri.encodeComponent(manifest.id)}/invoke',
        {'op': op, 'params': ?params, 'uiSession': session},
      );
    } on ApiException catch (e) {
      throw SourceError(
        SourceErrorKind.failed,
        e.status == 404 ? L.pluginErrStopped(info.name) : e.message,
      );
    } finally {
      polling = false;
      await poll;
    }
    if (j['stopped'] is String) {
      stopped = j['stopped'] as String;
      onStopped?.call(this);
    }
    final invalidations = j['cacheInvalidations'];
    if (invalidations is Map) {
      final rawPaths = invalidations['paths'];
      onCacheInvalidated?.call(
        this,
        rawPaths is List ? rawPaths.whereType<String>().toList() : null,
      );
    }
    final rawToasts = j['uiToasts'];
    if (rawToasts is List) {
      for (final text in rawToasts.whereType<String>()) {
        onUiToast?.call(text);
      }
    }
    final rawOpenUrls = j['openUrls'];
    if (rawOpenUrls is List) {
      for (final url in rawOpenUrls.whereType<String>()) {
        onOpenUrl?.call(this, url);
      }
    }
    if (j['error'] case final String message) {
      final kind = SourceErrorKind.values.firstWhere(
        (kind) => kind.name == j['errorKind'],
        orElse: () => SourceErrorKind.failed,
      );
      throw SourceError(kind, message);
    }
    return _tag(j['data']);
  }

  Object? _tag(Object? v, [String? key]) {
    if (v is List) {
      for (final x in v) {
        if (key == 'tracks' && x is Map) x['source'] = manifest.id;
        _tag(x);
      }
    } else if (v is Map) {
      for (final e in v.entries) {
        _tag(e.value, e.key as String?);
      }
    }
    return v;
  }

  /// The raw object returned by the plugin (songs already tagged with this source's id).
  Future<Object?> raw(
    String op, [
    Map<String, Object?>? params,
    bool trackList = false,
  ]) async {
    final v = await invoke(op, params);
    if (trackList && v is List) {
      for (final t in v) {
        if (t is Map) t['source'] = manifest.id;
      }
    }
    return v;
  }

  Future<Json> _obj(String op, [Map<String, Object?>? params]) async {
    final v = await invoke(op, params);
    if (v is Map) return v.cast();
    throw SourceError(SourceErrorKind.failed, L.pluginErrNotObject(info.name, op));
  }

  Future<List<Json>> _list(String op, [Map<String, Object?>? params]) async {
    final v = await invoke(op, params);
    if (v is List) {
      return [
        for (final x in v)
          if (x is Map) x.cast(),
      ];
    }
    if (v == null) return const [];
    throw SourceError(SourceErrorKind.failed, L.pluginErrNotArray(info.name, op));
  }

  Future<List<Track>> _tracks(String op, [Map<String, Object?>? p]) async => [
    for (final t
        in (await _list(op, p)
          ..forEach((t) => t['source'] = manifest.id)))
      Track.fromJson(t),
  ];

  // ── Localisation & settings ──

  /// Translates static text (e.g. plugin.json fields) with `locales/<language>.json`.
  String tr(String text) => pluginTranslate(manifest.id, language, text);

  @override
  String setting(String key) => _settings[key] ?? '';

  @override
  Future<void> setSetting(String key, String value) async {
    _settings[key] = value;
    try {
      await Api.instance.postJson(
        '/api/plugins/${Uri.encodeComponent(manifest.id)}/settings',
        {'key': key, 'value': value},
      );
    } on ApiException catch (e) {
      throw SourceError(SourceErrorKind.failed, e.message);
    }
  }

  @override
  Future<String> testConnection(Map<String, String> settings) async {
    final v = await invoke(Op.testConnection, {'settings': settings});
    if (v is String) return v;
    if (v is Map && v['message'] is String) return v['message'] as String;
    return '';
  }

  // ── Account ──

  Future<Account?> _account(String op) async {
    final v = await invoke(op);
    return v is Map ? Account.fromJson(v.cast()) : null;
  }

  @override
  Future<Account?> signIn() async {
    var active = true;
    var lastRevision = 0;
    Future<void> pollPrompt() async {
      while (active) {
        try {
          final response = await Api.instance.pluginSignInPrompt(manifest.id);
          final revision = (response['revision'] as num?)?.toInt() ?? 0;
          final raw = response['prompt'];
          if (raw is Map && revision > lastRevision) {
            lastRevision = revision;
            await onAsk?.call(this, 'signInPrompt', raw.cast<String, Object?>());
          }
        } catch (_) {
          // Sign-in itself reports the authoritative error. Polling is only
          // the transport for optional QR / status updates.
        }
        if (!active) break;
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    }

    final polling = pollPrompt();
    try {
      return await _account(Op.signIn);
    } finally {
      active = false;
      await polling;
    }
  }
  @override
  Future<void> signOut() => invoke(Op.signOut);
  @override
  Future<Account?> account() => _account(Op.account);
  @override
  Future<Profile> profile() async => Profile.fromJson(await _obj(Op.profile));

  // ── Discover ──

  @override
  Future<Browse> home() async => Browse.fromJson(await _obj(Op.home));
  @override
  Future<Browse> browse(String page) async =>
      Browse.fromJson(await _obj(Op.browse, {'page': page}));
  @override
  Future<SearchResult> search(
    String query,
    SearchKind kind, {
    int offset = 0,
  }) async => SearchResult.fromJson(
    await _obj(Op.search, {
      'query': query,
      'kind': kind.name,
      'offset': offset,
    }),
  );
  @override
  Future<List<HotSearch>> hotSearches() async =>
      HotSearch.listFrom(await invoke(Op.hotSearches, const {}));
  @override
  Future<SearchResult> library(SearchKind kind, {int offset = 0}) async =>
      SearchResult.fromJson(
        await _obj(Op.library, {'kind': kind.name, 'offset': offset}),
      );

  @override
  Future<List<String>> suggest(String query) async {
    final v = await invoke(Op.suggest, {'query': query});
    return [
      if (v is List)
        for (final x in v)
          if (x != null) '$x',
    ];
  }

  // ── Library ──

  @override
  Future<List<Track>> recent() => _tracks(Op.recent);

  @override
  Future<List<Track>> similar(String id) => _tracks(Op.similar, {'id': id});
  @override
  Future<TrackPage> station(String id, {String seed = ''}) async =>
      TrackPage.fromJson(await _obj(Op.station, {'id': id, 'seed': seed}));
  @override
  Future<void> dislike(String id, {String station = ''}) =>
      invoke(Op.dislike, {'id': id, 'station': station});

  @override
  Future<CommentPage> comments(
    String id, {
    String sort = 'hot',
    int offset = 0,
  }) async => CommentPage.fromJson(
    await _obj(Op.comments, {'id': id, 'sort': sort, 'offset': offset}),
  );

  @override
  Future<Comment?> postComment(
    String id,
    String text, {
    String replyTo = '',
  }) async {
    final v = await invoke(Op.postComment, {
      'id': id,
      'text': text,
      'replyTo': replyTo,
    });
    return v is Map ? Comment.fromJson(v.cast()) : null;
  }

  @override
  Future<void> likeComment(String id, String commentId, bool on) =>
      invoke(Op.likeComment, {'id': id, 'commentId': commentId, 'on': on});
  @override
  Future<TrackMenu> trackMenu(Track track, {String playlist = ''}) async =>
      TrackMenu.fromJson(
        await invoke(Op.trackMenu, {
          'track': track.toJson(),
          'playlist': playlist,
        }),
      );
  @override
  Future<MenuResult> menuAction(
    String id,
    Track track, {
    String playlist = '',
  }) async => MenuResult.fromJson(
    await invoke(Op.menuAction, {
      'id': id,
      'track': track.toJson(),
      'playlist': playlist,
    }),
  );
  @override
  Future<void> played(Track track) async {
    if (!can(Op.played)) return;
    try {
      await invoke(Op.played, {'id': track.id});
    } on SourceError catch (_) {}
  }

  @override
  Future<void> nowPlaying(Track track) =>
      invoke(Op.nowPlaying, {'track': track.toJson()});
  @override
  Future<void> scrobble(
    Track track, {
    required DateTime startedAt,
    required int playedMs,
  }) => invoke(Op.scrobble, {
    'track': track.toJson(),
    'startedAt': startedAt.toUtc().toIso8601String(),
    'played': playedMs,
  });

  @override
  Future<void> playback(
    Track? track, {
    required bool playing,
    required int positionMs,
  }) => invoke(Op.playback, {
    'track': track?.toJson(),
    'playing': playing,
    'position': positionMs,
  });

  @override
  Future<void> lyricsChanged(Map<String, Object?> snapshot) =>
      invoke(Op.lyricsChanged, snapshot);

  @override
  Future<TrackPage> liked({int offset = 0}) async =>
      TrackPage.fromJson(await _obj(Op.liked, {'offset': offset}));
  @override
  Future<Map<String, bool>> isLiked(List<String> ids) async {
    final v = await invoke(Op.isLiked, {'ids': ids});
    if (v is Map) {
      return {for (final e in v.entries) '${e.key}': e.value == true};
    }
    // Also accepts a boolean array matching ids one-to-one.
    if (v is List) {
      return {
        for (var i = 0; i < ids.length && i < v.length; i++)
          ids[i]: v[i] == true,
      };
    }
    return {};
  }

  @override
  Future<void> like(String id, bool on) =>
      invoke(Op.like, {'id': id, 'on': on});
  @override
  Future<AlbumPage> album(String id) async =>
      AlbumPage.fromJson(await _obj(Op.album, {'id': id}));
  @override
  Future<ArtistPage> artist(String id) async =>
      ArtistPage.fromJson(await _obj(Op.artist, {'id': id}));
  @override
  Future<void> saveAlbum(String id, bool on) =>
      invoke(Op.saveAlbum, {'id': id, 'on': on});
  @override
  Future<void> followArtist(String id, bool on) =>
      invoke(Op.followArtist, {'id': id, 'on': on});
  @override
  Future<List<Album>> savedAlbums({int offset = 0}) async {
    // Also accepts {albums, more}, same as what library returns
    final v = await invoke(Op.savedAlbums, {'offset': offset});
    if (v is Map) return SearchResult.fromJson(v.cast()).albums;
    if (v == null || v is List) {
      return [
        for (final a in v as List? ?? const [])
          if (a is Map) Album.fromJson(a.cast()),
      ];
    }
    throw SourceError(
      SourceErrorKind.failed,
      L.pluginErrNotArray(info.name, Op.savedAlbums),
    );
  }

  // ── Playlists ──

  @override
  Future<List<Playlist>> playlists() async => [
    for (final x in await _list(Op.playlists)) Playlist.fromJson(x),
  ];
  @override
  Future<Playlist> playlist(String id) async =>
      Playlist.fromJson(await _obj(Op.playlist, {'id': id}));
  @override
  Future<void> savePlaylist(String id, bool on) =>
      invoke(Op.savePlaylist, {'id': id, 'on': on});
  @override
  Future<Playlist> createPlaylist(String name) async =>
      Playlist.fromJson(await _obj(Op.createPlaylist, {'name': name}));
  @override
  Future<void> renamePlaylist(String id, String name) =>
      invoke(Op.renamePlaylist, {'id': id, 'name': name});
  @override
  Future<void> deletePlaylist(String id) =>
      invoke(Op.deletePlaylist, {'id': id});
  @override
  Future<void> addToPlaylist(String id, List<String> trackIds) =>
      invoke(Op.addToPlaylist, {'id': id, 'trackIds': trackIds});
  @override
  Future<void> removeFromPlaylist(String id, List<String> trackIds) =>
      invoke(Op.removeFromPlaylist, {'id': id, 'trackIds': trackIds});
  @override
  Future<void> movePlaylistTrack(String id, int from, int to) =>
      invoke(Op.movePlaylistTrack, {'id': id, 'from': from, 'to': to});

  // ── Playback ──

  @override
  Future<Lyrics> lyrics(String id) async =>
      Lyrics.fromJson(await _obj(Op.lyrics, {'id': id}));

  /// The server returns a same-origin URL it can proxy with the right headers,
  /// so the browser never talks to the streaming host directly.
  @override
  Future<AudioStream> stream(String id, {String quality = 'high'}) async {
    final s = AudioStream.fromJson(
      await _obj(Op.stream, {'id': id, 'quality': quality}),
    );
    if (s.url.isEmpty) {
      throw SourceError(SourceErrorKind.failed, L.pluginErrInvalidStreamUrl(info.name));
    }
    return s.url.startsWith('/api/')
        ? s
        : AudioStream(
            url: Api.instance.streamUrl(manifest.id, id, quality: quality),
            type: s.type,
            quality: s.quality,
            bitRate: s.bitRate,
            size: s.size,
            headers: const {}, // Upstream headers stay on the NAS proxy.
            gain: s.gain,
            peak: s.peak,
            albumGain: s.albumGain,
            albumPeak: s.albumPeak,
          );
  }

  @override
  Future<void> close() async {
    stopped ??= '';
  }
}

/// Loads every plugin the server knows about.
///
/// The desktop version walked the plugin directory and started an isolate per
/// folder; the server has already done that, so this only maps its payload onto
/// [PluginSource] objects. [root] and [dataRoot] stay in the signature so
/// AppState's call site is unchanged.
Future<List<PluginSource>> startPlugins(
  String root, {
  String dataRoot = '',
  Map<String, String>? failed,
  void Function(String plugin, String level, String message)? onLog,
  Set<String> allowPrograms = const {},
  Set<String> disabled = const {},
  Map<String, PluginManifest>? skipped,
}) async {
  final Map<String, Object?> j;
  try {
    j = await Api.instance.postJson('/api/plugins/list');
  } on ApiException catch (e) {
    failed?['server'] = e.message;
    return const [];
  }
  PluginSource.serverPluginDir = '${j['pluginDir'] ?? ''}';
  for (final e in (j['failed'] as Map? ?? const {}).entries) {
    failed?['${e.key}'] = '${e.value}';
  }
  for (final e in (j['disabled'] as Map? ?? const {}).entries) {
    final raw = e.value;
    if (raw is Map<String, Object?>) {
      try {
        skipped?['${e.key}'] = PluginManifest.fromJson(raw);
      } catch (_) {}
    }
  }
  final out = <PluginSource>[];
  for (final e in (j['plugins'] as List? ?? const [])) {
    if (e is! Map<String, Object?>) continue;
    try {
      final s = PluginSource.fromJson(e);
      // Disabled is a local browser preference. The server hosts one shared
      // plugin instance, so one user's toggle must not stop it for everyone.
      if (disabled.contains(s.manifest.id)) {
        skipped?[s.dir] = s.manifest;
        continue;
      }
      s.onLog = (l, m) => onLog?.call(s.manifest.id, l, m);
      out.add(s);
    } catch (err) {
      failed?['${e['dir'] ?? ''}'] = '$err';
    }
  }
  return out;
}
