import 'dart:ffi';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

class LosslessLocalInputException implements Exception {
  const LosslessLocalInputException(this.code);
  final String code;
  @override
  String toString() => code;
}

const _changed = LosslessLocalInputException('source_changed');
const _large = LosslessLocalInputException('input_too_large');
const _late = LosslessLocalInputException('stage_timeout');
const _unavailable = LosslessLocalInputException('staging_unavailable');

/// A pin on a resolver-authorized *canonical* local audio file. This does not
/// authorize paths; the caller must enforce the account/track/root policy both
/// before opening and again before returning a cached or newly encoded result.
class LosslessLocalInput {
  LosslessLocalInput._(this._path, this._fd, this._size, this.identity);

  factory LosslessLocalInput.open(File canonicalFile, {required int maxBytes}) {
    if (!Platform.isLinux ||
        (Abi.current() != Abi.linuxX64 && Abi.current() != Abi.linuxArm64)) {
      throw _unavailable;
    }
    final path = canonicalFile.path;
    int fd = -1;
    try {
      fd = _linux.pin(path);
      final s = _linux.stamp(fd);
      if (s.size > maxBytes) throw _large;
      return LosslessLocalInput._(path, fd, s.size, s.key);
    } on LosslessLocalInputException {
      if (fd >= 0) _linux.close(fd);
      rethrow;
    } catch (_) {
      if (fd >= 0) _linux.close(fd);
      throw _unavailable;
    }
  }

  final String _path;
  int _fd;
  final int _size;
  final String identity;
  bool _closed = false, _staging = false;
  // A timed-out kernel read can remain pending on a broken mount. Retain its
  // one copy slot and pinned fd until it drains; repeated requests cannot
  // accumulate background I/O or resume a stale copy after the deadline.
  static bool _copySlotBusy = false;

  bool _current() {
    if (_closed || _fd < 0) return false;
    int name = -1;
    try {
      name = _linux.pin(_path);
      return _linux.stamp(name).key == identity &&
          _linux.stamp(_fd).key == identity;
    } catch (_) {
      return false;
    } finally {
      if (name >= 0) _linux.close(name);
    }
  }

  Future<bool> isCurrent() async => _current();

  /// privateWorkDir is a **server-owned** job directory outside library and
  /// plugin storage. The successful file belongs to the caller's job cleanup.
  /// Large reads/writes use asynchronous, bounded chunks, never the original
  /// pathname. Failed or timed-out copies never become conversion input.
  Future<File> stage(
    Directory privateWorkDir,
    int maxBytes,
    DateTime deadline,
  ) async {
    if (_closed) throw _changed;
    if (_staging || _copySlotBusy) throw _unavailable;
    if (maxBytes < _size) throw _large;
    final remaining = deadline.difference(DateTime.now());
    if (remaining <= Duration.zero) throw _late;
    _copySlotBusy = _staging = true;
    return _copy(
      privateWorkDir,
      remaining,
    ).timeout(remaining, onTimeout: () => throw _late);
  }

  Future<File> _copy(Directory privateWorkDir, Duration remaining) async {
    final elapsed = Stopwatch()..start();
    void check() {
      if (_closed) throw _changed;
      if (elapsed.elapsed >= remaining) throw _late;
    }

    Directory? own;
    RandomAccessFile? source, dest;
    try {
      check();
      if (!_current()) throw _changed;
      if (await privateWorkDir.resolveSymbolicLinks() != privateWorkDir.path ||
          ((await privateWorkDir.stat()).mode & 0x12) != 0)
        throw _unavailable;
      check();
      own = await privateWorkDir.createTemp('input-');
      if (((await own.stat()).mode & 0x3f) != 0) throw _unavailable;
      check();
      final output = File('${own.path}/source.bin');
      await output.create(exclusive: true);
      // O_PATH already pinned and type-checked the inode. procfs reopens that
      // descriptor, not a replacement at the user-visible pathname. close()
      // defers releasing the pin until the outstanding staging call unwinds.
      source = await File('/proc/self/fd/$_fd').open();
      dest = await output.open(mode: FileMode.writeOnly);
      final buf = Uint8List(math.min(64 * 1024, _size));
      var copied = 0;
      while (copied < _size) {
        check();
        final n = await source.readInto(
          buf,
          0,
          math.min(buf.length, _size - copied),
        );
        if (n <= 0) throw _changed;
        check();
        await dest.writeFrom(buf, 0, n);
        copied += n;
      }
      await dest.close();
      dest = null;
      await source.close();
      source = null;
      check();
      if (!_current()) throw _changed;
      check();
      own = null;
      return output;
    } on LosslessLocalInputException {
      rethrow;
    } catch (_) {
      throw _unavailable;
    } finally {
      try {
        await source?.close();
      } catch (_) {
        /* best effort */
      }
      try {
        await dest?.close();
      } catch (_) {
        /* best effort */
      }
      try {
        await own?.delete(recursive: true);
      } catch (_) {
        /* job cleanup retries */
      }
      _copySlotBusy = _staging = false;
      if (_closed) _release();
    }
  }

