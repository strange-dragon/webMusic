// Server-only adapter from an already authorized plugin stream to a bounded,
// regular file. FFmpeg never receives an upstream URI, network grant or headers.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';

import '../net/public_url.dart';
import 'media_service.dart';

class LosslessRemoteImportError implements Exception {
  const LosslessRemoteImportError(this.code);
  final String code;
  @override
  String toString() => 'Remote audio unavailable ($code)';
}

Never _fail(String code) => throw LosslessRemoteImportError(code);

typedef _Version = ({Uri target, String etag, int length, String mime});
typedef _Resolver = Future<Origin?> Function();

class LosslessRemoteInput {
  LosslessRemoteInput._(
    this._expectedScope,
    this._resolve,
    this._max,
    this._cancelled,
  );
  final String _expectedScope;
  final _Resolver _resolve;
  final int _max;
  final Future<void>? _cancelled;
  late final _Version _version;
  late final String identity;
  DateTime? _checked;
  bool _cancelledFlag = false;
  static int _activeHeads = 0;
  static const _maxHeads = 4;
  static const _headTimeout = Duration(seconds: 7);
  static const _stageTimeout = Duration(minutes: 3);
  static const _reuse = Duration(seconds: 1);
  static const _audio = {
    'audio/flac',
    'audio/x-flac',
    'audio/wav',
    'audio/x-wav',
    'audio/wave',
    'audio/vnd.wave',
    'audio/aiff',
    'audio/x-aiff',
    'audio/ape',
    'audio/x-ape',
    'audio/x-monkeys-audio',
    'audio/wavpack',
    'audio/x-wavpack',
    'audio/x-wv',
    'audio/tta',
    'audio/x-tta',
    'audio/alac',
    'audio/x-alac',
    'audio/mp4',
    'audio/m4a',
    'audio/x-m4a',
    'audio/mpeg',
    'audio/mp3',
    'audio/aac',
    'audio/aacp',
    'audio/ogg',
    'application/ogg',
    'audio/opus',
    'audio/webm',
    'audio/x-ms-wma',
    'audio/dsd',
    'audio/x-dsf',
    'audio/x-dff',
    'audio/dsf',
    'audio/dff',
    'audio/musepack',
    'audio/x-musepack',
    'audio/tak',
    'audio/x-tak',
  };
  static const _hints = {
    'flac',
    'wav',
    'wave',
    'aif',
    'aiff',
    'aifc',
    'ape',
    'wv',
    'wavpack',
    'tta',
    'alac',
    'm4a',
    'mp4',
    'mp3',
    'aac',
    'ogg',
    'opus',
    'oga',
    'webm',
    'wma',
    'dsf',
    'dff',
    'dsd',
    'mpc',
    'tak',
  };

  /// HEAD snapshots a finite, explicitly authorized representation. Each new
  /// handle is scoped to its resolver (bound server-side to account/track/quality).
  /// No HEAD/GET fallback to an unversioned stream or arbitrary client URL.
  static Future<LosslessRemoteInput> open(
    UrlOrigin origin, {
    required int maxBytes,
    required _Resolver resolve,
    DateTime? deadline,
    Future<void>? cancelled,
  }) async {
    if (maxBytes <= 0) _fail('size');
    final input = LosslessRemoteInput._(
      _scope(origin),
      resolve,
      maxBytes,
      cancelled,
    );
    final end = _earlier(deadline, DateTime.now().add(_headTimeout));
    try {
      _validateTarget(origin, origin.url);
      final fresh = await input._fresh(end);
      input._version = await input._head(fresh, end);
      input.identity = _digest([
        'remote-v1',
        _scope(fresh),
        input._version.target.toString(),
        input._version.etag,
        input._version.length,
        input._version.mime,
      ]);
      input._checked = DateTime.now();
      return input;
    } on LosslessRemoteImportError {
      rethrow;
    } catch (_) {
      _fail('upstream');
    }
  }

