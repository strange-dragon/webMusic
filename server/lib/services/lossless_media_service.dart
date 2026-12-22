import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

part 'lossless_codec.dart';

class LosslessMediaError implements Exception {
  const LosslessMediaError(this.code, this.status);
  final String code;
  final int status;
  @override
  String toString() => code;
}

const _badQuality = LosslessMediaError('lossless_profile_unavailable', 415);
const _badInput = LosslessMediaError('lossless_input_unsupported', 415);
const _tooLarge = LosslessMediaError('lossless_limit', 413);
const _changed = LosslessMediaError('lossless_source_changed', 409);
const _busy = LosslessMediaError('lossless_busy', 503);
const _timeout = LosslessMediaError('lossless_timeout', 504);
const _toolsMissing = LosslessMediaError('lossless_tools_unavailable', 503);

class LosslessAsset {
  LosslessAsset._(
    this.file,
    this.contentType,
    this.handle,
    this.length,
    this.modified,
    this.etag,
    this._unpin,
  ) {
    _touch();
  }
  final File file;
  final String contentType;
  final RandomAccessFile handle;
  final int length;
  final DateTime modified;
  final String etag;
  void Function()? _unpin;
  Timer? _idle;
  void _touch() {
    _idle?.cancel();
    _idle = Timer(const Duration(minutes: 2), () {
      unawaited(release());
    });
  }

  Future<void> release() async {
    final callback = _unpin;
    if (callback == null) return;
    _unpin = null;
    _idle?.cancel();
    try {
      await handle.close();
    } on FileSystemException {
      /* Already closed. */
    } finally {
      callback();
    }
  }

  Stream<List<int>> read(int start, int end) async* {
    try {
      await handle.setPosition(start);
      var remaining = end - start;
      while (remaining > 0) {
        _touch();
        final bytes = await handle.read(min(65536, remaining));
        if (bytes.isEmpty)
          throw const FileSystemException('Media representation unavailable');
        remaining -= bytes.length;
        yield bytes;
      }
    } finally {
      await release();
    }
  }
}

typedef LosslessStage = Future<File> Function(
  Directory workDir,
  int inputLimit,
  DateTime deadline,
);
typedef _Cached = ({File file, String type});

/// One bounded on-demand worker per server, and no process on direct play.
/// Each account and source revision has its own finalized representation.
/// Only an authorized resolver supplies [LosslessStage], never a client path.
class LosslessMediaService {
  LosslessMediaService({
    required this.cacheDirectory,
    String? ffmpegPath,
    String? ffprobePath,
    this.maxInputBytes = 256 << 20,
    this.maxOutputBytes = 512 << 20,
    this.cacheBytes = 1024 << 20,
    this.jobTimeout = const Duration(seconds: 90),
  }) : ffmpeg =
           ffmpegPath ??
           Platform.environment['YPM_FFMPEG_PATH'] ??
           '/app/bin/ffmpeg',
       ffprobe =
           ffprobePath ??
           Platform.environment['YPM_FFPROBE_PATH'] ??
           '/app/bin/ffprobe';

  final Directory cacheDirectory;
  final String ffmpeg, ffprobe;
  final int maxInputBytes, maxOutputBytes, cacheBytes;
  final Duration jobTimeout;
  static const _ttl = Duration(hours: 24);
  Future<T> _within<T>(Future<T> work, DateTime deadline) => work.timeout(
    deadline.difference(DateTime.now()),
    onTimeout: () => throw _timeout,
  );
  Future<void>? _initializing;
  final _pins = <String, int>{};
  String? _runningKey;
  Future<_Cached>? _running;
  int _waiters = 0;

  static const supportedProfiles = {
    'flac',
    'pcm16',
    'pcm24',
    'pcm32',
    'float32',
    'float64',
  };
  static Set<String> parseProfiles(String? raw) {
    if (raw == null || raw.isEmpty || raw.length > 64) throw _badQuality;
    final list = raw.split(',');
    if (list.length > supportedProfiles.length ||
        list.toSet().length != list.length ||
        !supportedProfiles.containsAll(list))
      throw _badQuality;
    return list.toSet();
  }

  Future<void> _init() async {
    final parent = cacheDirectory.parent;
    await parent.create(recursive: true);
    final kind = await FileSystemEntity.type(
      cacheDirectory.path,
      followLinks: false,
    );
    if (kind == FileSystemEntityType.notFound) {
      // mkdtemp creates mode 0700 regardless of a permissive process umask.
      final created = await parent.createTemp('.webmusic-cache-init-');
      try {
        await created.rename(cacheDirectory.path);
      } finally {
        if (await created.exists()) await created.delete();
      }
    }
    if (await FileSystemEntity.type(cacheDirectory.path, followLinks: false) !=
            FileSystemEntityType.directory ||
        ((await cacheDirectory.stat()).mode & 63) != 0) {
      throw const LosslessMediaError('lossless_cache_not_private', 503);
    }
    // Single-server data directory. Never follow symlinks or touch unrelated files.
    await for (final item in cacheDirectory.list(followLinks: false)) {
      if (item is Directory &&
          RegExp(r'^\.work-[A-Za-z0-9_-]+$').hasMatch(p.basename(item.path))) {
        await item.delete(recursive: true);
      }
    }
  }

