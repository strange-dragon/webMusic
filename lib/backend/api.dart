// The browser's single door to the server. Everything the desktop app used to
// do locally — reading files, probing the network, running the plugin host —
// now happens behind these endpoints, so the UI code never needs dart:io again.
//
// All requests are same-origin: the Flutter web build is served by the very
// process that answers /api/*, which is also what makes the session cookie and
// the media/image proxies work without any CORS setup.

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:ypm_core/ypm_core.dart' show PlaybackQueueSnapshot;

/// A failure the UI can show as-is. [status] is 0 for network errors.
class ApiException implements Exception {
  ApiException(this.status, this.message, {this.code});
  final int status;
  final String message;
  final String? code;

  bool get unauthorized => status == 401;

  @override
  String toString() => message;
}

class StateDocument {
  const StateDocument(
    this.revision,
    this.present,
    this.value, {
    this.playbackManaged = false,
  });
  final bool playbackManaged;
  final int revision;
  final bool present;
  final Object? value;

  factory StateDocument.fromJson(Map<String, Object?> json) {
    final revision = json['revision'];
    final present = json['present'];
    if (revision is! int || present is! bool) throw ApiException(0, '状态版本不可用');
    return StateDocument(
      revision,
      present,
      json['value'],
      playbackManaged: json['playbackManaged'] == true,
    );
  }
}

/// Signed-in user as reported by /api/me.
class ApiUser {
  const ApiUser({
    required this.id,
    required this.name,
    required this.isAdmin,
    this.displayName = '',
  });

  final int id;
  final String name;
  final bool isAdmin;
  final String displayName;

  String get label => displayName.isEmpty ? name : displayName;

  factory ApiUser.fromJson(Map<String, Object?> j) => ApiUser(
    id: (j['id'] as num?)?.toInt() ?? 0,
    name: '${j['name'] ?? ''}',
    isAdmin: j['isAdmin'] == true,
    displayName: '${j['displayName'] ?? ''}',
  );

  static const anonymous = ApiUser(id: 0, name: '', isAdmin: false);
}

/// Simplified track result from the scrape sources.
class ScrapedTrack {
  ScrapedTrack({
    required this.id,
    required this.title,
    required this.artist,
    this.artistId,
    this.album,
    this.albumId,
    this.year,
    this.trackNumber,
    this.discNumber,
    this.coverUrl,
    this.musicBrainzId,
    this.source = 'musicbrainz',
  });

  /// musicbrainz, netease or qqmusic: where the result came from. [id],
  /// [artistId] and [albumId] are that source's own identifiers.
  final String source;
  final String id;
  final String title;
  final String artist;
  final String? artistId;
  final String? album;
  final String? albumId;
  final int? year;
  final int? trackNumber;
  final int? discNumber;
  final String? coverUrl;
  final String? musicBrainzId;

  factory ScrapedTrack.fromJson(Map<String, dynamic> json) => ScrapedTrack(
    id: json['id'] as String? ?? '',
    title: json['title'] as String? ?? '',
    artist: json['artist'] as String? ?? '',
    artistId: json['artistId'] as String?,
    album: json['album'] as String?,
    albumId: json['albumId'] as String?,
    year: json['year'] as int?,
    trackNumber: json['trackNumber'] as int?,
    discNumber: json['discNumber'] as int?,
    coverUrl: json['coverUrl'] as String?,
    musicBrainzId: json['musicBrainzId'] as String?,
    source: json['source'] as String? ?? 'musicbrainz',
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'artist': artist,
    'artistId': artistId,
    'album': album,
    'albumId': albumId,
    'year': year,
    'trackNumber': trackNumber,
    'discNumber': discNumber,
    'coverUrl': coverUrl,
    'musicBrainzId': musicBrainzId,
    'source': source,
  };
}

/// Simplified album result from the scrape sources.
class ScrapedAlbum {
  ScrapedAlbum({
    required this.id,
    required this.title,
    required this.artist,
    this.artistId,
    this.year,
    this.coverUrl,
    this.musicBrainzId,
    this.trackCount,
    this.source = 'musicbrainz',
  });

  final String source;
  final String id;
  final String title;
  final String artist;
  final String? artistId;
  final int? year;
  final String? coverUrl;
  final String? musicBrainzId;
  final int? trackCount;