  Future<bool> isCurrent() async {
    try {
      final now = DateTime.now(), end = now.add(_headTimeout);
      final fresh = await _fresh(end);
      _validateTarget(fresh, _version.target);
      if (_checked != null && now.difference(_checked!) < _reuse) return true;
      final latest = await _head(fresh, end);
      if (latest != _version) return false;
      _checked = DateTime.now();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Returns a complete, closed file below an exclusively-created mode-0700
  /// child of the converter's private work directory. Caller owns cleanup on
  /// success; failures delete only this invocation's child.
  Future<File> stage(Directory workDir, int maxBytes, DateTime deadline) async {
    final end = _earlier(deadline, DateTime.now().add(_stageTimeout));
    if (maxBytes <= 0 || _version.length > math.min(maxBytes, _max))
      _fail('size');
    Directory? dir;
    RandomAccessFile? out;
    var keep = false;
    try {
      final fresh = await _fresh(end);
      if (await FileSystemEntity.type(workDir.path, followLinks: false) !=
          FileSystemEntityType.directory)
        _fail('output');
      dir = await workDir.createTemp('remote-');
      final file = File('${dir.path}/input.bin');
      out = await file.open(mode: FileMode.writeOnly);
      final sink = out;
      await _exchange<void>(fresh, 'GET', end, (res, target) async {
        if (_inspect(res, target, fresh, _max) != _version) _fail('changed');
        var received = 0;
        await for (final chunk in res) {
          _left(end);
          if (_cancelledFlag || received + chunk.length > _version.length)
            _fail('size');
          await sink.writeFrom(chunk);
          received += chunk.length;
        }
        if (received != _version.length) _fail('incomplete');
      }, match: _version);
      await out.close();
      out = null;
      final recheck = await _fresh(end);
      _validateTarget(recheck, _version.target);
      _left(end);
      keep = true;
      return file;
    } on LosslessRemoteImportError {
      rethrow;
    } catch (_) {
      _fail('upstream');
    } finally {
      if (out != null) {
        try {
          await out.close();
        } catch (_) {}
      }
      if (!keep && dir != null) {
        try {
          await dir.delete(recursive: true);
        } catch (_) {}
      }
    }
  }

  Future<UrlOrigin> _fresh(DateTime end) async {
    if (_cancelledFlag) _fail('cancelled');
    _left(end);
    final fresh = await _within(_resolve, end);
    if (fresh is! UrlOrigin || _scope(fresh) != _expectedScope)
      _fail('changed');
    _validateTarget(fresh, fresh.url);
    return fresh;
  }

  Future<_Version> _head(UrlOrigin origin, DateTime end) async {
    if (_activeHeads >= _maxHeads) _fail('busy');
    _activeHeads++;
    try {
      return await _exchange<_Version>(
        origin,
        'HEAD',
        end,
        (res, target) async => _inspect(res, target, origin, _max),
      );
    } finally {
      _activeHeads--;
    }
  }

  Future<T> _exchange<T>(
    UrlOrigin origin,
    String method,
    DateTime end,
    Future<T> Function(HttpClientResponse, Uri) finish, {
    _Version? match,
  }) async {
    var target = origin.url;
    var forwarded = _headers(origin.headers);
    for (var hop = 0; hop <= 5; hop++) {
      _validateTarget(origin, target);
      final remaining = _left(end);
      if (_cancelledFlag) _fail('cancelled');
      final client = HttpClient()
        ..autoUncompress = false
        ..connectionTimeout = remaining
        ..idleTimeout = remaining;
      client.findProxy = (_) => 'DIRECT';
      var closed = false;
      void close() {
        if (!closed) {
          closed = true;
          client.close(force: true);
        }
      }

      final timer = Timer(remaining, close);
      final cancel = _cancelled;
      if (cancel != null)
        unawaited(
          cancel.then<void>(
            (_) {
              _cancelledFlag = true;
              close();
            },
            onError: (Object _) {
              _cancelledFlag = true;
              close();
            },
          ),
        );
      try {
        // Same address policy as the existing guarded transport, including the
        // configured LAN opt-out. Unlike image fetching, never waive TLS
        // certificate checks, even for LAN; SNI verifies the original host.
        client.connectionFactory = (uri, proxyHost, proxyPort) async {
          if (proxyHost != null || proxyPort != null || closed) _fail('target');
          final addresses = await PublicUrlGuard.publicAddresses(uri.host);
          if (addresses.isEmpty || closed) _fail('target');
          ConnectionTask<Socket>? connecting;
          Socket? raw;
          var stopped = false;
          Future<Socket> connect() async {
            for (final ip in addresses.take(3)) {
              if (stopped || closed) _fail('cancelled');
              try {
                final task = await Socket.startConnect(ip, uri.port);
                connecting = task;
                if (stopped || closed) {
                  task.cancel();
                  _fail('cancelled');
                }
                raw = await task.socket;
                if (stopped || closed) {
                  raw!.destroy();
                  _fail('cancelled');
                }
                if (uri.scheme == 'http') return raw!;
                final socket = await SecureSocket.secure(raw!, host: uri.host);
                if (stopped || closed) {
                  socket.destroy();
                  _fail('cancelled');
                }
                return socket;
              } on SocketException {
                raw?.destroy();
                raw = null;
              }
            }
            _fail('target');
          }

          return ConnectionTask.fromSocket(connect(), () {
            stopped = true;
            connecting?.cancel();
            raw?.destroy();
          });
        };
        final req = await _within(
          () => client.openUrl(method, target).then((request) {
            // Capture errors from a connection aborted after openUrl completed but
            // before headers were submitted, including a late response to timeout.
            request.done.ignore();
            if (closed || _cancelledFlag) {
              request.abort();
              _fail('cancelled');
            }
            return request;
          }),
          end,
        );
        req.followRedirects = false;
        req.persistentConnection = false;
        for (final h in forwarded.entries) {
          req.headers.set(h.key, h.value);
        }
        req.headers.set('accept-encoding', 'identity');
        if (match != null && target == match.target)
          req.headers.set('if-match', match.etag);
        final res = await _within(req.close, end);
        final peer = res.connectionInfo?.remoteAddress;
        // DNS was pinned above. An immediately closed finite HEAD/GET may
        // report no connectionInfo; a reported peer must still pass the policy.
        if (peer != null && !PublicUrlGuard.peerAllowed(peer)) _fail('target');
        if (const {301, 302, 303, 307, 308}.contains(res.statusCode)) {
          final location = res.headers.value('location');
          if (hop >= 5 ||
              location == null ||
              location.isEmpty ||
              location.length > 8192)
            _fail('redirect');
          final next = target.resolve(location);
          _validateTarget(origin, next);
          if (target.scheme == 'https' && next.scheme != 'https')
            _fail('redirect');
          if (target.origin != next.origin)
            forwarded =
                {}; // includes custom API keys, Referer, Cookie and auth.
          target = next;
          continue; // force-close, never consume an unlimited redirect body
        }
        if (match != null && target != match.target) _fail('changed');
        // Closing the socket cancels the stream at the absolute deadline;
        // wait for the consumer to stop before removing or closing its file.
        return await finish(res, target);
      } finally {
        timer.cancel();
        close();
      }
    }
    _fail('redirect');
  }

  Future<T> _within<T>(Future<T> Function() operation, DateTime end) async {
    final remaining = _left(end);
    final future = Future<T>.sync(operation);
    final cancel = _cancelled;
    final timed = future.timeout(remaining, onTimeout: () => _fail('timeout'));
    if (cancel == null) return timed;
    return Future.any([
      timed,
      cancel.then<T>((_) {
        _cancelledFlag = true;
        _fail('cancelled');
      }),
    ]);
  }

  static Duration _left(DateTime end) {
    final d = end.difference(DateTime.now());
    if (d <= Duration.zero) _fail('timeout');
    return d;
  }

  static DateTime _earlier(DateTime? a, DateTime b) =>
      a != null && a.isBefore(b) ? a : b;
  static void _validateTarget(UrlOrigin origin, Uri u) {
    final grant = origin.allowRedirect;
    if (grant == null ||
        !{'http', 'https'}.contains(u.scheme) ||
        u.host.isEmpty ||
        u.userInfo.isNotEmpty ||
        u.hasFragment ||
        u.toString().length > 8192 ||
        !grant(u))
      _fail('target');
  }

  static String _digest(List<Object?> parts) =>
      sha256.convert(utf8.encode(jsonEncode(parts))).toString();
  static String _scope(UrlOrigin o) {
    final h = _headers(o.headers);
    return _digest([
      o.url.toString(),
      o.type,
      [
        for (final k in h.keys.toList()..sort()) [k, h[k]],
      ],
    ]);
  }

  static Map<String, String> _headers(Map<String, String> raw) {
    if (raw.length > 48) _fail('headers');
    final out = <String, String>{};
    var chars = 0;
    for (final e in raw.entries) {
      final k = e.key.toLowerCase(), v = e.value;
      if (k.isEmpty ||
          k.length > 128 ||
          !RegExp(r"^[!#$%&'*+.^_`|~a-z0-9-]+$").hasMatch(k) ||
          v.contains(RegExp(r'[\x00-\x1F\x7F]')) ||
          (chars += k.length + v.length) > 24576)
        _fail('headers');
      if (k.startsWith('if-') ||
          k.startsWith('proxy-') ||
          const {
            'host',
            'connection',
            'content-length',
            'transfer-encoding',
            'trailer',
            'upgrade',
            'te',
            'range',
            'accept-encoding',
            'content-encoding',
            'expect',
            'forwarded',
            'icy-metadata',
          }.contains(k) ||
          k.startsWith('x-forwarded-'))
        continue;
      if (out.containsKey(k)) _fail('headers');
      out[k] = v;
    }
    return out;
  }

  static _Version _inspect(
    HttpClientResponse res,
    Uri target,
    UrlOrigin o,
    int maxBytes,
  ) {
    final h = res.headers;
    if (res.statusCode != 200 ||
        h['content-range'] != null ||
        h['transfer-encoding'] != null ||
        (h.value('content-encoding') ?? 'identity').toLowerCase() !=
            'identity' ||
        h['icy-metaint'] != null ||
        h['icy-name'] != null)
      _fail('not_finite');
    final len = res.contentLength;
    if (len <= 0 || len > maxBytes) _fail('size');
    final etag = h.value('etag') ?? '';
    if (etag.length > 512 || !RegExp(r'^"[!#-~]+"$').hasMatch(etag))
      _fail('no_validator');
    final mime = (h.contentType?.mimeType ?? '').toLowerCase();
    final hint = o.type.toLowerCase().split(';').first.trim();
    final extension = target.path.split('.').last.toLowerCase();
    final known =
        _audio.contains(hint) ||
        _hints.contains(hint) ||
        _hints.contains(extension);
    if (!_audio.contains(mime) &&
        !(const {
              '',
              'application/octet-stream',
              'binary/octet-stream',
            }.contains(mime) &&
            known))
      _fail('non_audio');
    return (target: target, etag: etag, length: len, mime: mime);
  }
}
