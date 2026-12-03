/// Optional native-only controls that connect OS media buttons to the
/// existing AppState queue and playback methods.
abstract interface class NativePlaybackControls {
  void Function()? onRemotePlay;
  void Function()? onRemotePause;
  void Function()? onRemoteNext;
  void Function()? onRemotePrevious;

  void setMediaMetadata({
    required String id,
    required String title,
    required String artist,
    required String album,
    required String artworkUrl,
    required Duration duration,
  });
}
