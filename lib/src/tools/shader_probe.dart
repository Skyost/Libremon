import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:libremon/src/tools/contact_sheet.dart';

/// One scene of a [ShaderProbe]: [paint] draws it at a given time.
typedef ProbeCase = ({String name, Size size, void Function(Canvas canvas, Size size, double time) paint});

/// One rendered frame of a [ProbeCase].
typedef ProbeFrame = ({String name, double time, Uint8List png});

/// Renders effects under fixed conditions, for a visual check and for
/// regression tests: the same case at the same time always gives the same
/// picture, so a changed shader shows up as a changed file.
class ShaderProbe {
  /// Renders every case at each of [times], in seconds, at [pixelRatio].
  const ShaderProbe({this.times = const [0, .75, 2.5], this.pixelRatio = 1, this.background = const Color(0xff1f2b3a)});

  /// The moments rendered, in seconds.
  final List<double> times;

  /// Pixels per logical pixel.
  final double pixelRatio;

  /// Painted under each case, so transparent effects stay visible.
  final Color background;

  /// A file name for a frame, such as `water-0.75.png`.
  static String fileName(String name, double time) => '${name.replaceAll(RegExp('[^A-Za-z0-9_-]+'), '_')}-${time.toStringAsFixed(2)}.png';

  Future<Image> _render(ProbeCase c, double time) => renderToImage(c.size, (canvas, size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = background);
    c.paint(canvas, size, time);
  }, pixelRatio: pixelRatio);

  /// Renders each case at each time to a PNG.
  Future<List<ProbeFrame>> frames(Iterable<ProbeCase> cases) async {
    final out = <ProbeFrame>[];
    for (final c in cases) {
      for (final double t in times) {
        final Image image = await _render(c, t);
        final ByteData? data = await image.toByteData(format: ImageByteFormat.png);
        image.dispose();
        out.add((name: c.name, time: t, png: data!.buffer.asUint8List()));
      }
    }
    return out;
  }

  /// Renders every frame on contact sheets, one row per case.
  Future<List<SheetPage>> sheets(List<ProbeCase> cases, {Size cell = const Size(320, 200)}) => ContactSheet(columns: times.length, rows: max(1, min(cases.length, 6)), cell: cell).build(
    [
      for (final c in cases)
        for (final t in times) (c, t),
    ],
    (entry) async => (caption: '${entry.$1.name}  t=${entry.$2}', image: await _render(entry.$1, entry.$2), columns: [entry.$1.name, entry.$2]),
  );
}

/// The share of pixels that differ by more than [tolerance] on any channel
/// between two images of the same size, from 0 to 1. Images of different
/// sizes differ entirely.
Future<double> imageDifference(Image a, Image b, {int tolerance = 8}) async {
  if (a.width != b.width || a.height != b.height) {
    return 1;
  }
  final Uint8List pa = (await a.toByteData())!.buffer.asUint8List();
  final Uint8List pb = (await b.toByteData())!.buffer.asUint8List();
  var different = 0;
  for (var i = 0; i < pa.length; i += 4) {
    for (var k = 0; k < 4; k++) {
      if ((pa[i + k] - pb[i + k]).abs() > tolerance) {
        different++;
        break;
      }
    }
  }
  return pa.isEmpty ? 0 : different / (pa.length / 4);
}
