// Live spectrum for the visualiser, web edition.
//
// The desktop build tapped the audio output through CoreAudio/WASAPI and ran an
// FFT over raw PCM. In a browser the Web Audio graph already has an
// AnalyserNode, so the engine pushes six band levels here each frame and this
// class only does the presentation smoothing: fast attack, slow decay, and a
// gentle fall to silence when audio stops.

import 'dart:math' as math;
import 'dart:typed_data';

import 'spectrum.dart' show spectrumBands;

class LiveSpectrum {
  LiveSpectrum._();

  static final LiveSpectrum _default = LiveSpectrum._();

  static LiveSpectrum get instance => _default;

  bool get available => true;

  double _gain = 1;

  /// Whether the app is playing; the analyser is only read while it is.
  set playing(bool on) => _playing = on;
  bool _playing = false;

  /// Analyser input gain (kept for API compatibility with the desktop engine).
  set gain(double g) => _gain = g <= 0 ? 1 : g;

  final _levels = Float64List(spectrumBands);
  final _smoothed = Float64List(spectrumBands);
  bool _held = false;

  void install() {}

  /// Clears the bars on a track switch. With [hold], [targets] stays at zero
  /// until [resume] so the new track doesn't inherit the old one's tail.
  void reset({bool hold = false}) {
    _held = hold;
    for (var i = 0; i < spectrumBands; i++) {
      _levels[i] = 0;
      _smoothed[i] = 0;
    }
  }

  void resume() {
    if (_held) _held = false;
  }

  /// Called by the audio engine with six 0–1 band levels.
  void push(List<double> bands) {
    for (var i = 0; i < spectrumBands && i < bands.length; i++) {
      _levels[i] = (bands[i] * _gain).clamp(0.0, 1.0);
    }
  }

  /// Band targets (0–1) for the frame at [now].
  Float64List? targets(Duration now) {
    if (_held || !_playing) return _smoothed;
    var any = false;
    for (var i = 0; i < spectrumBands; i++) {
      final target = _levels[i];
      final cur = _smoothed[i];
      // Attack quickly, release slowly.
      _smoothed[i] = target > cur ? cur + (target - cur) * 0.45 : cur * 0.88;
      if (_smoothed[i] > 0.002) any = true;
    }
    if (!any) return null;
    // Decay the raw levels so a bar only stays up while audio keeps arriving.
    for (var i = 0; i < spectrumBands; i++) {
      _levels[i] *= 0.55;
    }
    return _smoothed;
  }

  /// Maps FFT magnitudes onto [spectrumBands] logarithmic bands (0–1).
  static List<double> bandsFromSpectrum(Float64List bins, double sampleRate) {
    final n = bins.length;
    if (n == 0) return List<double>.filled(spectrumBands, 0);
    final hz = sampleRate / (n * 2);
    final out = List<double>.filled(spectrumBands, 0);
    // 40 Hz … 16 kHz, log-spaced so the bass doesn't dominate.
    const low = 40.0, high = 16000.0;
    for (var b = 0; b < spectrumBands; b++) {
      final f0 = low * math.pow(high / low, b / spectrumBands);
      final f1 = low * math.pow(high / low, (b + 1) / spectrumBands);
      final i0 = (f0 / hz).floor().clamp(0, n - 1);
      final i1 = (f1 / hz).ceil().clamp(i0 + 1, n);
      var sum = 0.0;
      for (var i = i0; i < i1; i++) {
        sum += bins[i];
      }
      final avg = sum / (i1 - i0) / 255;
      // Perceptual lift: the top of the spectrum is always quieter.
      out[b] = (avg * (1 + b * 0.25)).clamp(0.0, 1.0);
    }
    return out;
  }
}
