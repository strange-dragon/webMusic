// Small helpers for dealing with the outside world.
//
// The desktop build shelled out to `open`/`explorer`/`xdg-open` and read
// environment variables for the home directory. The browser has neither, so
// opening a link is a window.open and "local folders" are a server concept.

import 'package:web/web.dart' as web;

/// The desktop app used this to guess where music might live. The browser has
/// no filesystem, so it stays empty; the server owns all library paths.
String get homeDir => '';

/// Opens a folder, file or http(s) URL. Native file targets are impossible in a
/// browser, so only http(s) and mailto actually go anywhere.
void openExternal(String target) {
  final t = target.trim();
  if (t.isEmpty) return;
  final u = Uri.tryParse(t);
  final safe = u != null && (u.isScheme('http') || u.isScheme('https') || u.isScheme('mailto'));
  if (!safe) return;
  web.window.open(t, '_blank', 'noopener,noreferrer');
}
