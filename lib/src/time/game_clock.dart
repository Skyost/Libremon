/// Wall calendar and elapsed session time deliberately have independent sources.
class GameClock {
  /// A clock that reads the date from [now].
  GameClock({DateTime Function()? now}) : now = now ?? DateTime.now;

  /// The current date.
  DateTime Function() now;

  /// Seconds played.
  double played = 0;

  /// Adds [seconds] of play when [active].
  void advance(double seconds, {required bool active}) {
    if (active && seconds.isFinite && seconds > 0) {
      played += seconds;
    }
  }

  /// Today, as `yyyy-mm-dd`.
  String get dayKey => now().toIso8601String().substring(0, 10);

  /// Today, as a day number.
  int get dayNumber => civilDay(now());

  // A local day can last 23 or 25 hours. Only the date fields matter here.
  /// The number of [date] in days since 1970.
  static int civilDay(DateTime date) => DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
}

/// A full game hour takes 60 seconds by default. World time never changes the
/// calendar used for daily rewards.
class WorldTime {
  /// A day lasting 24 × [secondsPerHour] seconds.
  WorldTime({this.secondsPerHour = 60}) : assert(secondsPerHour > 0, 'An hour must last some time');

  /// Real seconds per game hour.
  final double secondsPerHour;

  /// The hour of the day, from 0 to 24.
  double hour = 16.5;

  /// Whether time passes.
  bool cycle = true;

  /// Whether the sun is up.
  bool get daylight => hour >= 4 && hour < 20;

  /// Whether it is night.
  bool get night => hour >= 18 || hour < 4;
  int get _minute => (hour * 60).floor();

  /// The time, as `hh:mm`.
  String get clock => '${hour.floor().toString().padLeft(2, '0')}:${(_minute % 60).toString().padLeft(2, '0')}';

  /// Returns true if the displayed minute changed.
  bool advanceWorld(
    double seconds, {
    required bool active,
    required void Function(double) setHour,
  }) {
    if (!active || !cycle || !seconds.isFinite || seconds <= 0) {
      return false;
    }
    final int before = _minute;
    setHour((hour + seconds / secondsPerHour) % 24);
    return before != _minute;
  }
}

/// A single date per activity, stored as a `name:date` flag.
class DailyMarker {
  /// A reward [name] that can be claimed once on [date].
  DailyMarker(this.name, this.date) {
    if (name.isEmpty || name.contains(':')) {
      throw ArgumentError.value(name);
    }
  }

  /// The name of the reward.
  final String name;

  /// The day, as `yyyy-mm-dd`.
  final String date;

  /// The flag that marks it claimed.
  String get key => '$name:$date';

  /// Whether it was claimed today.
  bool claimed(Set<String> flags) => flags.contains(key);

  /// Removes every mark of this reward.
  void clear(Set<String> flags) => flags.removeWhere((f) => f.startsWith('$name:'));

  /// Marks it claimed today, removing older marks.
  void mark(Set<String> flags) {
    clear(flags);
    flags.add(key);
  }
}
