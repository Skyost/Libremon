import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// Reveals a message character by character, a page at a time.
///
/// Page breaks stay stable while a line is being revealed. A change of
/// width or style reflows from the first unread page, including during a
/// window resize. Prefer sentences and clauses on the last available line.
/// Keep a few words together on the final page whenever they fit.
class TextReveal extends ChangeNotifier {
  /// Reveals text at a speed in letters per second.
  TextReveal({
    this.linesPerPage = 2,
    this.sentencePause = .085,
    this.clausePause = .04,
    RegExp? abbreviations,
  }) : abbreviations = abbreviations ?? RegExp(r'\b(?:Prof|Pr|Dr|Mr|Mrs|Ms|M|Mme|Mlle|N|Lv|St)\.$', caseSensitive: false);

  /// Lines that fit in the box.
  final int linesPerPage;

  /// Extra seconds after `.`, `?`, `!` and `…`, and after `,`.
  final double sentencePause;

  /// Extra seconds after `,`.
  final double clausePause;

  /// Matches an abbreviation at the end of a string. A page never ends on one.
  final RegExp abbreviations;

  static final _pause = RegExp(
    r'''([.!?…]+|[,;:])(?:\u00a0?[»”’"')\]])*(?=\s|$)|[。！？、，；：]+[」』】）]*''',
  );
  static final _word = RegExp(r'[^ \t\n]+');

  /// The whole message.
  String text = '';

  /// Characters revealed per second. Zero shows each page at once.
  int rate = 36;

  /// Where the current page starts.
  int start = 0;

  /// Where the current page ends.
  int end = 0;

  /// How many characters are shown.
  int shown = 0;

  /// Seconds since the last character appeared.
  double elapsed = 0;
  double _wait = 0;
  int _layoutStart = -1;
  double _width = 0;
  TextStyle? _style;
  TextDirection? _direction;

  /// Whether the current page is fully shown.
  bool get complete => shown >= end;

  /// Whether more pages follow the current one.
  bool get hasMore => end < text.length;

  /// Three-frame animation index for a "continue" arrow.
  int get cursor => (elapsed * 5).floor() % 3;

  /// The text shown on the current page.
  String get visible => text.substring(start, shown);

  /// The rest of the page. Draw it transparent to keep the layout stable.
  String get hidden => text.substring(shown, end);

  /// Starts a new message. Pass [rate] from the text speed setting.
  void show(String message, {int? rate}) {
    text = message;
    if (rate != null) {
      this.rate = rate;
    }
    start = shown = end = 0;
    _layoutStart = -1;
    _wait = elapsed = 0;
    notifyListeners();
  }

  /// Computes the current page for a text box of [width]. Call it from the
  /// widget's build method: it does nothing unless the layout changed.
  void layout(TextStyle style, double width, {TextDirection direction = TextDirection.ltr}) {
    if (_layoutStart == start && _width == width && _style == style && _direction == direction) {
      return;
    }
    _layoutStart = start;
    _width = width;
    _style = style;
    _direction = direction;
    final String tail = text.substring(start);
    final painter = TextPainter(
      text: TextSpan(text: tail, style: style),
      textDirection: direction,
    )..layout(maxWidth: width);
    final List<LineMetrics> metrics = painter.computeLineMetrics();
    if (metrics.length > linesPerPage) {
      int lineStart(LineMetrics line) {
        final middle = Offset(line.left + line.width / 2, line.baseline - line.ascent / 2);
        return painter.getLineBoundary(painter.getPositionForOffset(middle)).start;
      }

      final int limit = lineStart(metrics[linesPerPage]);
      final int lastLineStart = lineStart(metrics[linesPerPage - 1]);
      end = start + pageBreak(tail, limit, lastLineStart: lastLineStart);
    } else {
      end = text.length;
    }
    painter.dispose();
    shown = rate == 0 ? end : shown.clamp(start, end);
  }

  /// Choose a break within the measured final line, backing up farther only
  /// when a short remainder would otherwise be stranded on its own page.
  @visibleForTesting
  int pageBreak(String tail, int limit, {int lastLineStart = 0}) {
    final String page = tail.substring(0, limit);
    final int rest = _word.allMatches(tail, limit).take(3).length;
    var fallback = limit;
    if (rest < 3 || abbreviations.hasMatch(page.trimRight())) {
      final List<RegExpMatch> words = _word.allMatches(page).toList();
      int keep = words.length;
      for (int needed = 3 - rest; needed > 0 && keep > 2; needed--) {
        keep--;
        fallback = words[keep].start;
      }
      while (keep > 1 && abbreviations.hasMatch(page.substring(0, fallback).trimRight())) {
        keep--;
        fallback = words[keep].start;
      }
    }
    // A newline uses a line, not a whole page. Keep the next line available
    // even when a short sentence or an explicit break ends the first one.
    final int hard = page.lastIndexOf('\n');
    if (hard >= lastLineStart && hard < fallback) {
      return hard + 1;
    }
    int? sentence;
    int? clause;
    for (final RegExpMatch mark in _pause.allMatches(page, lastLineStart)) {
      if (mark.end > fallback) {
        break;
      }
      if ((mark.end - lastLineStart) * 3 < limit - lastLineStart) {
        continue;
      }
      if (mark[1] == '.' && abbreviations.hasMatch(page.substring(0, mark.end))) {
        continue;
      }
      int cut = mark.end;
      while (cut < limit && page[cut] == ' ') {
        cut++;
      }
      if (',;:、，；：'.contains(page[mark.start])) {
        clause = cut;
      } else {
        sentence = cut;
      }
    }
    return sentence ?? clause ?? fallback;
  }

  /// Reveals more characters, [dt] seconds later.
  void tick(double dt) {
    final int frame = cursor;
    elapsed += dt;
    if (complete) {
      if (frame != cursor) {
        notifyListeners();
      }
      return;
    }
    _wait -= dt;
    final int previous = shown;
    while (_wait <= 0 && !complete) {
      final String glyph = text[shown++];
      _wait += 1 / rate;
      if ('.?!…。！？'.contains(glyph)) {
        _wait += sentencePause;
      }
      if (',、，'.contains(glyph)) {
        _wait += clausePause;
      }
    }
    if (shown != previous) {
      notifyListeners();
    }
  }

  /// Completes the page, or turns to the next one. Returns false on the
  /// last complete page, so the caller can close the message.
  bool advance() {
    if (!complete) {
      shown = end;
    } else if (hasMore) {
      start = shown = end;
      _wait = 0;
    } else {
      return false;
    }
    notifyListeners();
    return true;
  }
}