  void close() {
    _closed = true;
    if (!_staging) _release();
  }

  void _release() {
    if (_fd >= 0) {
      _linux.close(_fd);
      _fd = -1;
    }
  }
}

final _linux = _Linux();

class _Linux {
  final _lib = DynamicLibrary.process();
  late final _openAt = _lib
      .lookupFunction<
        Int32 Function(Int32, Pointer<Utf8>, Int32, VarArgs<()>),
        int Function(int, Pointer<Utf8>, int)
      >('openat');
  late final close = _lib
      .lookupFunction<Int32 Function(Int32), int Function(int)>('close');
  late final _statx = _lib
      .lookupFunction<
        Int32 Function(Int32, Pointer<Utf8>, Int32, Uint32, Pointer<Uint8>),
        int Function(int, Pointer<Utf8>, int, int, Pointer<Uint8>)
      >('statx');

  // O_PATH avoids opening a FIFO or device for I/O before checking its type.
  // O_DIRECTORY/O_NOFOLLOW differ on AArch64 (Linux arch/arm64/uapi/asm/fcntl.h).
  int pin(String path) {
    if (!path.startsWith('/') || path.length > 4096 || path.contains('\u0000'))
      throw _changed;
    final parts = path.substring(1).split('/');
    if (parts.length > 256 ||
        parts.any((s) => s.isEmpty || s == '.' || s == '..'))
      throw _changed;
    final arm = Abi.current() == Abi.linuxArm64;
    final directory = arm ? 1 << 14 : 1 << 16;
    final flags =
        (1 << 21) |
        (1 << 19) |
        (arm ? 1 << 15 : 1 << 17); // O_PATH | CLOEXEC | NOFOLLOW
    int openName(int parent, String name, int flags) => using(
      (arena) => _openAt(parent, name.toNativeUtf8(allocator: arena), flags),
    );
    var fd = openName(-100, '/', flags | directory);
    if (fd < 0) throw _unavailable;
    try {
      for (var i = 0; i < parts.length; i++) {
        final child = openName(
          fd,
          parts[i],
          flags | (i == parts.length - 1 ? 0 : directory),
        );
        if (child < 0) throw _changed;
        close(fd);
        fd = child;
      }
      if (Link('/proc/self/fd/$fd').targetSync() != path) throw _changed;
      return fd;
    } catch (_) {
      close(fd);
      rethrow;
    }
  }

  // Linux UAPI struct statx has a fixed 256-byte layout on both ABIs, unlike
  // libc struct stat. ctime/mtime preserve nanoseconds: size/mtime alone do
  // not identify a file. A legitimate regular hard link is acceptable.
  ({int size, String key}) stamp(int fd) => using((arena) {
    final mem = arena<Uint8>(256);
    const fields = 0x341 | 0x80; // TYPE, INO, SIZE, MTIME, CTIME
    if (_statx(fd, ''.toNativeUtf8(allocator: arena), 0x1000, fields, mem) != 0)
      throw _unavailable;
    final b = ByteData.sublistView(mem.asTypedList(256));
    final e = Endian.host;
    if ((b.getUint32(0, e) & fields) != fields ||
        (b.getUint16(28, e) & 0xf000) != 0x8000)
      throw _changed;
    final size = b.getUint64(40, e);
    if (size < 0) throw _large;
    final key = [
      b.getUint32(136, e),
      b.getUint32(140, e),
      b.getUint64(32, e),
      size,
      b.getInt64(96, e),
      b.getUint32(104, e),
      b.getInt64(112, e),
      b.getUint32(120, e),
    ].join(':');
    return (size: size, key: key);
  });
}
