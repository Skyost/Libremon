import 'dart:math';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/libremon.dart';

void main() {
  test('Text reveal pauses on punctuation and turns pages', () {
    final reveal = TextReveal()..show('Hi. Go', rate: 10);
    reveal.layout(const TextStyle(fontSize: 10), 1000);
    expect(reveal.end, 6);
    reveal.tick(.25);
    expect(reveal.visible, 'Hi.', reason: 'three characters in 0.25 s');
    reveal.tick(.1);
    expect(reveal.visible, 'Hi.', reason: 'a sentence adds a pause');
    reveal.tick(.2);
    expect(reveal.complete, isFalse);
    expect(reveal.advance(), isTrue);
    expect(reveal.complete, isTrue);
    expect(reveal.advance(), isFalse);
  });

  test('Pages prefer sentences and never end on an abbreviation', () {
    final reveal = TextReveal();
    const text = 'Hello there. Meet Dr. Oakwood at the lab today, please.';
    expect(reveal.pageBreak(text, 30), 13);
    expect(reveal.pageBreak('We will ask Dr. Smith about it later on.', 15), 12);
    expect(reveal.pageBreak('One\nTwo three four', 10), 4);
  });

  test('A line break uses one row and a short ending borrows words from the preceding row', () {
    const style = TextStyle(fontSize: 10);
    final reveal = TextReveal()..show('Hello.\nWe meet at the gate.\nTonight!', rate: 0);
    addTearDown(reveal.dispose);
    reveal.layout(style, 240);
    expect(reveal.visible, 'Hello.\nWe meet at ');
    expect(reveal.advance(), isTrue);
    reveal.layout(style, 240);
    expect(reveal.visible, 'the gate.\nTonight!');
    expect(reveal.advance(), isFalse);
  });

  test('Moving a break back to avoid a lone word also keeps the title with the name', () {
    const text = 'We should call Dr. Smith at once.';
    final reveal = TextReveal();
    addTearDown(reveal.dispose);
    final int end = reveal.pageBreak(text, text.indexOf('once.'), lastLineStart: text.indexOf('Dr.'));
    expect(text.substring(end), 'Dr. Smith at once.');
  });

  test('Narrow boxes split long text into several pages', () {
    final reveal = TextReveal()..show('word ' * 40, rate: 0);
    reveal.layout(const TextStyle(fontSize: 10), 80);
    expect(reveal.hasMore, isTrue);
    expect(reveal.complete, isTrue, reason: 'instant speed');
    final int first = reveal.end;
    reveal.advance();
    reveal.layout(const TextStyle(fontSize: 10), 80);
    expect(reveal.start, first);
  });

  test('Typography helpers', () {
    expect(frenchSpacing('Oui ! « Bien »'), 'Oui\u00a0! «\u00a0Bien\u00a0»');
    expect(withoutSpeakerLabel('ÉLODIE: Salut\nÉlodie : Re', 'Elodie'), 'Salut\nRe');
    expect(withoutSpeakerLabel('Bob: hi', 'Alice'), 'Bob: hi');
  });

  test('Autotiling counts corners only between connected sides', () {
    final Set<Point<int>> water = {const Cell(1, 1), const Cell(2, 1), const Cell(1, 2), const Cell(2, 2)};
    final int mask = terrainMask(const Cell(1, 1), water.contains);
    expect(mask & 0xf, (1 << Facing.down.index) | (1 << Facing.right.index));
    expect(mask >> 4, 8, reason: 'only the down-right corner');
    expect(terrainMask(const Cell(0, 0), water.contains), 0);
  });

  test('Seams work in both directions with a shift', () {
    final links = MapLinks<String>(
      {'town': (10, 8), 'route': (6, 20)},
      [(from: 'town', side: Facing.up, low: 2, high: 5, to: 'route', shift: -2)],
    );
    expect(links.crossing('town', const Cell(3, 0), Facing.up), ('route', const Cell(1, 19)));
    expect(links.crossing('route', const Cell(1, 19), Facing.down), ('town', const Cell(3, 0)));
    expect(links.crossing('town', const Cell(8, 0), Facing.up), isNull);
    expect(links.crossing('town', const Cell(3, 1), Facing.up), isNull);
    final Seam<String> seam = links.boundaries('town').single;
    expect(links.borderPairs('town', seam), contains((const Cell(3, 0), const Cell(1, 19))));
  });

  test('Arrivals step away from the edge when they can', () {
    expect(defaultArrival(const Cell(4, 7), 10, 8, (_) => true), (const Cell(4, 6), Facing.up));
    expect(defaultArrival(const Cell(0, 3), 10, 8, (_) => false), (const Cell(0, 3), Facing.right));
  });

  test('Walk cycles alternate feet and return to neutral', () {
    const cycle = WalkCycle();
    expect(cycle.frame(Facing.left), 8);
    expect(cycle.frame(Facing.left, progress: .5), 11);
    expect(cycle.frame(Facing.left, progress: .5, alternate: true), 9);
    expect(cycle.frame(Facing.up, progress: .5, running: true), 19);
    expect(cycle.frame(Facing.up, progress: .05), 0);
    expect(cycle.hopFrame(Facing.right, .5), 7);
    expect(heading(const Cell(0, 0), const Cell(0, -1), Facing.down), Facing.up);
  });

  test('Emotes pop in and out', () {
    expect(emotePop(0), 0);
    expect(emotePop(1), 1);
    expect(emotePop(2.65), closeTo(0, 1e-9));
    expect(EmoteGlyph.exclamation.rows, hasLength(7));
  });
}