  factory ScrapedAlbum.fromJson(Map<String, dynamic> json) => ScrapedAlbum(
    id: json['id'] as String? ?? '',
    title: json['title'] as String? ?? '',
    artist: json['artist'] as String? ?? '',
    artistId: json['artistId'] as String?,
    year: json['year'] as int?,
    coverUrl: json['coverUrl'] as String?,
    musicBrainzId: json['musicBrainzId'] as String?,
    trackCount: json['trackCount'] as int?,
    source: json['source'] as String? ?? 'musicbrainz',
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'artist': artist,
    'artistId': artistId,
    'year': year,
    'coverUrl': coverUrl,
    'musicBrainzId': musicBrainzId,
    'trackCount': trackCount,
    'source': source,
  };
}

/// A host-approved NAS target; never contains a filesystem path.
typedef NasScrapeTarget = ({
  String source,
  String id,
  String revision,
  String title,
  String artist,
});

class Api {
  Api._() : _client = http.Client();
  Api.withClient(this._client);
  static final Api instance = Api._();

  /// Empty = same origin. A reverse proxy under a sub-path sets it at build time.
  String base = '';

  static const _timeout = Duration(seconds: 30);
  final http.Client _client;

  /// Optional native-client credential. Web builds leave this null and use the HttpOnly cookie.
  String? bearerToken;

  /// Session state, refreshed from /api/me. Null until the first probe.
  ApiUser? user;
  int _sessionVersion = 0;
  int get sessionVersion => _sessionVersion;

  bool get signedIn => user != null && user!.id != 0;

  final _authChanges = StreamController<bool>.broadcast(sync: true);

  /// Fires true on sign-in and false when the session ends (401 or sign-out).
  Stream<bool> get authChanges => _authChanges.stream;

  Uri uri(String path, [Map<String, String>? query]) {
    final q = query == null || query.isEmpty
        ? ''
        : '?${Uri(queryParameters: query).query}';
    return Uri.parse('$base$path$q');
  }

  Map<String, String> get _jsonHeaders => {
    'Accept': 'application/json',
    'Content-Type': 'application/json',
    if (bearerToken case final token? when token.isNotEmpty)
      'Authorization': 'Bearer $token',
  };

  Future<http.Response> _send(
    Future<http.Response> Function() run,
    String what,
  ) async {
    final sessionAtStart = _sessionVersion;
    http.Response r;
    try {
      r = await run().timeout(_timeout);
    } on TimeoutException {
      throw ApiException(0, '$what: 请求超时');
    } catch (e) {
      throw ApiException(0, '$what: 无法连接服务端（$e）');
    }
    if (r.statusCode == 401) {
      if (_sessionVersion == sessionAtStart) _clearUser();
      throw ApiException(401, '$what: 未登录或登录已过期');
    }
    return r;
  }

  Never _fail(http.Response r, String what) {
    String msg = '';
    String? code;
    try {
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      if (j is Map) {
        msg = '${j['error'] ?? j['message'] ?? ''}';
        if (j['code'] is String) code = j['code'] as String;
      }
    } catch (_) {}
    throw ApiException(
      r.statusCode,
      msg.isEmpty ? '$what: HTTP ${r.statusCode}' : msg,
      code: code,
    );
  }

  Map<String, Object?> _decode(http.Response r, String what) {
    if (r.statusCode >= 400) _fail(r, what);
    if (r.bodyBytes.isEmpty) return const {};
    final j = jsonDecode(utf8.decode(r.bodyBytes));
    return j is Map<String, Object?> ? j : <String, Object?>{};
  }

  void _clearUser() {
    if (user == null) return;
    user = null;
    _sessionVersion++;
    _authChanges.add(false);
  }

  /// GET returning decoded JSON (never null; an empty object for 204).
  Future<Map<String, Object?>> getJson(
    String path, {
    Map<String, String>? query,
    Map<String, String>? headers,
  }) async {
    final r = await _send(
      () => _client.get(
        uri(path, query),
        headers: {..._jsonHeaders, ...?headers},
      ),
      path,
    );
    return _decode(r, path);
  }

  /// POST returning decoded JSON; throws [ApiException] with the server's message.
  Future<Map<String, Object?>> postJson(String path, [Object? body]) async {
    final r = await _send(
      () => _client.post(
        uri(path),
        headers: _jsonHeaders,
        body: body == null ? null : jsonEncode(body),
      ),
      path,
    );
    return _decode(r, path);
  }

  Future<Map<String, Object?>> _postScoped(
    String path,
    Object? body,
    Map<String, String> headers, {
    Map<String, String>? query,
  }) async {
    final r = await _send(
      () => _client.post(
        uri(path, query),
        headers: {..._jsonHeaders, ...headers},
        body: body == null ? null : jsonEncode(body),
      ),
      path,
    );
    return _decode(r, path);
  }

