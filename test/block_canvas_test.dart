import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/libremon.dart';

Future<Uint8List> _bytes(Image image) async {
  final Uint8List bytes = (await image.toByteData())!.buffer.asUint8List();
  image.dispose();
  return bytes;
}

// A map that exercises the state stack and operations crossing blocks.
Iterable<void> _map(Canvas canvas, Image atlas, Picture stamp) sync* {
  final ink = Paint()..isAntiAlias = false;
  final random = Random(7);
  for (var y = 0; y < 640; y += 32) {
    for (var x = 0; x < 768; x += 32) {
      final int i = random.nextInt(4);
      canvas.drawImageRect(atlas, Rect.fromLTWH(i * 8.0, 0, 8, 8), Rect.fromLTWH(x.toDouble(), y.toDouble(), 32, 32), ink);
    }
    yield null;
  }
  canvas
    ..save()
    ..translate(250, 240)
    ..scale(2)
    ..drawOval(const Rect.fromLTWH(-10, -6, 20, 12), Paint()..color = const Color(0xaa102030))
    ..rotate(.4)
    ..drawRect(const Rect.fromLTWH(0, 0, 30, 8), Paint()..color = const Color(0xffee4422))
    ..restore()
    ..save()
    ..clipPath(Path()..addOval(const Rect.fromLTWH(300, 100, 300, 260)))
    ..drawColor(const Color(0x5500ff00), BlendMode.srcOver)
    ..restore()
    ..saveLayer(const Rect.fromLTWH(100, 400, 500, 120), Paint()..color = const Color(0x80ffffff))
    ..drawRect(const Rect.fromLTWH(120, 420, 460, 60), Paint()..color = const Color(0xff2244ee))
    ..drawCircle(const Offset(500, 470), 40, Paint()..color = const Color(0xffffee00))
    ..restore()
    ..drawLine(
      const Offset(10, 600),
      const Offset(740, 20),
      Paint()
        ..strokeWidth = 6
        ..color = const Color(0xff000000),
    )
    ..drawPath(
      Path()
        ..moveTo(40, 40)
        ..quadraticBezierTo(400, 0, 700, 300),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..color = const Color(0xff884400),
    )
    ..save()
    ..translate(500, 500)
    ..drawPicture(stamp)
    ..restore();
}

void main() {
  testWidgets('Blocks rasterise like a single recording', (tester) async {
    await tester.runAsync(() async {
      final atlasRecorder = PictureRecorder();
      final atlasCanvas = Canvas(atlasRecorder);
      for (var i = 0; i < 4; i++) {
        atlasCanvas.drawRect(Rect.fromLTWH(i * 8.0, 0, 8, 8), Paint()..color = Color(0xff000000 | (0x3a5f17 * (i + 1)) & 0xffffff));
      }
      final Image atlas = atlasRecorder.endRecording().toImageSync(32, 8);
      final stampRecorder = PictureRecorder();
      Canvas(stampRecorder).drawRect(const Rect.fromLTWH(0, 0, 90, 30), Paint()..color = const Color(0xffaa00aa));
      final Picture stamp = stampRecorder.endRecording();

      final whole = PictureRecorder();
      _map(Canvas(whole), atlas, stamp).toList();
      final Picture single = whole.endRecording();
      const size = Size(768, 640);
      final recording = TileRecording.blocks(size, (c) => _map(c, atlas, stamp), block: 256);
      expect(recording.advance(budget: Duration.zero), isFalse);
      expect(recording.advance(), isTrue);
      expect(recording.finish, throwsStateError);
      final TileBlocks blocks = recording.finishBlocks();
      expect((blocks.columns, blocks.rows), (3, 3));

      // Windows aligned on blocks, as tileWindow chooses, match exactly.
      for (final Rect region in const [Rect.fromLTWH(0, 0, 768, 640), Rect.fromLTWH(256, 256, 512, 384)]) {
        expect(await _bytes(blocks.rasterize(region)), await _bytes(rasterizeBlocks(single, region, block: 256)), reason: '$region');
      }
      // Elsewhere, a few anti-aliased edge pixels may differ.
      const odd = Rect.fromLTWH(100, 70, 300, 200);
      final Uint8List a = await _bytes(blocks.rasterize(odd));
      final Uint8List b = await _bytes(rasterizeBlocks(single, odd, block: 256));
      var differ = 0;
      for (var i = 0; i < a.length; i += 4) {
        if (a[i] != b[i] || a[i + 1] != b[i + 1] || a[i + 2] != b[i + 2] || a[i + 3] != b[i + 3]) {
          differ++;
        }
      }
      expect(differ, lessThan(a.length ~/ 4 ~/ 50));
      // Reusing the overlap of an earlier window gives the same image.
      final Image left = blocks.rasterize(const Rect.fromLTWH(0, 0, 512, 512));
      final Image moved = blocks.rasterize(const Rect.fromLTWH(256, 0, 512, 512), previous: (left, const Rect.fromLTWH(0, 0, 512, 512)));
      left.dispose();
      expect(await _bytes(moved), await _bytes(blocks.rasterize(const Rect.fromLTWH(256, 0, 512, 512))));
      blocks.dispose();
      expect(() => blocks.rasterize(const Rect.fromLTWH(0, 0, 10, 10)), throwsStateError);
      single.dispose();
      stamp.dispose();
      atlas.dispose();
    });
  });

  test('Operations only reach the blocks they touch', () {
    final canvas = BlockCanvas(const Size(1000, 600), block: 256);
    expect((canvas.columns, canvas.rows), (4, 3));
    canvas
      ..save()
      ..translate(300, 0)
      ..drawRect(const Rect.fromLTWH(10, 10, 20, 20), Paint())
      ..restore()
      ..save()
      ..clipRect(const Rect.fromLTWH(0, 300, 100, 100))
      ..drawPaint(Paint())
      ..restore();
    expect(canvas.getSaveCount(), 1);
    expect(canvas.getTransform()[12], 0);
    final TileBlocks blocks = canvas.finish();
    final List<(int, int)> used = [
      for (var y = 0; y < 3; y++)
        for (var x = 0; x < 4; x++)
          if (blocks.picture(x, y) != null) (x, y),
    ];
    expect(used, [(1, 0), (0, 1)]);
    expect(blocks.bounds(3, 2), const Rect.fromLTWH(768, 512, 232, 88));
    blocks.dispose();
  });
}
