import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:ypm_core/ypm_core.dart';

import '../services/playback_session_service.dart';
import 'api.dart';

class PlaybackRoutes {
  PlaybackRoutes(this.service);

  final PlaybackSessionService service;

  void install(Router router, ApiRouter api) {
    router.get(
      '/api/playback/devices',
      api.authed((req, user) async => json({
        'devices': [for (final d in service.listDevices(user.id)) d.toJson()],
      })),
    );

    router.post(
      '/api/playback/devices',
      api.authed((req, user) async {
        final body = await readJson(req);
        try {
          final device = service.registerDevice(
            user.id,
            name: '${body['name'] ?? ''}',
            platform: '${body['platform'] ?? ''}',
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
          final session = service.claimPlayback(
            user.id,
            req.params['id']!,
            takeover: body['takeover'] == true,
          );
          return json({'session': session.toJson()});
        } on PlaybackSessionError catch (e) {
          return _error(e);
        }
      }),
    );

    router.post(
      '/api/playback/devices/<id>/heartbeat',
      api.authed((req, user) async {
        try {
          return json({
            'session': service.heartbeat(user.id, req.params['id']!).toJson(),
          });
        } on PlaybackSessionError catch (e) {
          return _error(e);
        }
      }),
    );

    router.post(
      '/api/playback/devices/<id>/release',
      api.authed((req, user) async {
        try {
          return json({
            'session': service.releasePlayback(user.id, req.params['id']!).toJson(),
          });
        } on PlaybackSessionError catch (e) {
          return _error(e);
        }
      }),
    );

    router.get(
      '/api/playback/session',
      api.authed((req, user) async => json({
        'session': service.readSession(user.id).toJson(),
      })),
    );

    router.put(
      '/api/playback/session',
      api.authed((req, user) async {
        final body = await readJson(req);
        final deviceId = '${body['deviceId'] ?? ''}';
        final expected = body['expectedRevision'];
        final rawSnapshot = body['snapshot'];
        if (deviceId.isEmpty ||
            expected is! num ||
            rawSnapshot is! Map) {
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
        final limit = int.tryParse(req.url.queryParameters['limit'] ?? '') ?? 20;
        try {
          return json({
            'commands': [
              for (final item in service.claimCommands(
                user.id,
                req.params['id']!,
                limit: limit,
              ))
                item.toJson(),
            ],
          });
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

  Response _error(PlaybackSessionError error) {
    final status = switch (error.code) {
      'device_not_found' => 404,
      'device_in_use' ||
      'device_not_active' ||
      'revision_conflict' ||
      'no_active_device' => 409,
      _ => 400,
    };
    return jsonError(status, error.message, code: error.code);
  }
}