  Map<String, String> _playbackHeaders({String? instance, int? account}) => {
    'x-ypm-playback-instance': ?instance,
    if (account != null) 'x-ypm-account': '$account',
  };

  // ---------------------------------------------------------------- session

  /// Fetches the current session. Returns null when nobody is signed in.
  Future<ApiUser?> me() async {
    final atStart = _sessionVersion;
    final http.Response r;
    try {
      r = await _send(
        () => _client.get(uri('/api/me'), headers: _jsonHeaders),
        '读取账号',
      );
    } on ApiException catch (e) {
      // A 401 here is the normal "not signed in yet" answer, not a failure.
      if (e.unauthorized) return null;
      rethrow;
    }
    if (_sessionVersion != atStart) return user;
    final j = _decode(r, '读取账号');
    final u = j['user'];
    final parsed = u is Map<String, Object?> ? ApiUser.fromJson(u) : null;
    final changed = parsed?.id != user?.id;
    user = parsed;
    if (changed) {
      _sessionVersion++;
      _authChanges.add(parsed != null);
    }
    return parsed;
  }

  Future<ApiUser> login(String name, String password) async {
    final r = await _send(
      () => _client.post(
        uri('/api/login'),
        headers: _jsonHeaders,
        body: jsonEncode({'name': name, 'password': password}),
      ),
      '登录',
    );
    final j = _decode(r, '登录');
    final u = j['user'];
    if (u is! Map<String, Object?>) _fail(r, '登录');
    final parsed = ApiUser.fromJson(u);
    user = parsed;
    _sessionVersion++;
    _authChanges.add(true);
    return parsed;
  }

  Future<void> logout() async {
    try {
      await _send(() => _client.post(uri('/api/logout')), '退出登录');
    } finally {
      _clearUser();
    }
  }

  Future<void> changePassword(String password) async {
    await _send(
      () => _client.post(
        uri('/api/users/me/password'),
        headers: _jsonHeaders,
        body: jsonEncode({'password': password}),
      ),
      '修改密码',
    );
  }

  Future<ApiUser> createUser(
    String name,
    String password, {
    bool admin = false,
  }) async {
    final r = await _send(
      () => _client.post(
        uri('/api/users'),
        headers: _jsonHeaders,
        body: jsonEncode({
          'name': name,
          'password': password,
          'isAdmin': admin,
        }),
      ),
      '创建用户',
    );
    final j = _decode(r, '创建用户');
    final u = j['user'];
    return u is Map<String, Object?>
        ? ApiUser.fromJson(u)
        : throw ApiException(0, '创建用户: 响应格式错误');
  }

  Future<List<ApiUser>> users() async {
    final r = await _send(
      () => _client.get(uri('/api/users'), headers: _jsonHeaders),
      '读取用户',
    );
    final j = _decode(r, '读取用户');
    final list = j['users'];
    if (list is! List) return const [];
    return [
      for (final e in list)
        if (e is Map<String, Object?>) ApiUser.fromJson(e),
    ];
  }

  // ------------------------------------------------------------ app version

  /// `{version, latest, releasePage, updateAvailable}`; used by the settings page.
  Future<Map<String, Object?>> version() async {
    final r = await _send(() => _client.get(uri('/api/version')), '检查更新');
    return _decode(r, '检查更新');
  }

  // ---------------------------------------------------------------- state KV

  String _statePath(String key) => '/api/state/${Uri.encodeComponent(key)}';

  Future<StateDocument> readStateDocument(int account, String key) async {
    final j = await getJson(
      _statePath(key),
      query: {'versioned': '1'},
      headers: {'x-ypm-account': '$account'},
    );
    return StateDocument.fromJson(j);
  }

  Future<StateDocument> saveStateDocument(
    int account,
    String key,
    int expectedRevision, {
    required String? draft,
    ({String device, String instance})? playback,
  }) async {
    final path = _statePath(key);
    final headers = {
      ..._jsonHeaders,
      'x-ypm-account': '$account',
      'x-ypm-state-revision': '$expectedRevision',
      if (playback != null) ...{
        'x-ypm-playback-device': playback.device,
        'x-ypm-playback-instance': playback.instance,
      },
    };
    final endpoint = uri(path, {'versioned': '1'});
    final r = await _send(
      () => draft == null
          ? _client.delete(endpoint, headers: headers)
          : _client.put(
              endpoint,
              headers: headers,
              body: jsonEncode({'value': jsonDecode(draft)}),
            ),
      path,
    );
    return StateDocument.fromJson(_decode(r, path));
  }

