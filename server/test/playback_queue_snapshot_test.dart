import 'package:test/test.dart';
import 'package:ypm_core/ypm_core.dart';

void main() {
  const track = Track(
    id: 'track-1',
    source: 'source-a',
    name: 'Track one',
  );

  test('API snapshot round-trips millisecond position and playback state', () {
    const snapshot = PlaybackQueueSnapshot(
      tracks: [track],
      index: 0,
      positionMs: 12345,
      playing: true,
      from: 'playlist:source-a/list-1',
      name: 'My playlist',
      shuffle: true,
      repeat: PlaybackRepeatMode.one,
      unshuffled: [0],
    );

    final restored = PlaybackQueueSnapshot.fromJson(snapshot.toJson());

    expect(restored.tracks.single.id, 'track-1');
    expect(restored.positionMs, 12345);
    expect(restored.playing, isTrue);
    expect(restored.from, 'playlist:source-a/list-1');
    expect(restored.name, 'My playlist');
    expect(restored.shuffle, isTrue);
    expect(restored.repeat, PlaybackRepeatMode.one);
    expect(restored.unshuffled, [0]);
  });

  test('legacy player document restores paused and preserves its schema', () {
    final snapshot = PlaybackQueueSnapshot.fromPlayerDocument({
      'tracks': [track.toJson()],
      'index': 0,
      'position': 42.0,
      'from': 'album:album-1',
      'name': 'Album',
      'shuffle': false,
      'repeat': 'all',
    });

    expect(snapshot.positionMs, 42000);
    expect(snapshot.playing, isFalse);
    expect(snapshot.toPlayerDocument(), {
      'tracks': [track.toJson()],
      'index': 0,
      'position': 42.0,
      'from': 'album:album-1',
      'name': 'Album',
      'shuffle': false,
      'repeat': 'all',
    });
  });

  test('invalid queue indices and shuffle order are normalized safely', () {
    final snapshot = PlaybackQueueSnapshot.fromJson({
      'tracks': [track.toJson()],
      'index': 99,
      'positionMs': -10,
      'playing': true,
      'shuffle': true,
      'repeat': 'unknown',
      'unshuffled': [0, 0],
    });

    expect(snapshot.index, 0);
    expect(snapshot.positionMs, 0);
    expect(snapshot.repeat, PlaybackRepeatMode.all);
    expect(snapshot.unshuffled, isNull);
  });
}
