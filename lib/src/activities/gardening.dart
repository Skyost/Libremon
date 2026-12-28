import 'dart:math';

/// A planting cycle. Override rates and periods to apply species and soil modifiers.
/// Replace a plant when advance returns false.
abstract class Crop {
  /// Current stage, zero for bare soil.
  int stage = 0;

  /// Water percentage.
  int moisture = 0;

  /// Minutes left in the current stage.
  int minutes = 0;

  /// Fraction of a drying hour, in minutes.
  int remainder = 0;

  /// Current harvest quality.
  int quality = 5;

  /// Completed fruiting cycles.
  int cycles = 0;

  /// Whether nothing has been planted.
  bool get empty => stage == 0;

  /// Whether the fruit may be collected.
  bool get ripe => stage == ripeStage;

  /// Minutes per growth stage after applying soil modifiers.
  int get duration;

  /// Water lost per complete hour of growth.
  int get drain;

  /// Fruiting cycles before removal.
  int get lifespan;

  /// Growth periods for which fruit remains ripe.
  int get ripePeriods => 4;

  /// First harvestable stage.
  int get ripeStage => 5;

  /// Stage resumed after fruit falls.
  int get regrowth => 2;

  /// Quality restored at each new cycle.
  int get bestQuality => 5;

  /// Minutes before reaching the ripe stage.
  int get timeLeft => empty ? 0 : minutes + (ripe ? 0 : ripeStage - 1 - stage) * duration;

  /// Quantity obtainable now, before removing the plant.
  int harvest(int multiplier, {int minimum = 1}) => ripe ? max(minimum, quality * multiplier) : 0;

  /// Replenish moisture without resetting the partial hour.
  void water() => moisture = 100;

  /// Start a new cycle using the current rates.
  void sow() {
    if (duration <= 0 || ripePeriods <= 0 || regrowth < 1 || regrowth >= ripeStage || lifespan < 1) {
      throw StateError('Invalid crop');
    }
    stage = 1;
    water();
    quality = bestQuality;
    cycles = 0;
    remainder = 0;
    minutes = duration;
  }

  // Moisture changes only after a full hour of growth. The fractional
  // hour carries over across stages, including when a pot is watered.
  /// Advance by whole minutes. Returns false when the plant expires.
  bool advance(int elapsed) {
    int dt = elapsed;
    while (!empty && dt > 0) {
      final int step = min(minutes, dt);
      if (!ripe) {
        final int hours = (remainder + step) ~/ 60;
        remainder = (remainder + step) % 60;
        if (drain > 0) {
          final int dry = hours - (moisture + drain - 1) ~/ drain;
          quality = max(0, quality - max(0, dry));
          moisture = max(0, moisture - hours * drain);
        }
      }
      minutes -= step;
      dt -= step;
      if (minutes > 0) {
        break;
      }
      if (ripe) {
        if (++cycles >= lifespan) {
          return false;
        }
        stage = regrowth;
        quality = bestQuality;
      } else {
        stage++;
      }
      minutes = duration * (ripe ? ripePeriods : 1);
    }
    return true;
  }
}
