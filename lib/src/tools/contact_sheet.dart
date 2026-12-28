import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/painting.dart';

/// One picture of a [ContactSheet], with its caption and the columns of
/// its row in the index.
typedef SheetEntry = ({String caption, Image image, List<Object?> columns});

/// One page of a [ContactSheet]: a PNG and its rows in the CSV index.
typedef SheetPage = ({int number, Uint8List png, List<List<Object?>> rows});

/// Lays out many pictures on numbered pages with captions, for a visual
/// review of every map of a game, or every frame of an effect.
///
/// The PNG files and the CSV index are returned, not written, so a tool
/// can store them anywhere.
class ContactSheet {
  /// Pages of [columns] × [rows] cells of [cell] logical pixels each, with
  /// a caption strip [label] pixels high under each picture.
  const ContactSheet({
    this.columns = 4,
    this.rows = 4,
    this.cell = const Size(384, 222),
    this.label = 25,
    this.background = const Color(0xff141e2e),
    this.captionStyle = const TextStyle(color: Color(0xffe6eefb), fontSize: 14),
  });

  /// Pictures per row.
  final int columns;

  /// Rows per page.
  final int rows;

  /// The size of each picture.
  final Size cell;

  /// The height of the caption under each picture.
  final double label;

  /// The colour behind the pictures.
  final Color background;

  /// The style of the captions.
  final TextStyle captionStyle;

  /// Pictures per page.
  int get perPage => columns * rows;

  /// The size of a page in pixels.
  Size get pageSize => Size(columns * cell.width, rows * (cell.height + label));

  /// Renders the pages. [render] makes the picture of each item, which the
  /// sheet disposes once drawn. Pictures keep their aspect ratio.
  Future<List<SheetPage>> build<T>(Iterable<T> items, Future<SheetEntry> Function(T item) render) => pages(items, render).toList();

  /// Yields one page at a time so an exporter can write it and release its
  /// PNG before rendering the next page of a large atlas.
  Stream<SheetPage> pages<T>(Iterable<T> items, Future<SheetEntry> Function(T item) render) async* {
    final List<T> list = items.toList();
    for (var start = 0; start < list.length; start += perPage) {
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder)..drawColor(background, BlendMode.src);
      final rows = <List<Object?>>[];
      final int number = 1 + start ~/ perPage;
      for (final (i, item) in list.skip(start).take(perPage).indexed) {
        final SheetEntry entry = await render(item);
        final origin = Offset(i % columns * cell.width, i ~/ columns * (cell.height + label));
        final source = Size(entry.image.width.toDouble(), entry.image.height.toDouble());
        final Size fit = applyBoxFit(BoxFit.contain, source, Size(cell.width - 2, cell.height - 2)).destination;
        canvas.drawImageRect(entry.image, Offset.zero & source, Alignment.center.inscribe(fit, origin & cell), Paint()..filterQuality = FilterQuality.none);
        entry.image.dispose();
        final caption = TextPainter(
          textDirection: TextDirection.ltr,
          maxLines: 1,
          ellipsis: '…',
          text: TextSpan(text: entry.caption, style: captionStyle),
        )..layout(maxWidth: cell.width - 8);
        caption.paint(canvas, origin.translate(4, cell.height + 2));
        caption.dispose();
        rows.add([number, i + 1, entry.caption, ...entry.columns]);
      }
      final Picture picture = recorder.endRecording();
      final Image image = await picture.toImage(pageSize.width.ceil(), pageSize.height.ceil());
      final ByteData? data = await image.toByteData(format: ImageByteFormat.png);
      image.dispose();
      picture.dispose();
      yield (number: number, png: data!.buffer.asUint8List(), rows: rows);
    }
  }
}

/// Formats [rows] as CSV, quoting where needed, under [header].
String toCsv(List<String> header, Iterable<List<Object?>> rows) {
  String cell(Object? v) {
    final s = '${v ?? ''}';
    return s.contains(RegExp('[",\n]')) ? '"${s.replaceAll('"', '""')}"' : s;
  }

  return [
    header.map(cell).join(','),
    for (final r in rows) r.map(cell).join(','),
  ].join('\n');
}

/// Renders a [paint] callback to an image of [size] logical pixels at
/// [pixelRatio], for a contact sheet or a probe.
Future<Image> renderToImage(Size size, void Function(Canvas canvas, Size size) paint, {double pixelRatio = 1}) async {
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder)..scale(pixelRatio);
  paint(canvas, size);
  final Picture picture = recorder.endRecording();
  final Image image = await picture.toImage((size.width * pixelRatio).ceil(), (size.height * pixelRatio).ceil());
  picture.dispose();
  return image;
}
