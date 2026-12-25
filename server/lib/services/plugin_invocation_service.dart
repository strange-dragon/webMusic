// Coordinates a music-source operation without depending on Shelf or HTTP.
// The browser and native API adapters can share this invocation path while the
// existing Source/Op contract remains the single definition of plugin behavior.

import 'package:ypm_core/ypm_core.dart' show Op, SourceError, SourceErrorKind;

import '../plugin/plugin_source.dart';
import 'plugin_interaction_service.dart';
import 'plugin_stream_service.dart';

typedef PluginOperationLock =
    Future<Object?> Function(String pluginId, Future<Object?> Function() action);

class PluginInvocationResult {
  const PluginInvocationResult({
    this.data,
    this.error,
    this.errorKind,
    this.cacheInvalidations,
    this.uiToasts = const [],
    this.openUrls = const [],
    this.stopped,
    this.signInConflict = false,
  });

  final Object? data;
  final String? error;
  final SourceErrorKind? errorKind;
  final Map<String, Object?>? cacheInvalidations;
  final List<String> uiToasts;
  final List<String> openUrls;
  final String? stopped;
  final bool signInConflict;

  Map<String, Object?> toJson() => {
    if (error == null) 'data': data,
    if (error != null) 'error': error,
    if (errorKind != null) 'errorKind': errorKind!.name,
    if (cacheInvalidations != null) 'cacheInvalidations': cacheInvalidations,
    if (uiToasts.isNotEmpty) 'uiToasts': uiToasts,
    if (openUrls.isNotEmpty) 'openUrls': openUrls,
    if (stopped != null) 'stopped': stopped,
  };
}

class PluginInvocationService {
  PluginInvocationService({
    required this.interactions,
    required this.streams,
    required this.withPluginLock,
  });

  final PluginInteractionService interactions;
  final PluginStreamService streams;
  final PluginOperationLock withPluginLock;

  Future<PluginInvocationResult> invoke({
    required PluginSource source,
    required int userId,
    required String op,
    Map<String, Object?>? params,
    String uiSession = '',
  }) async {
    final pluginId = source.manifest.id;
    final userKey = userId.toString();
    final typedParams = params;
    if (op == Op.signIn && !interactions.beginSignIn(pluginId, userId)) {
      return const PluginInvocationResult(signInConflict: true);
    }

    Map<String, Object?>? cacheInvalidations;
    List<String> uiToasts = const [];
    List<String> openUrls = const [];
    try {
      final data = await withPluginLock(pluginId, () async {
        source
          ..invokingUserId = userKey
          ..invokingUiSession = uiSession;
        try {
          if (op == Op.stream) {
            final trackId = '${typedParams?['id'] ?? ''}';
            final quality = '${typedParams?['quality'] ?? 'high'}';
            final prepared = await streams.prepare(source, trackId, quality);
            return streams.toJson(pluginId, trackId, quality, prepared.stream);
          }
          return await source.invoke(op, typedParams);
        } finally {
          await source.waitForUiRequests(userKey, uiSession);
          cacheInvalidations = source.takeCacheInvalidations();
          uiToasts = source.takeUiToasts();
          openUrls = source.takeOpenUrls();
          source
            ..invokingUserId = null
            ..invokingUiSession = null;
        }
      });
      return PluginInvocationResult(
        data: data,
        cacheInvalidations: cacheInvalidations,
        uiToasts: uiToasts,
        openUrls: openUrls,
        stopped: source.stopped,
      );
    } on SourceError catch (e) {
      return PluginInvocationResult(
        error: e.reason,
        errorKind: e.kind,
        cacheInvalidations: cacheInvalidations,
        uiToasts: uiToasts,
        openUrls: openUrls,
        stopped: source.stopped,
      );
    } catch (e) {
      return PluginInvocationResult(
        error: '$e',
        cacheInvalidations: cacheInvalidations,
        uiToasts: uiToasts,
        openUrls: openUrls,
        stopped: source.stopped,
      );
    } finally {
      if (op == Op.signIn) interactions.endSignIn(pluginId, userId);
    }
  }
}
