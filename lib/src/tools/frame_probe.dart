import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flutter/scheduler.dart';

/// Measures how smoothly a game runs, frame by frame, and ties slow or
/// dropped frames to what the game was doing.
///
/// Run a profile or release build: debug timings say little. Start the
/// probe, drive the game, call [mark] when something worth knowing happens,
/// such as a map change or a texture rebuilt during a frame, then [stop]:
///
/// ```dart
/// final probe = FrameProbe()..start();
/// game.onMapChanged = (map) => probe.mark('enter $map');
/// await runAcrossTheMap(); // your own scripted input
/// print(await probe.stop());
/// ```
class FrameProbe {
  final _timings = <FrameTiming>[];
  final _marks = <(int, String)>[];
  bool _running = false;
  int? _stoppedAt;

  /// Whether the probe is recording.
  bool get running => _running;

  /// Starts recording frame timings.
  void start() {
    if (_running) {
      return;
    }
    _timings.clear();
    _marks.clear();
    _stoppedAt = null;
    _running = true;
    SchedulerBinding.instance.addTimingsCallback(_collect);
  }

  void _collect(List<FrameTiming> timings) {
    _timings.addAll(timings);
  }

  /// Labels the frame being produced, to find it in the report.
  void mark(String label) {
    if (_running) {
      _marks.add((SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds, label));
    }
  }

  /// Stops recording and reports. The engine sends timings in batches, so
  /// this waits up to [settle] for the last frames to arrive.
  Future<FrameReport> stop({Duration settle = const Duration(milliseconds: 1200)}) async {
    if (!_running) {
      throw StateError('The probe is not running');
    }
    _stoppedAt = SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds;
    final DateTime deadline = DateTime.now().add(settle);
    while (DateTime.now().isBefore(deadline) && (_timings.isEmpty || _timings.last.timestampInMicroseconds(FramePhase.vsyncStart) < _stoppedAt!)) {
      SchedulerBinding.instance.scheduleFrame();
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    SchedulerBinding.instance.removeTimingsCallback(_collect);
    _running = false;
    return FrameReport.of(
      [
        for (final FrameTiming t in _timings)
          if (t.timestampInMicroseconds(FramePhase.vsyncStart) <= _stoppedAt!) t,
      ],
      _marks,
    );
  }
}

/// Percentiles of a frame phase, in milliseconds.
typedef FrameSpread = ({double p50, double p95, double p99, double max});

/// A frame that took too long, or came after dropped ones.
typedef SlowFrame = ({int vsync, double build, double raster, int dropped, List<String> marks});

/// Frame statistics from a [FrameProbe].
class FrameReport {
  FrameReport._(this.frames, this.interval, this.build, this.raster, this.dropped, this.slow, this.marks);

  /// A report on [timings], ordered as the engine sent them, with [marks]
  /// as raw frame timestamps in microseconds and labels.
  factory FrameReport.of(List<FrameTiming> timings, List<(int, String)> marks) {
    if (timings.isEmpty) {
      return FrameReport._(0, 0, _spread(const []), _spread(const []), 0, const [], marks.length);
    }
    int vsync(FrameTiming t) => t.timestampInMicroseconds(FramePhase.vsyncStart);
    final gaps = <int>[for (var i = 1; i < timings.length; i++) vsync(timings[i]) - vsync(timings[i - 1])];
    final List<int> sorted = List.of(gaps)..sort();
    // The display interval is a low percentile of the gaps, which stays
    // right even when many frames were dropped.
    final double interval = sorted.isEmpty ? 16667 : sorted[sorted.length ~/ 4].toDouble();
    final List<(int, String)> byTime = List.of(marks)..sort((a, b) => a.$1.compareTo(b.$1));
    List<String> near(int at) => [
      for (final (int t, String label) in byTime)
        if ((t - at).abs() <= interval * 1.5) label,
    ];
    var dropped = 0;
    final slow = <SlowFrame>[];
    for (var i = 0; i < timings.length; i++) {
      final FrameTiming t = timings[i];
      final int missed = i == 0 ? 0 : max(0, (gaps[i - 1] / interval).round() - 1);
      dropped += missed;
      final double build = t.buildDuration.inMicroseconds / 1000;
      final double raster = t.rasterDuration.inMicroseconds / 1000;
      if (missed > 0 || build * 1000 > interval || raster * 1000 > interval) {
        slow.add((vsync: vsync(t), build: build, raster: raster, dropped: missed, marks: near(vsync(t))));
      }
    }
    return FrameReport._(
      timings.length,
      interval / 1000,
      _spread([for (final FrameTiming t in timings) t.buildDuration.inMicroseconds / 1000]),
      _spread([for (final FrameTiming t in timings) t.rasterDuration.inMicroseconds / 1000]),
      dropped,
      List.unmodifiable(slow),
      marks.length,
    );
  }

  static FrameSpread _spread(List<double> values) {
    if (values.isEmpty) {
      return (p50: 0, p95: 0, p99: 0, max: 0);
    }
    final List<double> v = List.of(values)..sort();
    double at(double q) => v[min(v.length - 1, (v.length * q).floor())];
    return (p50: at(.5), p95: at(.95), p99: at(.99), max: v.last);
  }

  /// Frames recorded.
  final int frames;

  /// The display interval, in milliseconds.
  final double interval;

  /// Time spent building each frame on the UI thread.
  final FrameSpread build;

  /// Time spent rasterising each frame.
  final FrameSpread raster;

  /// Frames the display showed twice because the next one was late.
  final int dropped;

  /// Frames over the interval or after dropped ones, with the marks made
  /// around them.
  final List<SlowFrame> slow;

  /// Marks made while recording.
  final int marks;

  @override
  String toString() {
    String ms(FrameSpread s) => 'p50 ${s.p50.toStringAsFixed(2)}  p95 ${s.p95.toStringAsFixed(2)}  p99 ${s.p99.toStringAsFixed(2)}  max ${s.max.toStringAsFixed(2)} ms';
    final buffer = StringBuffer()
      ..writeln('$frames frames at ${interval.toStringAsFixed(2)} ms, $dropped dropped')
      ..writeln('build   ${ms(build)}')
      ..writeln('raster  ${ms(raster)}');
    for (final SlowFrame f in slow) {
      buffer.writeln(
        '  slow frame: build ${f.build.toStringAsFixed(1)} ms, raster ${f.raster.toStringAsFixed(1)} ms'
        '${f.dropped > 0 ? ', ${f.dropped} dropped before' : ''}'
        '${f.marks.isEmpty ? '' : ' • ${f.marks.join(', ')}'}',
      );
    }
    return buffer.toString();
  }
}
