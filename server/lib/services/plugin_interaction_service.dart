import '../plugin/plugin_source.dart';

class _SignInPromptSession {
  _SignInPromptSession(this.userId);

  final int userId;
  int revision = 0;
  Map<String, Object?>? prompt;
}

/// Coordinates requests that need an authenticated browser UI.
///
/// This service has no Shelf dependency: HTTP routes and future native-client
/// transports can expose the same interaction contract independently.
class PluginInteractionService {
  final Map<String, _SignInPromptSession> _signInSessions = {};

  String _key(String pluginId, int userId) => '$pluginId::$userId';

  bool beginSignIn(String pluginId, int userId) {
    final key = _key(pluginId, userId);
    if (_signInSessions.containsKey(key)) return false;
    _signInSessions[key] = _SignInPromptSession(userId);
    return true;
  }

  void publishSignInPrompt(
    String pluginId,
    int userId,
    Map<String, Object?> args,
  ) {
    final session = _signInSessions[_key(pluginId, userId)];
    if (session == null) return;
    session.prompt = {
      'qr': args['qr']?.toString() ?? '',
      'text': args['text']?.toString() ?? '',
    };
    session.revision++;
  }

  Map<String, Object?> signInPrompt(String pluginId, int userId) {
    final session = _signInSessions[_key(pluginId, userId)];
    if (session == null || session.userId != userId) {
      return {'revision': 0, 'prompt': null};
    }
    return {
      'revision': session.revision,
      'prompt': session.prompt,
    };
  }

  void endSignIn(String pluginId, int userId) {
    _signInSessions.remove(_key(pluginId, userId));
  }

  void closePlugin(String pluginId) {
    final prefix = '$pluginId::';
    _signInSessions.removeWhere((key, _) => key.startsWith(prefix));
  }

  Map<String, Object?> pollUiRequests(
    PluginSource source,
    int userId,
    String session,
  ) => {
    'dialog': source.pollUiDialog(userId.toString(), session),
    'playerRequest': source.pollPlayerRequest(userId.toString(), session),
  };

  bool answerUiRequest({
    required PluginSource source,
    required int userId,
    required String session,
    required String id,
    required String kind,
    Object? snapshot,
    bool confirmed = false,
  }) {
    if (kind == 'player') {
      return source.completePlayerRequest(
        userId.toString(), session, id, snapshot,
      );
    }
    if (kind == 'dialog') {
      return source.completeUiDialog(
        userId.toString(), session, id, confirmed,
      );
    }
    return false;
  }
}
