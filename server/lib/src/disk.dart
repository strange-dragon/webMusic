// Free space of the filesystem a directory lives on.
//
// The storage panel used to show a fixed "cache limit" that the server enforced
// itself. On a NAS the number that actually matters is the volume (or quota)
// the data directory was given, so it's read from the OS instead: `df -Pk` is
// the one call that works the same on Linux containers and on macOS, where the
// server is also run during development. No shell is involved — the path is
// passed as an argument, so spaces and quotes are safe.

import 'dart:io';

/// Bytes on the volume holding [path]: [total], [free] and, derived, [used].
typedef DiskSpace = ({int total, int free});

/// How long a reading is reused. `df` costs a few milliseconds and a process
/// spawn; the settings page is opened far more often than a disk changes size.
const _ttl = Duration(minutes: 5);

final _cache = <String, ({DateTime at, DiskSpace? value})>{};

/// Total and available bytes of the volume [path] is on, or null when the OS
/// can't tell us (no `df`, unreadable path, unexpected output). Callers show the
/// cache numbers alone in that case instead of inventing a capacity.
Future<DiskSpace?> diskSpace(String path) async {
  final hit = _cache[path];
  if (hit != null && DateTime.now().difference(hit.at) < _ttl) {
    return hit.value;
  }
  final value = await _read(path);
  _cache[path] = (at: DateTime.now(), value: value);
  return value;
}

/// Drops the cached reading; called after the cache is cleared so the panel
/// doesn't keep showing the pre-clear numbers for five minutes.
void forgetDiskSpace() => _cache.clear();

Future<DiskSpace?> _read(String path) async {
  try {
    final r = await Process.run('df', ['-Pk', path]);
    if (r.exitCode != 0) return null;
    return parseDf('${r.stdout}');
  } on ProcessException {
    // Minimal images may not ship coreutils.
    return null;
  }
}

/// Parses `df -Pk` output (1024-byte blocks). Split out so it can be tested
/// without a real volume.
DiskSpace? parseDf(String out) {
  final lines = [
    for (final l in out.split('\n'))
      if (l.trim().isNotEmpty) l,
  ];
  if (lines.length < 2) return null;
  // The last line is the volume itself; a long device name can wrap onto the
  // line above, which would make the block columns shift. Requiring three
  // trailing integers keeps the wrapped case from being misread.
  final cols = lines.last.trim().split(RegExp(r'\s+'));
  if (cols.length < 4) return null;
  final total = int.tryParse(cols[1]);
  final free = int.tryParse(cols[3]);
  if (total == null || free == null) return null;
  return (total: total * 1024, free: free * 1024);
}