  /// PUT returning decoded JSON, used by versioned stateful APIs.
  Future<Map<String, Object?>> putJson(
    String path,
    Object? body, {
    Map<String, String>? headers,
  }) async {
    final r = await _send(
      () => _client.put(
        uri(path),
        headers: {..._jsonHeaders, ...?headers},
        body: jsonEncode(body),
      ),
      path,
    );
    return _decode(r, path);
  }

  Future<Map<String, Object?>> pluginUiDialog(String id, String session) =>
      getJson(
        '/api/plugins/${Uri.encodeComponent(id)}/ui-dialog',
        query: {'session': session},
      );

  Future<void> answerPluginUiDialog(
    String id,
    String session,
    String requestId,
    bool confirmed, {
    String kind = 'dialog',
    Map<String, Object?>? snapshot,
  }) async {
    await postJson('/api/plugins/${Uri.encodeComponent(id)}/ui-dialog/answer', {
      'session': session,
      'id': requestId,
      'kind': kind,
      if (kind == 'dialog') 'confirmed': confirmed,
      'snapshot': ?snapshot,
    });
  }

  Future<Map<String, Object?>> pluginSignInPrompt(String id) async {
    return getJson('/api/plugins/${Uri.encodeComponent(id)}/sign-in-prompt');
  }

  Future<void> initializePluginLanguage(String language) async {
    await postJson('/api/plugins/language/initialize', {'language': language});
  }

  /// Sets the shared plugin runtime language on the NAS.
  Future<void> setPluginLanguage(String language) async {
    await postJson('/api/plugins/language', {'language': language});
  }

  Future<Map<String, String>> pluginSettings(String id) async {
    final j = await getJson('/api/plugins/${Uri.encodeComponent(id)}/settings');
    final raw = j['settings'];
    if (raw is! Map) return const {};
    return {for (final e in raw.entries) '${e.key}': '${e.value ?? ''}'};
  }

  Future<void> setPluginSetting(String id, String key, String value) async {
    await postJson('/api/plugins/${Uri.encodeComponent(id)}/settings', {
      'key': key,
      'value': value,
    });
  }

  Future<bool> pluginProcessPermission(String id) async {
    final j = await getJson(
      '/api/plugins/${Uri.encodeComponent(id)}/process-permission',
    );
    return j['enabled'] == true;
  }

  Future<void> setPluginProcessPermission(String id, bool enabled) async {
    await postJson(
      '/api/plugins/${Uri.encodeComponent(id)}/process-permission',
      {'enabled': enabled},
    );
  }

  Future<void> uninstallPlugin(String id, String dir) async {
    await postJson('/api/plugins/uninstall', {'id': id, 'dir': dir});
  }

  // --------------------------------------------------------------- library

  /// Server-side scan of the mounted music folders.
  Future<Map<String, Object?>> library() async {
    final r = await _send(() => _client.get(uri('/api/library')), '读取曲库');
    return _decode(r, '读取曲库');
  }

  Future<void> cancelLibraryScan(int id) async {
    final r = await _send(
      () => _client.post(uri('/api/library/scan/cancel', {'id': '$id'})),
      '取消曲库扫描',
    );
    if (r.statusCode >= 400) _fail(r, '取消曲库扫描');
  }

  Future<Map<String, Object?>> libraryScanStatus() async {
    final r = await _send(
      () => _client.get(uri('/api/library/scan')),
      '读取曲库扫描进度',
    );
    return _decode(r, '读取曲库扫描进度');
  }

  Future<Map<String, Object?>> rescanLibrary({bool full = false}) async {
    final r = await _send(
      () => _client.post(
        uri('/api/library/scan', {'async': '1', 'full': full ? '1' : '0'}),
      ),
      '扫描曲库',
    );
    return _decode(r, '扫描曲库');
  }

  /// Changes a NAS-side folder and starts or joins an index task.
  Future<Map<String, Object?>> changeLibraryFolder(
    String path, {
    required bool remove,
  }) async {
    final r = await _send(
      () => _client.post(
        uri('/api/library/folders', {'async': '1'}),
        headers: _jsonHeaders,
        body: jsonEncode({'path': path, 'remove': remove}),
      ),
      remove ? '移除曲库目录' : '添加曲库目录',
    );
    return _decode(r, remove ? '移除曲库目录' : '添加曲库目录');
  }

