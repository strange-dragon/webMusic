import 'package:flutter_test/flutter_test.dart';
import 'package:yesplaymusic/music/live_spectrum.dart';

void main() {
  final spectrum = LiveSpectrum.instance;

  setUp(() {
    spectrum.playing = false;
    spectrum.reset();
  });

  tearDown(() {
    spectrum.playing = false;
    spectrum.reset();
  });

  test('browser analyser bridge is available without a native asset', () {
    expect(spectrum.available, isTrue);
    expect(spectrum.targets(Duration.zero), everyElement(0.0));
  });

  test('six analyser bands are smoothed while playing', () {
    spectrum.playing = true;
    spectrum.push(const [1, 0.8, 0.6, 0.4, 0.2, 0.1]);

    final first = List<double>.of(spectrum.targets(Duration.zero)!);
    expect(first, hasLength(6));
    expect(first[0], closeTo(0.45, 1e-9));
    expect(first[5], closeTo(0.045, 1e-9));

    // No new analyser frame: the previous levels decay instead of sticking.
    final second = List<double>.of(
      spectrum.targets(const Duration(milliseconds: 16))!,
    );
    final third = List<double>.of(
      spectrum.targets(const Duration(milliseconds: 32))!,
    );
    expect(second[0], greaterThan(first[0]));
    expect(third[0], lessThan(second[0]));
    expect(third[5], lessThan(second[5]));
  });

  test('a track reset can hold the bars until the new analyser resumes', () {
    spectrum.playing = true;
    spectrum.push(const [1, 1, 1, 1, 1, 1]);
    spectrum.reset(hold: true);

    expect(spectrum.targets(Duration.zero), everyElement(0.0));

    spectrum.push(const [1, 1, 1, 1, 1, 1]);
    expect(spectrum.targets(Duration.zero), everyElement(0.0));

    spectrum.resume();
    expect(spectrum.targets(Duration.zero)!.first, closeTo(0.45, 1e-9));
  });
}
