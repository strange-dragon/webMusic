/// Optional renderer capability. A blocked browser needs a new explicit play
/// of the current song, not a toggle (the server can already desire play).
abstract interface class PlaybackGestureGate {
  bool get waitingForPlaybackGesture;
}
