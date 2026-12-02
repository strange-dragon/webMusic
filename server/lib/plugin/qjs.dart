// Dart bindings for QuickJS (server/native/qjs_shim.c, built by native/build.sh).
//
// JsRuntime is synchronous and can only be used in the isolate that created it. JS has a single exit:
// the global function __host(op, json), which calls back into [JsRuntime.host] synchronously.
//
// The library is loaded at runtime rather than through a Flutter native asset:
// the server is a plain `dart compile exe` binary, so there is no build hook to
// carry assets, and the same .so/.dylib has to work for `dart test` as well.

import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;

final class _Qjs extends Opaque {}

typedef _HostFn = Void Function(Int64, Pointer<Utf8>, Pointer<Uint8>, Size);

typedef _NewNative =
    Pointer<_Qjs> Function(
      Int64,
      Size,
      Size,
      Pointer<NativeFunction<_HostFn>>,
    );
typedef _NewDart =
    Pointer<_Qjs> Function(
      int,
      int,
      int,
      Pointer<NativeFunction<_HostFn>>,
    );

typedef _FreeNative = Void Function(Pointer<_Qjs>);
typedef _FreeDart = void Function(Pointer<_Qjs>);
typedef _BudgetNative = Void Function(Pointer<_Qjs>, Int64);
typedef _BudgetDart = void Function(Pointer<_Qjs>, int);

typedef _ReplyNative =
    Void Function(Pointer<_Qjs>, Pointer<Uint8>, Size, Int32);
typedef _ReplyDart = void Function(Pointer<_Qjs>, Pointer<Uint8>, int, int);

typedef _EvalNative =
    Int32 Function(Pointer<_Qjs>, Pointer<Uint8>, Size, Pointer<Utf8>);
typedef _EvalDart =
    int Function(Pointer<_Qjs>, Pointer<Uint8>, int, Pointer<Utf8>);

typedef _PumpNative = Int32 Function(Pointer<_Qjs>);
typedef _ErrorNative = Pointer<Utf8> Function(Pointer<_Qjs>);
typedef _MemoryNative = Int64 Function(Pointer<_Qjs>);

/// Where the shim library is looked for, in order. Set `YPM_QJS_LIB` to point at
/// a specific build; otherwise it sits next to the executable (container) or
/// under native/out (running from server/ during development).
String _libName() => 'libypm_qjs.${Platform.isMacOS ? 'dylib' : 'so'}';

DynamicLibrary _openLibrary() {
  final name = _libName();
  final env = Platform.environment['YPM_QJS_LIB'] ?? '';
  final cwd = Directory.current.path;
  final candidates = <String>[
    if (env.isNotEmpty) env,
    p.join(p.dirname(Platform.resolvedExecutable), name),
    p.join(cwd, 'native', 'out', name),
    p.join(cwd, 'server', 'native', 'out', name),
    // Installed layout: <prefix>/bin/ypm_server + <prefix>/lib/<name>.
    p.join(p.dirname(p.dirname(Platform.resolvedExecutable)), 'lib', name),
  ];
  for (final path in candidates) {
    if (File(path).existsSync()) return DynamicLibrary.open(path);
  }
  throw StateError(
    '找不到 QuickJS 原生库 $name。先运行 server/native/build.sh，'
    '或用 YPM_QJS_LIB 指定路径（已尝试：${candidates.join('、')}）',
  );
}

class _Bindings {
  _Bindings() : _lib = _openLibrary();

  final DynamicLibrary _lib;
  late final _NewDart newRt = _lib.lookupFunction<_NewNative, _NewDart>(
    'qjs_new',
  );
  late final _FreeDart free = _lib.lookupFunction<_FreeNative, _FreeDart>(
    'qjs_free',
  );
  late final _BudgetDart setBudget = _lib
      .lookupFunction<_BudgetNative, _BudgetDart>('qjs_set_budget');
  late final _ReplyDart reply = _lib.lookupFunction<_ReplyNative, _ReplyDart>(
    'qjs_reply',
  );
  late final _EvalDart eval = _lib.lookupFunction<_EvalNative, _EvalDart>(
    'qjs_eval',
  );
  late final int Function(Pointer<_Qjs>) pump = _lib
      .lookupFunction<_PumpNative, int Function(Pointer<_Qjs>)>('qjs_pump');
  late final Pointer<Utf8> Function(Pointer<_Qjs>) error = _lib
      .lookupFunction<_ErrorNative, Pointer<Utf8> Function(Pointer<_Qjs>)>(
        'qjs_error',
      );
  late final int Function(Pointer<_Qjs>) memory = _lib
      .lookupFunction<_MemoryNative, int Function(Pointer<_Qjs>)>(
        'qjs_memory',
      );
}