  // ------------------------------------------------------------ favourites

  /// Every liked song, newest first, as stored on the server.
  Future<List<Map<String, Object?>>> favorites() async {
    final j = await getJson('/api/favorites');
    return [
      for (final t in (j['tracks'] as List? ?? const []))
        if (t is Map) t.cast<String, Object?>(),
    ];
  }

  /// Likes or unlikes one song. [track] is the song JSON, kept so the
  /// favourites list works even before the library has been scanned.
  Future<void> setFavorite(
    String key,
    bool on, {
    Map<String, Object?>? track,
  }) async {
    await postJson('/api/favorites', {'key': key, 'on': on, 'track': ?track});
  }

  /// Which of [keys] are liked (one request for a whole list of hearts).
  Future<Map<String, bool>> favoriteStates(List<String> keys) async {
    if (keys.isEmpty) return const {};
    final j = await postJson('/api/favorites/batch', {'keys': keys});
    final raw = j['liked'];
    return {
      if (raw is Map)
        for (final e in raw.entries) '${e.key}': e.value == true,
    };
  }

  // ----------------------------------------------------------------- cache
  /// Bytes the server's caches hold, the volume they live on, and how big the
  /// music library is. `disk` is null when the OS can't report free space.
  Future<Map<String, Object?>> cacheStats() => getJson('/api/cache/stats');

  /// Empties the server's audio / image / cover caches and returns fresh stats.
  /// [which] is `audio`, `image`, `cover` or `all`.
  Future<Map<String, Object?>> clearCache({String which = 'all'}) =>
      postJson('/api/cache/clear', {'which': which});

  // --------------------------------------------------------- playback session

  Future<List<Map<String, Object?>>> playbackDevices({int? account}) async {
    final j = await getJson(
      '/api/v1/playback/devices',
      headers: _playbackHeaders(account: account),
    );
    final raw = j['devices'];
    return [
      if (raw is List)
        for (final value in raw)
          if (value is Map) value.cast<String, Object?>(),
    ];
  }

  Future<Map<String, Object?>> registerPlaybackDevice({
    required String name,
    required String platform,
    String? registrationKey,
    int? account,
  }) async {
    final j = await _postScoped('/api/v1/playback/devices', {
      'name': name,
      'platform': platform,
      'registrationKey': ?registrationKey,
    }, _playbackHeaders(account: account));
    final device = j['device'];
    return device is Map ? device.cast<String, Object?>() : const {};
  }

  Future<void> revokePlaybackDevice(String id) async {
    final path = '/api/v1/playback/devices/${Uri.encodeComponent(id)}';
    final r = await _send(
      () => _client.delete(uri(path), headers: _jsonHeaders),
      path,
    );
    if (r.statusCode >= 400) _fail(r, path);
  }

  Future<Map<String, Object?>> claimPlaybackDevice(
    String id, {
    bool takeover = false,
    String? instance,
    int? account,
  }) async {
    final j = await _postScoped(
      '/api/v1/playback/devices/${Uri.encodeComponent(id)}/claim',
      {'takeover': takeover},
      _playbackHeaders(instance: instance, account: account),
    );
    final session = j['session'];
    return session is Map ? session.cast<String, Object?>() : const {};
  }

  Future<Map<String, Object?>> heartbeatPlaybackDevice(
    String id, {
    String? instance,
    int? account,
    int? knownRevision,
  }) async {
    final j = await _postScoped(
      '/api/v1/playback/devices/${Uri.encodeComponent(id)}/heartbeat',
      null,
      _playbackHeaders(instance: instance, account: account),
      query: knownRevision == null
          ? null
          : {'authorityVersion': '2', 'knownRevision': '$knownRevision'},
    );
    final session = j['session'];
    return session is Map ? session.cast<String, Object?>() : const {};
  }

  Future<Map<String, Object?>> releasePlaybackDevice(
    String id, {
    String? instance,
    int? account,
  }) async {
    final j = await _postScoped(
      '/api/v1/playback/devices/${Uri.encodeComponent(id)}/release',
      null,
      _playbackHeaders(instance: instance, account: account),
    );
    final session = j['session'];
    return session is Map ? session.cast<String, Object?>() : const {};
  }

  Future<Map<String, Object?>> playbackSession() async {
    final j = await getJson('/api/v1/playback/session');
    final session = j['session'];
    return session is Map ? session.cast<String, Object?>() : const {};
  }

