import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart' as ja;

import '../backend/api.dart';
import '../backend/native_media_request.dart';
import '../cache/image_cache.dart';

/// Bridges the native decoder to Android media notifications and the iOS
/// Control Center / lock screen. Queue policy remains owned by AppState.
class NativeAudioHandler extends BaseAudioHandler with SeekHandler {
  NativeAudioHandler() {
    equalizer = Platform.isAndroid ? ja.AndroidEqualizer() : null;
    player = ja.AudioPlayer(
      audioPipeline: equalizer == null
          ? null
          : ja.AudioPipeline(androidAudioEffects: [equalizer!]),
      handleInterruptions: true,
    );
    _subscriptions.add(player.playerStateStream.listen((_) => _publishState()));
    _subscriptions.add(player.playbackEventStream.listen((_) => _publishState()));
  }

  late final ja.AudioPlayer player;
  late final ja.AndroidEqualizer? equalizer;
  final _subscriptions = <StreamSubscription<dynamic>>[];

  void Function()? onPlayCommand;
  void Function()? onPauseCommand;
  void Function()? onNextCommand;
  void Function()? onPreviousCommand;

  void updateMetadata({
    required String id,
    required String title,
    required String artist,
    required String album,
    required String artworkUrl,
    required Duration duration,
  }) {
    Uri? artUri;
    Map<String, String>? artHeaders;
    if (artworkUrl.isNotEmpty) {
      final uri = coverUri(artworkUrl);
      if (uri.scheme == 'http' || uri.scheme == 'https') {
        artUri = uri;
        final headers = nativeBearerHeadersForUri(
          uri,
          serverBaseUrl: Api.instance.base,
          bearerToken: Api.instance.bearerToken,
        );
        if (headers.isNotEmpty) artHeaders = headers;
      }
    }
    mediaItem.add(
      MediaItem(
        id: id,
        title: title,
        artist: artist.isEmpty ? null : artist,
        album: album.isEmpty ? null : album,
        duration: duration,
        artUri: artUri,
        artHeaders: artHeaders,
      ),
    );
  }

  void clearAppCommands() {
    onPlayCommand = null;
    onPauseCommand = null;
    onNextCommand = null;
    onPreviousCommand = null;
  }

  @override
  Future<void> play() async {
    final command = onPlayCommand;
    if (command != null) {
      command();
      return;
    }
    await player.play();
  }

  @override
  Future<void> pause() async {
    final command = onPauseCommand;
    if (command != null) {
      command();
      return;
    }
    await player.pause();
  }

  @override
  Future<void> skipToNext() async {
    final command = onNextCommand;
    if (command != null) {
      command();
      return;
    }
    await player.seekToNext();
  }

  @override
  Future<void> skipToPrevious() async {
    final command = onPreviousCommand;
    if (command != null) {
      command();
      return;
    }
    await player.seekToPrevious();
  }

  @override
  Future<void> seek(Duration position) => player.seek(position);

  @override
  Future<void> stop() async {
    final command = onPauseCommand;
    if (command != null) {
      command();
    } else {
      await player.stop();
    }
  }

  void _publishState() {
    final state = player.playerState;
    final processing = switch (state.processingState) {
      ja.ProcessingState.idle => AudioProcessingState.idle,
      ja.ProcessingState.loading => AudioProcessingState.loading,
      ja.ProcessingState.buffering => AudioProcessingState.buffering,
      ja.ProcessingState.ready => AudioProcessingState.ready,
      ja.ProcessingState.completed => AudioProcessingState.completed,
    };
    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          state.playing ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: processing,
        playing: state.playing,
        updatePosition: player.position,
        bufferedPosition: player.bufferedPosition,
        speed: player.speed,
        queueIndex: player.currentIndex,
      ),
    );
  }
}
