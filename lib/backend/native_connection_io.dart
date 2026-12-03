import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'api.dart';

/// Native NAS endpoint and API token stored in Android Keystore / iOS Keychain.
class NativeConnection {
  NativeConnection._();

  static final instance = NativeConnection._();
  static const _serverKey = 'native.server_url';
  static const _tokenKey = 'native.api_token';

  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  String serverUrl = '';
  String? _apiToken;

  bool get configured => serverUrl.isNotEmpty && (_apiToken?.isNotEmpty ?? false);

  Future<void> restore() async {
    final savedServer = await _storage.read(key: _serverKey) ?? '';
    final savedToken = await _storage.read(key: _tokenKey) ?? '';
    if (savedServer.isEmpty || savedToken.isEmpty) {
      serverUrl = savedServer;
      _apiToken = null;
      Api.instance.base = '';
      Api.instance.bearerToken = null;
      return;
    }
    serverUrl = normalizeServerUrl(savedServer);
    _apiToken = savedToken;
    Api.instance.base = serverUrl;
    Api.instance.bearerToken = savedToken;
  }

  Future<ApiUser> connect({
    required String serverUrl,
    required String apiToken,
  }) async {
    final normalizedServer = normalizeServerUrl(serverUrl);
    final token = apiToken.trim();
    if (token.isEmpty) throw const FormatException('请输入 API Token');

    final previousServer = Api.instance.base;
    final previousToken = Api.instance.bearerToken;
    Api.instance.base = normalizedServer;
    Api.instance.bearerToken = token;
    try {
      final user = await Api.instance.me();
      if (user == null) {
        throw ApiException(401, 'API Token 无效、已过期或已撤销');
      }
      await _storage.write(key: _serverKey, value: normalizedServer);
      await _storage.write(key: _tokenKey, value: token);
      this.serverUrl = normalizedServer;
      _apiToken = token;
      return user;
    } catch (_) {
      Api.instance.base = previousServer;
      Api.instance.bearerToken = previousToken;
      Api.instance.user = null;
      rethrow;
    }
  }

  Future<void> clear() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _serverKey);
    serverUrl = '';
    _apiToken = null;
    Api.instance.base = '';
    Api.instance.bearerToken = null;
    Api.instance.user = null;
  }

  static String normalizeServerUrl(String value) {
    var normalized = value.trim();
    while (normalized.endsWith('/')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    final uri = Uri.tryParse(normalized);
    if (uri == null ||
        !uri.hasAuthority ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const FormatException(
        '请输入有效的 NAS 地址，例如 https://music.example.com',
      );
    }
    return normalized;
  }
}