  /// V2 playback mutations are fenced by account, lease instance and revision.
  /// Return the complete envelope: delivery instructions are not UI commands.
  Future<Map<String, Object?>> playbackAuthority(
    String operation, {
    required String deviceId,
    required String instance,
    required int account,
    required int expectedRevision,
    Map<String, Object?> body = const {},
  }) => _postScoped('/api/v1/playback/authority/$operation', {
    ...body,
    'deviceId': deviceId,
    'expectedRevision': expectedRevision,
  }, _playbackHeaders(instance: instance, account: account));

  Future<Map<String, Object?>> updatePlaybackSession({
    required String deviceId,
    required int expectedRevision,
    required PlaybackQueueSnapshot snapshot,
    String? instance,
    int? account,
  }) async {
    final j = await putJson('/api/v1/playback/session', {
      'deviceId': deviceId,
      'expectedRevision': expectedRevision,
      'snapshot': snapshot.toJson(),
      'controlVersion': 1,
      'controlCapabilities': 'volume,repeat',
      'controlAdjacent': 1,
    }, headers: _playbackHeaders(instance: instance, account: account));
    final session = j['session'];
    return session is Map ? session.cast<String, Object?>() : const {};
  }

  Future<Map<String, Object?>> enqueuePlaybackCommand(
    String command, {
    Map<String, Object?> payload = const {},
  }) async {
    final j = await postJson('/api/v1/playback/commands', {
      'command': command,
      'payload': payload,
    });
    final value = j['command'];
    return value is Map ? value.cast<String, Object?>() : const {};
  }

  static final _controlClock = Stopwatch()..start();
  static int get controlTick => _controlClock.elapsedMilliseconds;

  Future<List<Map<String, Object?>>> pollPlaybackCommands(
    String deviceId, {
    int limit = 20,
    bool authority = false,
    String? instance,
    int? account,
  }) async {
    final before = controlTick;
    final j = await getJson(
      '/api/v1/playback/devices/${Uri.encodeComponent(deviceId)}/commands',
      query: {
        'limit': '$limit',
        if (authority) 'authorityVersion': '2',
        'controlVersion': '1',
        'controlCapabilities': 'volume,repeat',
        'controlAdjacent': '1',
      },
      headers: _playbackHeaders(instance: instance, account: account),
    );
    final raw = j['commands'], issued = j['serverTimeMs'];
    return [
      if (raw is List)
        for (final value in raw)
          if (value is Map)
            {
              ...value.cast<String, Object?>(),
              '_controlDeadlineTick': issued is int && value['expiresAt'] is int
                  ? before +
                        ((value['expiresAt'] as int) - issued)
                            .clamp(0, 10000)
                            .toInt()
                  : null,
            },
    ];
  }

  Future<void> completePlaybackCommand(
    String deviceId,
    String commandId, {
    Map<String, Object?> result = const {},
    String? instance,
    int? account,
  }) async {
    await _postScoped(
      '/api/v1/playback/devices/${Uri.encodeComponent(deviceId)}/commands/'
      '${Uri.encodeComponent(commandId)}/complete',
      {'result': result},
      _playbackHeaders(instance: instance, account: account),
    );
  }

  // ----------------------------------------------------------------- media

  /// Cover proxy URL. [size] asks for a thumbnail so lists don't pull 3000px art.
  String imageUrl(String source, {int size = 0}) {
    if (source.isEmpty) return '';
    // Older proxies may have cached a non-image with immutable headers.
    // Version the browser URL without dropping valid server-side cache files.
    final q = <String, String>{'u': source, 'v': '2'};
    if (size > 0) q['w'] = '$size';
    return uri('/api/img', q).toString();
  }

  /// Cover art extracted from a local file (or its folder) by the server.
  String localCoverUrl(String path) =>
      uri('/api/library/cover', {'p': path}).toString();

  /// Manually triggers online cover lookup for a specific album.
  /// Returns the local cover file path if found and cached, null otherwise.
  Future<String?> fetchAlbumCover(String albumId) async {
    final res = await _client.post(
      uri('/api/library/cover/fetch', {'albumId': albumId}),
      headers: _jsonHeaders,
    );
    if (res.statusCode != 200) return null;
    final data = jsonDecode(res.body);
    return data['coverPath'] as String?;
  }

  /// Manually sets a cover for an album from a local file path.
  /// Returns true on success.
  Future<bool> setAlbumCover(String albumId, String coverPath) async {
    final res = await _client.post(
      uri('/api/library/cover/set', {
        'albumId': albumId,
        'coverPath': coverPath,
      }),
      headers: _jsonHeaders,
    );
    if (res.statusCode != 200) return false;
    final data = jsonDecode(res.body);
    return data['ok'] as bool? ?? false;
  }

