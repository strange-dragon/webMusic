// Non-web implementation of Media Session integration.
import 'package:flutter/foundation.dart';

import 'state.dart';

class MediaSession {
  MediaSession(this.app);

  final AppState app;

  static bool get supportsMediaKeys => false;

  void attach() {}

  void detach() {}
}

@visibleForTesting
void debugMediaSession(String message) => debugPrint(message);
