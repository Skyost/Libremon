import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/rendering.dart';
import 'package:libremon/tiled.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Ground projection round-trips fractional scales and retains visible neighbours', () {
    const p = Projection(Offset(36, -21), 1.5, 1.25);
    final Offset world = p.world(p.screen(-31, 51));
    expect(world, const Offset(-31, 51));
    expect(p.surface(0, 0, 20, 12), const Rect.fromLTWH(36, -21, 30, 15));
    expect(p.visibleWorld(const Size(600, 300)), const Rect.fromLTWH(-24, 16.8, 400, 240));
  });

  test('Disabled passes submit nothing, timing includes failures and depth is shared', () {
    final recorder = PictureRecorder();
    final view = FrameView(
      viewport: const Size(600, 300),
      projection: const Projection(Offset.zero, 1, .84),
      focus: Offset.zero,
      hour: 14,
      daylight: 1,
      time: 23,
    );
    final frame = FrameContext(view, Canvas(recorder), []);
    final ran = <String>[];
    final painted = <String>[];
    final pipeline = RenderPipeline<String>()..disabled.add('hidden');
    pipeline.onTiming = (key, elapsed) => ran.add(key);
    pipeline.execute(frame, 42, <RenderStep<String, int>>[
      ('tree', (f, y) => f.layers.add(y + 1.0, () => painted.add('tree'))),
      ('hidden', (f, y) => fail('disabled pass')),
      ('actor', (f, y) => f.layers.add(y.toDouble(), () => painted.add('actor'))),
      ('depth', (f, y) => f.layers.draw()),
    ]);
    expect(ran, ['tree', 'actor', 'depth']);
    expect(painted, ['actor', 'tree']);
    expect(() => pipeline.run('error', frame, 0, (f, y) => throw StateError('failed')), throwsStateError);
    expect(ran.last, 'error');
    recorder.endRecording().dispose();
  });

  test('The texture budget retains pinned maps and releases all layers of one victim', () {
    final released = <int>[];
    final cache = TileTextureCache<int, bool>(budget: 48, onRelease: released.add);
    final recorder = PictureRecorder();
    Canvas(recorder).drawColor(const Color(0xffffffff), BlendMode.src);
    final Picture picture = recorder.endRecording();
    cache.pinned.add(1);
    cache.store(1, false, picture.toImageSync(2, 2));
    cache.store(2, true, picture.toImageSync(2, 2));
    cache.store(2, false, picture.toImageSync(2, 2));
    final Map<int, Image> colour = cache.layer(false);
    cache.store(3, false, picture.toImageSync(2, 2));
    expect(released, [2]);
    expect(cache.bytes, 32);
    expect(cache.layer(true), isEmpty);
    expect(colour.keys, [1, 3]);
    cache.clear();
    expect(released, [2, 1, 3]);
    expect(colour, isEmpty);
    expect(cache.bytes, 0);
    picture.dispose();
  });

  test('Stamps and coupled material clips restore their targets on failure', () {
    final primary = PictureRecorder();
    final mask = PictureRecorder();
    final canvas = Canvas(primary);
    final materials = Canvas(mask);
    final pixels = PixelPainter(canvas);
    expect(() => pixels.stamp('item', 0, 0, 0, () => throw StateError('failed')), throwsStateError);
    expect(pixels.canvas, same(canvas));
    int calls = 0;
    for (int i = 0; i < 2; i++) {
      pixels.stamp('item', 0, i, 0, () => calls++);
    }
    expect(calls, 1);
    pixels.dispose();
    final ground = GroundPainter(canvas, materials: materials);
    final int before = canvas.getSaveCount();
    expect(() => ground.clipped(Path(), () => throw StateError('failed')), throwsStateError);
    expect(canvas.getSaveCount(), before);
    expect(materials.getSaveCount(), before);
    primary.endRecording().dispose();
    mask.endRecording().dispose();
  });
}
