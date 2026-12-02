// Which OS the *browser* is running on, and the few disk helpers the UI still
// needs — none of which is allowed to touch dart:io.
//
// The app is a web client now: the server owns the filesystem. What's left here
// is (a) picking the right shortcut labels (⌘ on a Mac browser, Ctrl elsewhere)
// and (b) a small synchronous key/value store, because a handful of call sites
// read their JSON synchronously and localStorage happens to be synchronous too.

import 'package:flutter/foundation.dart';

bool get isMac => defaultTargetPlatform == TargetPlatform.macOS;
bool get isWindows => defaultTargetPlatform == TargetPlatform.windows;
bool get isLinux => defaultTargetPlatform == TargetPlatform.linux;
