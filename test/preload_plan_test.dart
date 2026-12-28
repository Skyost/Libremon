import 'dart:math';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/libremon.dart';

void main() {
  test('Preload plans include warps and every linked map', () {
    final links = MapLinks<String>(
      {'town': (10, 8), 'road': (20, 8), 'hill': (10, 6)},
      [(from: 'town', side: Facing.right, low: 0, high: 7, to: 'road', shift: 0), (from: 'hill', side: Facing.down, low: 0, high: 9, to: 'town', shift: 0)],
    );
    expect(links.neighbourBounds('town'), [('road', const Rectangle(10, 0, 20, 8)), ('hill', const Rectangle(0, -6, 10, 6))]);
    final plan = TilePreloadPlan<String>(
      'town',
      [('road', const Rect.fromLTWH(288, 0, 640, 256))],
      view: const Rect.fromLTWH(0, 0, 160, 128),
      margin: 160,
      heading: const Offset(-64, 0),
      warps: [('cave', const Rect.fromLTWH(32, 160, 32, 32), const Rect.fromLTWH(0, 0, 320, 320))],
    );
    // The door is nearer the look-ahead than the seam, and keeps its own window.
    expect(plan.neighboursInOrder, [('cave', const Rect.fromLTWH(0, 0, 320, 320)), ('road', const Rect.fromLTWH(-448, -160, 480, 448))]);
    expect(TilePreloadPlan.leadFor(285), closeTo(171, .01));
  });
}
