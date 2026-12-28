/// Helpers for widget and integration tests of libremon games.
///
/// They only depend on Flutter, so they work with flutter_test and
/// integration_test alike.
library;

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'package:libremon/src/field/facing.dart';

/// Pumps frames with [pump] until [check] holds, for at most [frames]
/// frames of [step]. Throws a [StateError] mentioning [reason] otherwise.
///
/// ```dart
/// await waitUntil(() => game.loaded, (d) => tester.pump(d));
/// ```
Future<void> waitUntil(
  bool Function() check,
  Future<void> Function(Duration step) pump, {
  Duration step = const Duration(milliseconds: 25),
  int frames = 200,
  String Function()? reason,
}) async {
  for (var i = 0; i < frames && !check(); i++) {
    await pump(step);
  }
  if (!check()) {
    throw StateError('Condition not met${reason == null ? '' : ': ${reason()}'}');
  }
}

/// Walks a route of directions, as a player would press them.
///
/// With [turnFirst], the first press in a new direction only turns the
/// character, as with [DirectionBuffer]: the helper then presses twice.
/// [press] sends one key press and waits until the game settles.
Future<void> walkRoute(
  List<Facing> route,
  Future<void> Function(Facing direction) press, {
  required Facing Function() facing,
  bool turnFirst = true,
}) async {
  for (final direction in route) {
    if (turnFirst && facing() != direction) {
      await press(direction);
    }
    await press(direction);
  }
}

/// Expands a compact route such as `'3R 2U L'` into directions.
List<Facing> parseRoute(String route) => [
  for (final step in route.split(RegExp(r'\s+')).where((s) => s.isNotEmpty))
    ...List.filled(
      int.tryParse(step.substring(0, step.length - 1)) ?? 1,
      switch (step[step.length - 1].toUpperCase()) {
        'U' => Facing.up,
        'D' => Facing.down,
        'L' => Facing.left,
        'R' => Facing.right,
        _ => throw FormatException('Unknown direction in "$step"'),
      },
    ),
];

/// Captures the widget under a [RepaintBoundary] with [key] as PNG bytes,
/// to compare scenes or save screenshots during a playthrough.
Future<Uint8List> captureBoundary(GlobalKey key, {double pixelRatio = 1}) async {
  final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final ui.Image image = await boundary.toImage(pixelRatio: pixelRatio);
  try {
    final ByteData? data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

/// The RGBA bytes of [paint] drawn on a transparent [size] canvas, four
/// per pixel, row by row, to check procedural art in tests.
Future<Uint8List> paintPixels(Size size, void Function(ui.Canvas canvas) paint) async {
  final recorder = ui.PictureRecorder();
  paint(ui.Canvas(recorder));
  final ui.Picture picture = recorder.endRecording();
  final ui.Image image = picture.toImageSync(size.width.ceil(), size.height.ceil());
  picture.dispose();
  try {
    return (await image.toByteData())!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

/// How many pixels of [pixels], from [paintPixels], satisfy [match].
int countPixels(Uint8List pixels, bool Function(int r, int g, int b, int a) match) {
  var n = 0;
  for (var i = 0; i + 3 < pixels.length; i += 4) {
    if (match(pixels[i], pixels[i + 1], pixels[i + 2], pixels[i + 3])) {
      n++;
    }
  }
  return n;
}