  /// Searches MusicBrainz for tracks matching the given artist and title.
  Future<List<ScrapedTrack>> searchMusicBrainzTrack(
    String artist,
    String title,
  ) async {
    final res = await _client.post(
      uri('/api/library/scrape/search-track', {
        'artist': artist,
        'title': title,
      }),
      headers: _jsonHeaders,
    );
    if (res.statusCode != 200) return [];
    final data = jsonDecode(res.body);
    final results = data['results'] as List<dynamic>?;
    if (results == null) return [];
    return results
        .map((r) => ScrapedTrack.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  /// Identifies the audio file by its fingerprint (AcoustID). Throws with the
  /// server's reason when the feature is not set up.
  Future<List<ScrapedTrack>> identifyByFingerprint(String filePath) async {
    final res = await _client.post(
      uri('/api/library/scrape/fingerprint'),
      headers: _jsonHeaders,
      body: jsonEncode({'filePath': filePath}),
    );
    if (res.statusCode != 200) {
      var message = '指纹识别失败';
      try {
        message = (jsonDecode(res.body) as Map)['error'] as String? ?? message;
      } catch (_) {}
      throw Exception(message);
    }
    final data = jsonDecode(res.body);
    final results = data['results'] as List<dynamic>? ?? const [];
    return [
      for (final r in results) ScrapedTrack.fromJson(r as Map<String, dynamic>),
    ];
  }

  /// Searches MusicBrainz for albums matching the given artist and album title.
  Future<List<ScrapedAlbum>> searchMusicBrainzAlbum(
    String artist,
    String album,
  ) async {
    final res = await _client.post(
      uri('/api/library/scrape/search-album', {
        'artist': artist,
        'album': album,
      }),
      headers: _jsonHeaders,
    );
    if (res.statusCode != 200) return [];
    final data = jsonDecode(res.body);
    final results = data['results'] as List<dynamic>?;
    if (results == null) return [];
    return results
        .map((r) => ScrapedAlbum.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  Future<NasScrapeTarget?> nasScrapeTarget(
    String source,
    String kind,
    String id,
  ) async {
    final session = _sessionVersion;
    try {
      final res = await _client
          .get(
            uri('/api/library/scrape/nas-target', {
              'source': source,
              'kind': kind,
              'id': id,
            }),
            headers: _jsonHeaders,
          )
          .timeout(const Duration(seconds: 2));
      if (session != _sessionVersion || res.statusCode != 200) return null;
      final data = jsonDecode(res.body);
      if (data is! Map ||
          data['revision'] is! String ||
          data['title'] is! String ||
          data['artist'] is! String) {
        return null;
      }
      return (
        source: source,
        id: id,
        revision: data['revision'] as String,
        title: data['title'] as String,
        artist: data['artist'] as String,
      );
    } catch (_) {
      return null;
    }
  }

  static Map<String, String> _nasScrapeRef(NasScrapeTarget target) => {
    'source': target.source,
    'id': target.id,
    'revision': target.revision,
  };

  /// Applies scraped track metadata to a local file.
  Future<bool> applyScrapedTrack(
    String filePath,
    ScrapedTrack metadata, {
    bool asSingle = false,
    NasScrapeTarget? nasTarget,
  }) async {
    final res = await _client.post(
      uri('/api/library/scrape/apply-track'),
      headers: _jsonHeaders,
      body: jsonEncode({
        if (nasTarget == null)
          'filePath': filePath
        else
          'nasTarget': _nasScrapeRef(nasTarget),
        'metadata': metadata.toJson(),
        'asSingle': asSingle,
      }),
    );
    if (res.statusCode != 200) return false;
    final data = jsonDecode(res.body);
    return data['ok'] as bool? ?? false;
  }

  /// Turns every song of the album into a single (an album that is really a
  /// dump of unrelated songs). Returns how many songs were taken out.
  Future<int> splitAlbum(String albumId) async {
    final r = await _send(
      () => _client.post(
        uri('/api/library/scrape/detach'),
        headers: _jsonHeaders,
        body: jsonEncode({'albumId': albumId}),
      ),
      '拆分专辑',
    );
    return (_decode(r, '拆分专辑')['count'] as num?)?.toInt() ?? 0;
  }

  /// Takes the songs at [filePaths] out of their albums.
  Future<int> splitFromAlbum(List<String> filePaths) async {
    final r = await _send(
      () => _client.post(
        uri('/api/library/scrape/detach'),
        headers: _jsonHeaders,
        body: jsonEncode({'filePaths': filePaths}),
      ),
      '移出专辑',
    );
    return (_decode(r, '移出专辑')['count'] as num?)?.toInt() ?? 0;
  }

  /// What can be installed: the official plugins and the community plugins
  /// published on GitHub. [refresh] asks the server for a fresh list.
  Future<PluginStore> pluginStore({bool refresh = false}) async {
    final r = await _send(
      () => _client.get(
        uri('/api/plugins/store', refresh ? {'refresh': '1'} : null),
      ),
      '读取插件商店',
    );
    return PluginStore.fromJson(_decode(r, '读取插件商店'));
  }

  /// Starts a background scrape over the whole library (admin): `albums` or
  /// `lyrics`. Throws when one is already running.
  Future<Map<String, Object?>> startAutoScrape(String kind) async {
    final r = await _send(
      () => _client.post(
        uri('/api/library/scrape/auto'),
        headers: _jsonHeaders,
        body: jsonEncode({'kind': kind}),
      ),
      '开始自动刮削',
    );
    return _decode(r, '开始自动刮削');
  }

  Future<Map<String, Object?>> autoScrapeStatus() async {
    final r = await _send(
      () => _client.get(uri('/api/library/scrape/auto')),
      '读取自动刮削进度',
    );
    return _decode(r, '读取自动刮削进度');
  }

  Future<void> cancelAutoScrape() async {
    await _send(
      () => _client.post(uri('/api/library/scrape/auto/cancel')),
      '停止自动刮削',
    );
  }

  /// Applies scraped album metadata to all tracks in the album.
  Future<int> applyScrapedAlbum(
    String albumId,
    ScrapedAlbum metadata, {
    NasScrapeTarget? nasTarget,
  }) async {
    final res = await _client.post(
      uri('/api/library/scrape/apply-album'),
      headers: _jsonHeaders,
      body: jsonEncode({
        if (nasTarget == null)
          'albumId': albumId
        else
          'nasTarget': _nasScrapeRef(nasTarget),
        'metadata': metadata.toJson(),
      }),
    );
    if (res.statusCode != 200) return 0;
    final data = jsonDecode(res.body);
    return data['updated'] as int? ?? 0;
  }

  /// Local library track by id, or a plugin track by source+id. The server
  /// resolves the real URL and attaches the headers the browser cannot send.
  String streamUrl(String source, String id, {String quality = ''}) {
    final q = <String, String>{};
    if (quality.isNotEmpty) q['q'] = quality;
    return uri(
      '/api/stream/${Uri.encodeComponent(source)}/${Uri.encodeComponent(id)}',
      q,
    ).toString();
  }
}

/// A plugin offered by the store.
class StorePlugin {
  const StorePlugin({
    required this.repo,
    required this.link,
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

  factory StorePlugin.fromJson(Map<String, dynamic> j) => StorePlugin(
    repo: '${j['repo'] ?? ''}',
    link: '${j['link'] ?? ''}',
    id: '${j['id'] ?? ''}',
    name: '${j['name'] ?? ''}',
    description: '${j['description'] ?? ''}',
    author: '${j['author'] ?? ''}',
    version: '${j['version'] ?? ''}',
    minAppVersion: '${j['minAppVersion'] ?? ''}',
    compatible: j['compatible'] != false,
    official: j['official'] == true,
    stars: (j['stars'] as num?)?.toInt() ?? 0,
    updatedAt: '${j['updatedAt'] ?? ''}',
    iconUrl: '${j['iconUrl'] ?? ''}',
  );

  /// `owner/name` on GitHub.
  final String repo;

  /// Install link (the repository address).
  final String link;

  /// The id in the plugin's own manifest, which an installed plugin is matched by.
  final String id;
  final String name, description, author, version, minAppVersion, updatedAt;
  final String iconUrl;

  /// The running app is new enough for this plugin.
  final bool compatible;
  final bool official;
  final int stars;
}

class PluginStore {
  const PluginStore({required this.plugins, this.error = ''});

  factory PluginStore.fromJson(Map<String, dynamic> j) => PluginStore(
    plugins: [
      for (final p in (j['plugins'] as List? ?? const []))
        if (p is Map<String, dynamic>) StorePlugin.fromJson(p),
    ],
    error: '${j['error'] ?? ''}',
  );

  final List<StorePlugin> plugins;

  /// Why the community part of the list may be missing; empty when complete.
  final String error;
}
