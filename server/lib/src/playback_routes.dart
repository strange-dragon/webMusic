import 'dart:convert';
import 'dart:typed_data';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:ypm_core/ypm_core.dart';

import '../services/playback_session_service.dart';
import '../services/playback_station_service.dart';
import 'api.dart';

class PlaybackRoutes {
  PlaybackRoutes(this.service, {this.stations});

  final PlaybackSessionService service;
  final PlaybackStationService? stations;

  void install(Router router, ApiRouter api) {
    for (final operation in const ['activate', 'intent', 'observe']) {
      router.post(
        '/api/playback/authority/$operation',
        api.authed((req, user) async {
          try {
            final b = await _boundedAuthorityBody(req);
            final instance = _instance(req),
                d = b['deviceId'],
                revision = b['expectedRevision'];
            if (revision is! int ||
                revision < 0 ||
                (d != null && (d is! String || d.isEmpty || d.length > 128)) ||
                (operation != 'intent' && d == null))
              throw const PlaybackSessionError(
                'invalid_intent',
                'Invalid authority request',
              );
            final keys = <String>{
              'deviceId',
              'expectedRevision',
              ...switch (operation) {
                'activate' => {'snapshot'},
                'intent' => {'action', 'payload', 'intentId'},
                _ => {'positionMs', 'playing'},
              },
            };
            if (b.keys.any((k) => !keys.contains(k)))
              throw const PlaybackSessionError(
                'invalid_intent',
                'Unsupported authority field',
              );
            if (operation == 'activate' &&
                b['snapshot'] is Map<String, Object?>) {
              final state = service.activateAuthority(
                user.id,
                d as String,
                expectedRevision: revision,
                seed: b['snapshot'] as Map<String, Object?>,
                instance: instance,
              );
              return _leaseReply(user.id, d, instance, state);
            }
            if (operation == 'observe' &&
                b['positionMs'] is int &&
                b['playing'] is bool) {
              final state = service.observeAuthority(
                user.id,
                d as String,
                expectedRevision: revision,
                positionMs: b['positionMs'] as int,
                playing: b['playing'] as bool,
                instance: instance,
              );
              return json({'session': state});
            }
            if (operation == 'intent' &&
                b['action'] is String &&
                b['intentId'] is String &&
                (b['payload'] == null ||
                    b['payload'] is Map<String, Object?>)) {
              if (b['action'] == 'startStation') {
                final stationService = stations;
                if (d is! String || stationService == null) {
                  throw const PlaybackSessionError(
                    'invalid_station',
                    'Station playback requires an active renderer',
                  );
                }
                final original =
                    (b['payload'] as Map<String, Object?>?) ??
                    const <String, Object?>{};
                return json(
                  await service.startAuthorityStation(
                    user.id,
                    deviceId: d,
                    instance: instance,
                    expectedRevision: revision,
                    intentId: b['intentId'] as String,
                    payload: original,
                    prepareQueue: () async {
                      final update = await stationService.prepareStart(
                        userId: user.id,
                        deviceId: d,
                        instance: instance,
                        expectedRevision: revision,
                        payload: original,
                      );
                      if (update == null) {
                        throw const PlaybackSessionError(
                          'revision_conflict',
                          'Station playback target changed',
                        );
                      }
                      return update.payload;
                    },
                  ),
                );
              }
              return json(
                service.authorityIntent(
                  user.id,
                  deviceId: d as String?,
                  instance: instance,
                  expectedRevision: revision,
                  intentId: b['intentId'] as String,
                  action: b['action'] as String,
                  payload: (b['payload'] as Map<String, Object?>?) ?? const {},
                ),
              );
            }
            throw const PlaybackSessionError(
              'invalid_intent',
              'Invalid authority request',
            );
          } on PlaybackSessionError catch (e) {
            return _error(e);
          }
        }),
      );
    }
    router.post(
      '/api/playback/authority/station',
      api.authed((req, user) async {
        try {
          final body = await _boundedAuthorityBody(req);
          final device = body['deviceId'], revision = body['expectedRevision'];
          final instance = _instance(req);
          if (device is! String ||
              device.isEmpty ||
              device.length > 128 ||
              revision is! int ||
              revision < 0 ||
              body.keys.any(
                (key) => key != 'deviceId' && key != 'expectedRevision',
              )) {
            throw const PlaybackSessionError(
              'invalid_intent',
              'Invalid station refill request',
            );
          }
          void checkTarget() {
            if (!service.ownsLease(user.id, device, instance)) {
              throw const PlaybackSessionError(
                'device_not_active',
                'The renderer lease has changed',
              );
            }
            final current = service.readSession(user.id);
            if (current.revision != revision || current.authorityVersion != 2) {
              throw const PlaybackSessionError(
                'revision_conflict',
                'The playback revision changed',
              );
            }
          }

          final stationService = stations;
          if (stationService == null) {
            throw const PlaybackSessionError(
              'invalid_station',
              'Station playback is unavailable',
            );
          }
          checkTarget();
          final update = await stationService.prepare(
            userId: user.id,
            deviceId: device,
            instance: instance,
            expectedRevision: revision,
          );
          checkTarget();
          if (update == null) {
            return json({
              'session': {
                ...service.readSession(user.id).toJson(),
                'ownsLease': true,
              },
              'transition': {
                'seek': false,
                'restart': false,
                'needsStationBatch': false,
                'engineAlreadyAdvanced': false,
              },
            });
          }
          return json(
            service.authorityIntent(
              user.id,
              deviceId: device,
              instance: instance,
              expectedRevision: revision,
              intentId: 'station-refill-${device}-${revision}',
              action: update.action,
              payload: update.payload,
              trustedStationUpdate: true,
            ),
          );
        } on PlaybackSessionError catch (e) {
          return _error(e);
        }
      }),
    );
    router.get(
      '/api/playback/devices',
      api.authed(
        (req, user) async => json({
          'devices': [for (final d in service.listDevices(user.id)) d.toJson()],
        }),
      ),
    );

    router.post(
      '/api/playback/devices',
      api.authed((req, user) async {
        final body = await readJson(req);
        final registrationKey = body['registrationKey'];
        if (registrationKey != null && registrationKey is! String) {
          return jsonError(400, '无效的设备注册标识');
        }
        try {
          final device = service.registerDevice(
            user.id,
            name: '${body['name'] ?? ''}',
            platform: '${body['platform'] ?? ''}',
            registrationKey: registrationKey as String?,
          );
          return json({'device': device.toJson()}, status: 201);
        } on PlaybackSessionError catch (e) {
          return _error(e);
        }
      }),
    );

    router.delete(
      '/api/playback/devices/<id>',
      api.authed((req, user) async {
        if (!service.revokeDevice(user.id, req.params['id']!)) {
          return jsonError(404, '设备不存在或已撤销', code: 'device_not_found');
        }
        return json({'ok': true});
      }),
    );

    router.post(
      '/api/playback/devices/<id>/claim',
      api.authed((req, user) async {
        final body = await readJson(req);
        try {
          final id = req.params['id']!;
          final instance = _instance(req);
          final session = service.claimPlayback(
            user.id,
            id,
            instance: instance,
            takeover: body['takeover'] == true,
          );
          return _leaseReply(user.id, id, instance, session);
        } on PlaybackSessionError catch (e) {
          return _error(e);
        }
      }),
    );

    router.post(
      '/api/playback/devices/<id>/heartbeat',
      api.authed((req, user) async {
        try {
          final id = req.params['id']!;
          final instance = _instance(req);
          final knownRevision = int.tryParse(
            req.url.queryParameters['knownRevision'] ?? '',
          );
          if (req.url.queryParameters['authorityVersion'] == '2' &&
              knownRevision != null &&
              knownRevision >= 0) {
            return json({
              'session': service.negotiatedHeartbeat(
                user.id,
                id,
                instance: instance,
                knownRevision: knownRevision,
              ),
            });
          }
          return _leaseReply(
            user.id,
            id,
            instance,
            service.heartbeat(user.id, id, instance: instance),
          );
        } on PlaybackSessionError catch (e) {
          return _error(e);
        }
      }),
    );

    router.post(
      '/api/playback/devices/<id>/release',
      api.authed((req, user) async {
        try {
          final id = req.params['id']!;
          final instance = _instance(req);
          return _leaseReply(
            user.id,
            id,
            instance,
            service.releasePlayback(user.id, id, instance: instance),
          );
        } on PlaybackSessionError catch (e) {
          return _error(e);
        }
      }),
    );

    router.get(
      '/api/playback/session',
      api.authed(
        (req, user) async =>
            json({'session': service.readSession(user.id).toJson()}),
      ),
    );

    router.put(
      '/api/playback/session',
      api.authed((req, user) async {
        final body = await readJson(req);
        final deviceId = '${body['deviceId'] ?? ''}';
        final expected = body['expectedRevision'];
        final rawSnapshot = body['snapshot'];
        if (deviceId.isEmpty || expected is! num || rawSnapshot is! Map) {
          return jsonError(400, '缺少 deviceId、expectedRevision 或 snapshot');
        }
        try {
          final snapshot = PlaybackQueueSnapshot.fromJson(
            rawSnapshot.cast<String, Object?>(),
          );
          return json({
            'session': service
                .writeSnapshot(
                  user.id,
                  deviceId,
                  snapshot,
                  expectedRevision: expected.toInt(),
                  controlV1: body['controlVersion'] == 1,
                  controlExtended: {
                    'volume,repeat',
                    'volume,repeat,adjacent',
                  }.contains(body['controlCapabilities']),
                  controlAdjacent:
                      body['controlCapabilities'] == 'volume,repeat' &&
                      body['controlAdjacent'] == 1,
                  instance: _instance(req),
                )
                .toJson(),
          });
        } on PlaybackSessionError catch (e) {
          return _error(e);
        }
      }),
    );

    router.post(
      '/api/playback/commands',
      api.authed((req, user) async {
        final body = await readJson(req);
        final command = '${body['command'] ?? ''}';
        final rawPayload = body['payload'];
        if (rawPayload != null && rawPayload is! Map) {
          return jsonError(400, 'payload 必须是 JSON 对象');
        }
        try {
          final item = service.enqueueCommand(
            user.id,
            command,
            payload: rawPayload is Map
                ? rawPayload.cast<String, Object?>()
                : const {},
          );
          return json({'command': item.toJson()}, status: 202);
        } on PlaybackSessionError catch (e) {
          return _error(e);
        }
      }),
    );

    router.get(
      '/api/playback/devices/<id>/commands',
      api.authed((req, user) async {
        final limit =
            int.tryParse(req.url.queryParameters['limit'] ?? '') ?? 20;
        try {
          return json(
            {
              'serverTimeMs': DateTime.now().millisecondsSinceEpoch,
              'commands': [
                for (final item in service.claimCommands(
                  user.id,
                  req.params['id']!,
                  limit: limit,
                  authorityVersion:
                      req.url.queryParameters['authorityVersion'] == '2'
                      ? 2
                      : 1,
                  controlV1: req.url.queryParameters['controlVersion'] == '1',
                  controlExtended: {
                    'volume,repeat',
                    'volume,repeat,adjacent',
                  }.contains(req.url.queryParameters['controlCapabilities']),
                  controlAdjacent:
                      req.url.queryParameters['controlCapabilities'] ==
                          'volume,repeat' &&
                      req.url.queryParameters['controlAdjacent'] == '1',
                  instance: _instance(req),
                ))
                  item.toJson(),
              ],
            },
            headers: {'cache-control': 'no-store'},
          );
        } on PlaybackSessionError catch (e) {
          return _error(e);
        }
      }),
    );

    router.post(
      '/api/playback/devices/<id>/commands/<commandId>/complete',
      api.authed((req, user) async {
        final body = await readJson(req);
        final rawResult = body['result'];
        if (rawResult != null && rawResult is! Map) {
          return jsonError(400, 'result 必须是 JSON 对象');
        }
        try {
          final ok = service.completeCommand(
            user.id,
            req.params['id']!,
            req.params['commandId']!,
            instance: _instance(req),
            result: rawResult is Map
                ? rawResult.cast<String, Object?>()
                : const {},
          );
          if (!ok) {
            return jsonError(404, '播放命令不存在或已处理', code: 'command_not_found');
          }
          return json({'ok': true});
        } on PlaybackSessionError catch (e) {
          return _error(e);
        }
      }),
    );
  }

