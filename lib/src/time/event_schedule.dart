import 'package:libremon/src/time/calendar.dart';
import 'package:libremon/src/time/game_clock.dart';

/// Recurring availability, lifetime bounds and civil-day quotas.
class EventSchedule {
  /// The first claim uses the existing name:date marker. Additional claims
  /// use a numbered suffix. Overnight windows belong to the starting day.
  EventSchedule(this.id, {this.windows = const [WeeklyWindow()], this.opens, this.expires, this.quota = 1}) {
    if (id.isEmpty || id.contains(':') || quota < 1 || opens != null && expires != null && !opens!.isBefore(expires!)) {
      throw ArgumentError('Invalid schedule');
    }
  }

  /// Stable save key.
  final String id;

  /// Active local time windows.
  final List<WeeklyWindow> windows;

  /// First valid instant.
  final DateTime? opens;

  /// First invalid instant.
  final DateTime? expires;

  /// Shared limit across windows starting the same day.
  final int quota;

  /// Active window with optional game hour in place of wall time.
  WeeklyWindow? window(DateTime now, {double? hour}) {
    if (opens != null && now.isBefore(opens!) || expires != null && !now.isBefore(expires!)) {
      return null;
    }
    final double h = hour ?? now.hour + now.minute / 60;
    if (!h.isFinite || h < 0 || h >= 24) {
      return null;
    }
    return windows.where((w) => w.contains(now.weekday, h)).firstOrNull;
  }

  String? _key(DateTime now, double? hour) {
    final WeeklyWindow? w = window(now, hour: hour);
    if (w == null) {
      return null;
    }
    final bool yesterday = w.start > w.end && (hour ?? now.hour + now.minute / 60) < w.end;
    final DateTime d = DateTime.utc(now.year, now.month, now.day - (yesterday ? 1 : 0));
    return DailyMarker(id, d.toIso8601String().substring(0, 10)).key;
  }

  String _slot(String key, int i) => i == 0 ? key : '$key:$i';

  /// Remaining uses, with zero outside the schedule.
  int left(DateTime now, Set<String> flags, {double? hour}) {
    final String? key = _key(now, hour);
    if (key == null) {
      return 0;
    }
    return Iterable<int>.generate(quota).where((i) => !flags.contains(_slot(key, i))).length;
  }

  /// Recheck after dialogue. Remove stale marks only for this schedule.
  bool claim(DateTime now, Set<String> flags, {double? hour}) {
    final String? key = _key(now, hour);
    if (key == null) {
      return false;
    }
    for (int i = 0; i < quota; i++) {
      final String slot = _slot(key, i);
      if (flags.contains(slot)) {
        continue;
      }
      flags.removeWhere((f) => f.startsWith('$id:') && f != key && !f.startsWith('$key:'));
      flags.add(slot);
      return true;
    }
    return false;
  }
}
