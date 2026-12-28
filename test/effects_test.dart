import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/libremon.dart';

enum _Element { fire, water, stone }

void main() {
  test('Elements without a style fall back to the default burst', () {
    const palette = ElementPalette<_Element>({
      _Element.fire: ElementStyle(Color(0xffff0000), motif: EnergyMotif.flame),
    });
    expect(palette[_Element.fire].motif, EnergyMotif.flame);
    expect(palette[_Element.water].motif, EnergyMotif.burst);
    expect(palette[_Element.stone].color, const Color(0xffffffff));
  });

  test('Motif indices match the energy shader', () {
    expect(EnergyMotif.values.map((m) => m.name), [
      'burst',
      'flame',
      'wave',
      'lightning',
      'ripples',
      'haze',
      'frost',
      'bubbles',
      'quake',
      'stream',
    ]);
  });

  test('Every effect pass names a shader of the package', () {
    for (final EffectPass pass in EffectPass.values) {
      expect(pass.asset, startsWith('packages/libremon/shaders/'));
      expect(pass.asset, endsWith('.frag'));
    }
    expect(EffectPass.bloom.asset, bloomShader);
  });

  test('The breeze is smooth and bounded', () {
    for (var t = 0.0; t < 10; t += .37) {
      expect(breeze(t, 120, 40).abs(), lessThanOrEqualTo(1.5));
    }
    expect((breeze(1, 100, 100) - breeze(1, 101, 100)).abs(), lessThan(.05));
  });
}
