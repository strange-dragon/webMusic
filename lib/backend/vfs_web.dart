// The app's "data directory", reimagined for the browser.
//
// The desktop build kept prefs.json, player.json, search_history.json and a
// couple of caches under the support directory and read them synchronously at
// startup. None of those files exist in a browser — but localStorage is
// synchronous too, and it is already scoped per signed-in user and mirrored to
// the server's per-user state, so it is a drop-in replacement for exactly this
// kind of small document.

import 'package:path/path.dart' as p;

import 'store.dart';

/// Logical root. Call sites still say `p.join(supportDir(), 'prefs.json')`;
/// only the meaning of the prefix changed, so the names stay unique.
const String supportRoot = '/ypm';

Future<void> initializeVfs() async {}

/// Text of the document at [path], or '' when it doesn't exist yet.
String readDoc(String path) => Store.instance.read(_key(path)) ?? '';

void writeDoc(String path, String text) => Store.instance.write(_key(path), text);

bool hasDoc(String path) => Store.instance.read(_key(path)) != null;

void deleteDoc(String path) => Store.instance.remove(_key(path));

String _key(String path) {
  final rel = p.isWithin(supportRoot, path)
      ? p.relative(path, from: supportRoot)
      : path;
  return 'doc:$rel';
}

/// Local-only documents use browser localStorage and are not mirrored.
String readLocalDoc(String path) => Store.instance.readLocal(_key(path)) ?? '';

void writeLocalDoc(String path, String text) =>
    Store.instance.writeLocal(_key(path), text);

void deleteLocalDoc(String path) => Store.instance.removeLocal(_key(path));
