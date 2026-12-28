import 'dart:math';
import 'dart:typed_data';

/// Sample-accurate beat markers and sample-aligned mono PCM16 parts.
class AdaptiveScore {
  /// Normalize a grid for playback with an intro and a repeating section.
  AdaptiveScore({required this.frames, required this.loop, required Iterable<int> beats}) {
    if (loop < 0 || loop >= frames) {
      throw RangeError.value(loop);
    }
    final List<int> positions = ({0, loop, ...beats.where((i) => i >= 0 && i < frames)}.toList()..sort());
    markers = Int32List.fromList(positions);
  }

  /// Sample frames, excluding the end sentinel.
  final int frames;

  /// First repeated frame.
  final int loop;

  /// Downbeats in absolute PCM frames. Changes can be armed between buffers.
  late final Int32List markers;

  /// Build a beat grid anchored to the actual intro, loop and end samples.
  /// A fractional pickup and tempo changes do not accumulate drift.
  static List<int> grid({required int loop, required int frames, required double intro, required int period, required int Function(int) tempo}) {
    if (!intro.isFinite || intro < 0 || period < 1 || loop < 0 || frames <= loop) {
      throw ArgumentError('Invalid beat grid');
    }
    final times = <double>[0];
    for (int n = 0; n < intro + period; n++) {
      final int bpm = tempo(n);
      if (bpm <= 0) {
        throw RangeError.value(bpm);
      }
      times.add(times.last + 1 / bpm);
    }
    final int anchor = intro.floor();
    final double pickup = times[anchor] + (intro - anchor) * (times[anchor + 1] - times[anchor]);
    final double length = times[anchor + period] - times[anchor];
    return [
      for (int n = 0; n < intro; n++) (times[n] * loop / pickup).round(),
      for (int n = 0; n < period; n++) loop + ((times[anchor + n] - times[anchor]) * (frames - loop) / length).round(),
      frames,
    ];
  }

  /// Add one instrument to a stem without writing across either loop seam.
  void strike(ByteData layer, int at, Float32List wave, double level, {int guard = 48, int attack = 76, int release = 355, double gain = 1, bool attackFromOnset = false}) {
    if (layer.lengthInBytes != frames * 2 || at < 0 || guard < 0 || attack < 1 || release < 1) {
      throw ArgumentError('Invalid stem');
    }
    final int stop = min(at + wave.length, at < loop ? loop : frames) - guard;
    final int start = max(at, at < loop ? guard : loop + guard);
    for (int i = start; i < stop; i++) {
      final double env = min(1.0, min((i - (attackFromOnset ? at : start)) / attack, (stop - i) / release));
      final double sample = attackFromOnset ? wave[i - at] * env * level * gain : wave[i - at] * level * env * gain;
      final int value = layer.getInt16(i * 2, Endian.little) + sample.round();
      layer.setInt16(i * 2, value.clamp(-32767, 32767), Endian.little);
    }
  }

  /// Number of additive parts active at a given health fraction.
  static int intensity(int hp, int maxHp, {required List<double> thresholds}) => hp <= 0 || maxHp <= 0 ? 0 : thresholds.where((t) => hp <= maxHp * t).length;
}
