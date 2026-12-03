// File-backed VFS for native targets and Flutter VM tests.
import 'dart:io';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'store.dart';

/// Temporary root for VM tests; mobile initializes this to its application
/// support directory before the app constructs AppState.
String supportRoot = Directory.systemTemp.createTempSync('ypm_test_').path;

bool get _serverBackedDocuments =>
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS;

Future<void> initializeVfs() async {
  if (defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS) {
    supportRoot = (await getApplicationSupportDirectory()).path;
  }
}

String _documentKey(String path) {
  final rel = p.isWithin(supportRoot, path)
      ? p.relative(path, from: supportRoot)
      : path;
  return 'doc:$rel';
}

/// Text of the document at [path], or '' when it doesn't exist yet.
String readDoc(String path) {
  if (_serverBackedDocuments) {
    return Store.instance.read(_documentKey(path)) ?? '';
  }
  final file = _file(path);
  return file.existsSync() ? file.readAsStringSync() : '';
}

void writeDoc(String path, String text) {
  if (_serverBackedDocuments) {
    Store.instance.write(_documentKey(path), text);
    return;
  }
  final file = _file(path);
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(text);
}

bool hasDoc(String path) {
  if (_serverBackedDocuments) {
    return Store.instance.read(_documentKey(path)) != null;
  }
  return _file(path).existsSync();
}

void deleteDoc(String path) {
  if (_serverBackedDocuments) {
    Store.instance.remove(_documentKey(path));
    return;
  }
  final file = _file(path);
  if (file.existsSync()) file.deleteSync();
}

/// Local-only documents never enter the server's per-user state.
String readLocalDoc(String path) {
  final file = _file(path);
  return file.existsSync() ? file.readAsStringSync() : '';
}

void writeLocalDoc(String path, String text) {
  final file = _file(path);
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(text);
}

void deleteLocalDoc(String path) {
  final file = _file(path);
  if (file.existsSync()) file.deleteSync();
}

File _file(String path) => File(p.normalize(p.absolute(path)));