_Bindings? _bindings;
_Bindings get _qjs => _bindings ??= _Bindings();

/// An error thrown in JS and not caught. [message] includes the name, message and stack.
class JsError implements Exception {
  JsError(this.message);
  final String message;

  /// Interrupted for exceeding the per-run time limit.
  bool get interrupted => message.startsWith('InternalError: interrupted');

  /// Exceeded the memory limit.
  bool get outOfMemory => message.contains('out of memory');

  @override
  String toString() => 'JsError: $message';
}

/// When [JsRuntime.host] throws this, JS throws an Error with [message].
class HostError implements Exception {
  HostError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// A QuickJS runtime + context.
///
/// [host] receives JS calls to `__host(op, json)`; the returned string becomes the return value in JS
/// as-is (null is undefined). It's called synchronously during JS execution and must not call back
/// into [eval]/[pump].
class JsRuntime {
  JsRuntime({
    required this.host,
    int memoryLimit = 64 << 20,
    int stackSize = 512 << 10,
  }) {
    _cb = NativeCallable<_HostFn>.isolateLocal(_onHost);
    _q = _qjs.newRt(0, memoryLimit, stackSize, _cb.nativeFunction);
    if (_q == nullptr) {
      _cb.close();
      throw StateError('Failed to create QuickJS runtime');
    }
  }

  final String? Function(String op, String json) host;
  late final NativeCallable<_HostFn> _cb;
  late Pointer<_Qjs> _q;
  bool _inside = false;

  bool get disposed => _q == nullptr;

  void _onHost(int id, Pointer<Utf8> op, Pointer<Uint8> json, int len) {
    String? out;
    var error = false;
    try {
      final o = op.toDartString();
      final j = utf8.decode(json.asTypedList(len), allowMalformed: true);
      out = host(o, j);
    } on HostError catch (e) {
      out = e.message;
      error = true;
    } catch (e) {
      out = '$e';
      error = true;
    }
    if (out == null) {
      _qjs.reply(_q, nullptr, 0, error ? 1 : 0);
      return;
    }
    final bytes = utf8.encode(out);
    using((a) {
      final p = a<Uint8>(bytes.length + 1);
      p.asTypedList(bytes.length).setAll(0, bytes);
      _qjs.reply(_q, p, bytes.length, error ? 1 : 0);
    });
  }

  T _enter<T>(int budgetMs, T Function() f) {
    if (disposed) throw StateError('Runtime already disposed');
    if (_inside) throw StateError('Cannot re-enter JS from a host callback');
    _inside = true;
    _qjs.setBudget(_q, budgetMs);
    try {
      return f();
    } finally {
      _qjs.setBudget(_q, 0);
      _inside = false;
    }
  }

  String get _error => _qjs.error(_q).toDartString();

  /// Runs [src] as a global script (doesn't run Promise jobs, see [pump]).
  /// Interrupted with [JsError] after [budgetMs] milliseconds.
  void eval(String src, {String name = '<eval>', int budgetMs = 0}) {
    _enter(budgetMs, () {
      final bytes = utf8.encode(src);
      using((a) {
        final p = a<Uint8>(bytes.length + 1);
        p.asTypedList(bytes.length).setAll(0, bytes);
        if (_qjs.eval(_q, p, bytes.length, name.toNativeUtf8(allocator: a)) !=
            0) {
          throw JsError(_error);
        }
      });
    });
  }

  /// Runs all pending Promise jobs.
  void pump({int budgetMs = 0}) {
    _enter(budgetMs, () {
      if (_qjs.pump(_q) != 0) throw JsError(_error);
    });
  }

  /// Memory currently in use (bytes).
  int get memory => _qjs.memory(_q);

  void dispose() {
    if (disposed) return;
    _qjs.free(_q);
    _q = nullptr;
    _cb.close();
  }
}
