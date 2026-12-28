/// A local civil time window. Overnight windows belong to the day they start.
class WeeklyWindow {
  /// A recurring window, expressed in hours of local time.
  const WeeklyWindow({this.days = const {}, this.start = 0, this.end = 24})
    : assert(start >= 0 && start < 24, 'Expected start >= 0 && start < 24'),
      assert(end >= 0 && end <= 24, 'Expected end >= 0 && end <= 24');

  /// ISO weekdays, or an empty set for every day.
  final Set<int> days;

  /// Inclusive starting hour.
  final double start;

  /// Exclusive ending hour.
  final double end;

  /// Whether the supplied weekday and hour fall inside the window.
  bool contains(int weekday, double hour) {
    final bool overnight = start > end;
    final int day = overnight && hour < end ? (weekday + 5) % 7 + 1 : weekday;
    return (days.isEmpty || days.contains(day)) && (overnight ? hour >= start || hour < end : hour >= start && hour < end);
  }
}

/// Tracks elapsed real time, ignoring attempts to run the clock backwards.
class OfflineClock {
  /// Resume from an optional saved minute since the Unix epoch.
  OfflineClock([this.minute]);

  /// Most recent accepted minute since the Unix epoch.
  int? minute;

  /// Elapsed full minutes since the previous accepted sample.
  int advance(DateTime now) {
    final int current = now.millisecondsSinceEpoch ~/ Duration.millisecondsPerMinute;
    final int delta = current - (minute ?? current);
    if (delta < 0) {
      return 0;
    }
    minute = current;
    return delta;
  }
}

/// Number of full renewal periods since a saved civil day or tick.
int renewals(int now, int last, {int period = 1}) {
  if (period < 1) {
    throw ArgumentError.value(period);
  }
  return now <= last ? 0 : (now - last) ~/ period;
}
