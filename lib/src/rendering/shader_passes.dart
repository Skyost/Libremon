import 'dart:ui';

import 'package:libremon/src/rendering/uniforms.dart';

/// Asset key of the bloom shader shipped with libremon.
const bloomShader = 'packages/libremon/shaders/post_processing/bloom.frag';

/// Loads fragment programs once and keeps a single shader instance per pass.
///
/// Every shader receives the destination rectangle as its first `vec4`
/// uniform, followed by [draw]'s data and, with an image, the image size.
class ShaderPasses<K extends Object> {
  /// Passes loaded from [assets].
  ShaderPasses(this.assets);

  /// Shader asset key of each pass.
  final Map<K, String> assets;

  /// Passes sampled with linear filtering, such as blurs.
  final Set<K> smooth = {};

  final _programs = <K, FragmentProgram>{};
  final _instances = <K, FragmentShader>{};
  final _ink = Paint()..isAntiAlias = false;

  /// Loads every shader.
  Future<void> load() => Future.wait(
    assets.entries.map((e) async => _programs[e.key] = await FragmentProgram.fromAsset(e.value)),
  );

  /// Flutter snapshots the uniform data at draw time, so reusing the
  /// instance is safe across several draws in one frame.
  FragmentShader bind(K pass, Rect r, List<double> data, [Image? image]) {
    final FragmentProgram? program = _programs[pass];
    if (program == null) {
      throw StateError('Shader pass $pass is not loaded');
    }
    final FragmentShader shader = _instances.putIfAbsent(pass, program.fragmentShader);
    final u = Uniforms(shader);
    u
      ..setOffset(r.topLeft)
      ..setSize(r.size)
      ..setFloats(data);
    if (image != null) {
      u.setFloats([image.width.toDouble(), image.height.toDouble()]);
      shader.setImageSampler(
        0,
        image,
        filterQuality: smooth.contains(pass) ? FilterQuality.low : FilterQuality.none,
      );
    }
    return shader;
  }

  /// Draws [pass] over [r] with [data] as uniforms after the size.
  void draw(Canvas canvas, K pass, Rect r, List<double> data, {Image? image, Rect? bounds}) {
    if (r.isEmpty) {
      return;
    }
    canvas.drawRect(
      bounds ?? r,
      _ink..shader = bind(pass, r, data, image),
    );
  }

  /// Releases the shaders.
  void dispose() {
    for (final FragmentShader shader in _instances.values) {
      shader.dispose();
    }
    _instances.clear();
    _programs.clear();
  }
}
