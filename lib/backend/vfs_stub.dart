// File-backed VFS for non-web targets and Flutter VM tests.
import 'dart:io';

import 'package:path/path.dart' as p;

/// Temporary root for VM tests. The browser uses a virtual /ypm root backed by
/// localStorage; VM tests need real files for fixtures and restart scenarios.
final String supportRoot =
    Directory.systemTemp.createTempSync('ypm_test_').path;

/// Text of the document at [path], or '' when it doesn't exist yet.
String readDoc(String path) {
  final file = _file(path);
  return file.existsSync() ? file.readAsStringSync() : '';
}

void writeDoc(String path, String text) {
  final file = _file(path);
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(text);
}

bool hasDoc(String path) => _file(path).existsSync();

void deleteDoc(String path) {
  final file = _file(path);
  if (file.existsSync()) file.deleteSync();
}

File _file(String path) {
  final normalized = p.normalize(p.absolute(path));
  if (normalized != supportRoot && !p.isWithin(supportRoot, normalized)) {
    throw ArgumentError.value(path, 'path', 'Outside support directory');
  }
  return File(normalized);
}