  Future<_Cached?> _hit(String key) async {
    for (final ext in ['flac', 'wav']) {
      final f = File(p.join(cacheDirectory.path, '$key.$ext'));
      if (await FileSystemEntity.type(f.path, followLinks: false) !=
          FileSystemEntityType.file)
        continue;
      final stat = await f.stat();
      if (DateTime.now().difference(stat.modified) > _ttl) continue;
      if (stat.size > 0 && stat.size <= maxOutputBytes)
        return (file: f, type: ext == 'flac' ? 'audio/flac' : 'audio/wav');
    }
    return null;
  }

  Future<void> _reserve() async {
    // Reserve both the staged input and the largest permitted output *before*
    // starting a decoder. The cache never evicts an active response.
    final need = maxInputBytes + maxOutputBytes;
    if (need > cacheBytes) throw _tooLarge;
    final files = <({File file, int size, DateTime time})>[];
    var used = 0;
    await for (final f in cacheDirectory.list(followLinks: false)) {
      if (f is! File ||
          !RegExp(r'^[a-f0-9]{64}\.(flac|wav)$').hasMatch(p.basename(f.path)))
        continue;
      final st = await f.stat();
      used += st.size;
      files.add((file: f, size: st.size, time: st.modified));
    }
    files.sort((a, b) => a.time.compareTo(b.time));
    var count = files.length;
    for (final r in files) {
      if (count < 128 &&
          used + need <= cacheBytes &&
          DateTime.now().difference(r.time) <= _ttl)
        break;
      if ((_pins[r.file.path] ?? 0) > 0) continue;
      await r.file.delete();
      used -= r.size;
      count--;
    }
    if (count >= 128 || used + need > cacheBytes) throw _busy;
  }

  Future<LosslessAsset> prepare({
    required int userId,
    required String source,
    required String trackId,
    required String quality,
    required String sourceIdentity,
    required Set<String> profiles,
    required LosslessStage stage,
    required Future<bool> Function() authorized,
    bool cachedOnly = false,
  }) async {
    final deadline = DateTime.now().add(jobTimeout);
    if (profiles.isEmpty || !supportedProfiles.containsAll(profiles))
      throw _badQuality;
    if (!await _within(authorized(), deadline)) throw _changed;
    if (!p.isAbsolute(ffmpeg) || !p.isAbsolute(ffprobe)) throw _toolsMissing;
    await (_initializing ??= _init().catchError((Object e) {
      _initializing = null;
      throw e;
    }));
    final sorted = profiles.toList()..sort();
    final key = sha256
        .convert(
          utf8.encode(
            jsonEncode([
              1,
              userId,
              source,
              trackId,
              quality,
              sourceIdentity,
              sorted,
            ]),
          ),
        )
        .toString();
    var entry = await _hit(key);
    if (entry == null) {
      // A browser probing metadata must not start a decoder or reserve its worker.
      if (cachedOnly)
        throw const LosslessMediaError('lossless_not_prepared', 409);
      if (_runningKey != null && _runningKey != key || _waiters >= 24)
        throw _busy;
      _runningKey = key;
      _waiters++;
      final future = _running ??= _create(
        key,
        profiles,
        stage,
        authorized,
        deadline,
      );
      try {
        entry = await future;
      } finally {
        _waiters--;
        if (_waiters == 0) {
          _running = null;
          _runningKey = null;
        }
      }
    }
    final path = entry.file.path;
    if (_pins.values.fold<int>(0, (a, b) => a + b) >= 64) throw _busy;
    _pins[path] = (_pins[path] ?? 0) + 1;
    void unpin() {
      final n = (_pins[path] ?? 1) - 1;
      if (n == 0) {
        _pins.remove(path);
      } else {
        _pins[path] = n;
      }
    }

    RandomAccessFile? handle;
    try {
      if (!await _within(authorized(), deadline)) throw _changed;
      handle = await entry.file.open();
      final length = await handle.length(),
          modified = await entry.file.lastModified();
      // Open the immutable file before returning a response; an unlink/clear
      // after headers are sent cannot splice in another user's representation.
      return LosslessAsset._(
        entry.file,
        entry.type,
        handle,
        length,
        modified,
        '"lossless-$key"',
        unpin,
      );
    } catch (_) {
      if (handle != null) await handle.close();
      unpin();
      rethrow;
    }
  }

  Future<_Cached> _create(
    String key,
    Set<String> profiles,
    LosslessStage stage,
    Future<bool> Function() authorized,
    DateTime deadline,
  ) async {
    await _reserve();
    final work = await cacheDirectory.createTemp('.work-');
    try {
      final input = await _within(
        stage(work, maxInputBytes, deadline),
        deadline,
      );
      if (!p.isWithin(
            await work.resolveSymbolicLinks(),
            await input.resolveSymbolicLinks(),
          ) ||
          await FileSystemEntity.type(input.path, followLinks: false) !=
              FileSystemEntityType.file)
        throw _badInput;
      final size = await input.length();
      if (size <= 0) throw _badInput;
      if (size > maxInputBytes) throw _tooLarge;
      if (!await _within(authorized(), deadline)) throw _changed;
      final codec = _LosslessCodec(ffmpeg, ffprobe, maxOutputBytes, deadline);
      final out = await codec.convert(input, work, profiles);
      if (!await _within(authorized(), deadline)) throw _changed;
      if (!DateTime.now().isBefore(deadline)) throw _timeout;
      final ext = out.type == 'audio/flac' ? 'flac' : 'wav';
      final published = await out.file.rename(
        p.join(cacheDirectory.path, '$key.$ext'),
      );
      return (file: published, type: out.type);
    } finally {
      if (await work.exists()) await work.delete(recursive: true);
    }
  }
}