  Future<Map<String, Object?>> _boundedAuthorityBody(Request req) async {
    const limit = 4 * 1024 * 1024;
    if (req.headers['content-type']?.split(';').first.trim().toLowerCase() !=
        'application/json') {
      throw const PlaybackSessionError(
        'content_type',
        'Expected application/json',
      );
    }
    const tooLarge = PlaybackSessionError(
      'payload_too_large',
      'Playback request exceeds 4 MiB',
    );
    if ((int.tryParse(req.headers['content-length'] ?? '') ?? 0) > limit)
      throw tooLarge;
    final bytes = BytesBuilder(copy: false);
    await for (final part in req.read()) {
      if (part.length > limit - bytes.length) throw tooLarge;
      bytes.add(part);
    }
    try {
      final value = jsonDecode(utf8.decode(bytes.takeBytes()));
      if (value is Map<String, Object?>) return value;
    } on FormatException {
      /* Invalid UTF-8 or JSON. */
    }
    throw const PlaybackSessionError(
      'invalid_intent',
      'Expected a JSON object',
    );
  }

  String _instance(Request request) {
    final instance = request.headers['x-ypm-playback-instance'];
    if (instance == null)
      return ''; // Legacy native clients use their device ID.
    if (!PlaybackSessionService.validInstance(instance)) {
      throw const PlaybackSessionError('invalid_instance', '无效的播放页面标识');
    }
    return instance;
  }

  Response _leaseReply(
    int userId,
    String id,
    String instance,
    PlaybackSessionState session,
  ) => json({
    'session': {
      ...session.toJson(),
      'ownsLease': service.ownsLease(userId, id, instance),
    },
  });

  Response _error(PlaybackSessionError error) {
    final status = switch (error.code) {
      'device_not_found' => 404,
      'payload_too_large' || 'queue_too_large' => 413,
      'content_type' => 415,
      'invalid_stored_queue' => 422,
      'station_busy' => 429,
      'intent_uncertain' ||
      'authority_required' ||
      'projection_pending' ||
      'intent_conflict' ||
      'device_in_use' ||
      'device_not_active' ||
      'revision_conflict' ||
      'no_active_device' => 409,
      _ => 400,
    };
    return jsonError(status, error.message, code: error.code);
  }
}
