import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/libremon.dart';

FrameTiming _frame(int vsync, {int build = 4000, int raster = 2000}) => FrameTiming(
  vsyncStart: vsync,
  buildStart: vsync + 100,
  buildFinish: vsync + 100 + build,
  rasterStart: vsync + 200 + build,
  rasterFinish: vsync + 200 + build + raster,
  rasterFinishWallTime: vsync + 200 + build + raster,
);

void main() {
  test('A frame report counts dropped frames and ties them to marks', () {
    final timings = <FrameTiming>[
      for (var i = 0; i < 20; i++) _frame(i * 16667),
      // Two frames missed: a late frame, then a slow raster in time.
      _frame(22 * 16667, build: 30000),
      _frame(23 * 16667, raster: 20000),
      for (var i = 24; i < 30; i++) _frame(i * 16667),
    ];
    final report = FrameReport.of(timings, [(22 * 16667 + 50, 'enter route'), (5 * 16667, 'quiet')]);
    expect(report.frames, 28);
    expect(report.interval, closeTo(16.667, .01));
    expect(report.dropped, 2);
    expect(report.slow, hasLength(2));
    expect(report.slow.first.dropped, 2);
    expect(report.slow.first.marks, ['enter route']);
    expect(report.slow.first.build, closeTo(30, .01));
    expect(report.slow.last.raster, closeTo(20, .01));
    expect(report.build.max, closeTo(30, .01));
    expect(report.raster.p50, closeTo(2, .01));
    expect(report.toString(), contains('2 dropped'));
    expect(report.toString(), contains('enter route'));
    expect(FrameReport.of(const [], const []).frames, 0);
  });

  testWidgets('A probe records frames and marks', (tester) async {
    final probe = FrameProbe()..start();
    expect(probe.running, isTrue);
    probe.mark('start');
    await tester.pump();
    final FrameReport report = await tester.runAsync(() => probe.stop(settle: const Duration(milliseconds: 100))) ?? (throw StateError('no report'));
    expect(probe.running, isFalse);
    expect(report.marks, 1);
    expect(probe.stop, throwsStateError);
  });
}
