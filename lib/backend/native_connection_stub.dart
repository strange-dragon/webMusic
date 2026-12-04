// Web builds use the browser cookie session. Native connection setup is
// compiled out and never reads or writes a Bearer credential.
import 'api.dart';

class NativeConnection {
  NativeConnection._();
  static final instance = NativeConnection._();

  String serverUrl = '';
  bool get configured => false;

  Future<void> restore() async {}

  Future<ApiUser> connect({
    required String serverUrl,
    required String apiToken,
  }) async => throw UnsupportedError('原生连接配置仅适用于 Android / iOS');

  Future<void> clear() async {}
}
