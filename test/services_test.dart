import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/libremon.dart';

void main() {
  test('The last press wins and a short tap only turns', () {
    final buffer = DirectionBuffer<int>();
    buffer.press(1, facing: 1);
    buffer.press(2, facing: 1);
    expect(buffer.consume(1), (direction: 2, turnOnly: true));
    expect(buffer.advance(.11), isTrue);
    expect(buffer.advance(.11), isFalse);
    buffer.held.remove(2);
    expect(buffer.consume(2), (direction: 1, turnOnly: false));
    buffer.press(2, facing: 1);
    buffer.held.clear();
    buffer.advance(.2);
    expect(buffer.consume(1), (direction: 2, turnOnly: true));
    buffer.clear();
    expect(buffer.consume(1), isNull);
  });

  test('A turn waits for its delay before the first step, even when read on every frame', () {
    final buffer = DirectionBuffer<int>()..press(2, facing: 1);
    expect(buffer.consume(1), (direction: 2, turnOnly: true));
    expect(buffer.consume(2), isNull);
    buffer.advance(.05);
    expect(buffer.consume(2), isNull);
    expect(buffer.advance(.06), isTrue);
    expect(buffer.consume(2), (direction: 2, turnOnly: false));
  });

  test('A second press or another held key does not wait for the turn', () {
    final buffer = DirectionBuffer<int>()..press(2, facing: 1);
    buffer.consume(1);
    buffer.held.remove(2);
    expect(buffer.consume(2), isNull);
    buffer.press(2, facing: 2);
    expect(buffer.consume(2), (direction: 2, turnOnly: false));
    buffer
      ..clear()
      ..press(1, facing: 1)
      ..press(2, facing: 1)
      ..held.remove(2);
    expect(buffer.consume(1), (direction: 1, turnOnly: false));
  });

  test('A rejected import keeps the last valid save and never writes', () {
    final writes = <String>[];
    const codec = SaveCodec(2);
    final slot = SaveSlot(codec, write: writes.add)..commit({'money': 40});
    for (final bad in ['[]', '{}', '{"version":3}', 'x']) {
      expect(() => slot.accept(bad, codec.decode), throwsFormatException);
      expect(slot.raw, writes.single);
      expect(slot.invalid, isTrue);
    }
    slot.accept(codec.encode({'money': 10}), codec.decode);
    expect(codec.decode(slot.raw!)['money'], 10);
    expect(slot.invalid, isFalse);
    expect(writes, hasLength(1));
    expect(() => slot.commit({'version': 1}), throwsArgumentError);
  });

  test('A superseded cue never starts and resuming keeps the track', () async {
    final started = Completer<void>();
    final wait = Completer<void>();
    final log = <String>[];
    final player = PlaybackQueue<String>(
      load: (cue, previous) async {
        log.add(cue);
        if (cue == 'A') {
          started.complete();
          await wait.future;
        }
      },
      mix: (cue, mood) async => log.add('$cue:$mood'),
      pause: () async => log.add('pause'),
      resume: () async => log.add('resume'),
      release: () async => log.add('release'),
      onError: (_, error) => fail(error.toString()),
    );
    player.select('A');
    await started.future;
    player.select('B');
    player.select('C', mood: 2);
    wait.complete();
    await player.settled;
    player.select(null);
    await player.settled;
    player.select('C', mood: 1);
    await player.settled;
    await player.dispose();
    await player.dispose();
    expect(log, ['A', 'C', 'C:2', 'resume', 'pause', 'C:1', 'resume', 'release']);
  });

  test('A failed load allows the same request again', () async {
    var attempts = 0;
    var errors = 0;
    var played = 0;
    final player = PlaybackQueue<String>(
      load: (_, _) async {
        if (++attempts == 1) {
          throw StateError('failed');
        }
      },
      pause: () async {},
      resume: () async => played++,
      release: () async {},
      onError: (_, _) => errors++,
    );
    player.select('A');
    await player.settled;
    player.select('A');
    await player.settled;
    expect((attempts, errors, played), (2, 1, 1));
    await player.dispose();
  });
}
