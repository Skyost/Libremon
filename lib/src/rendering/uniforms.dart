import 'dart:ui';

/// Writes scalar uniforms in declaration order. Samplers use a separate index.
class Uniforms {
  /// Start at float zero in the supplied shader.
  Uniforms(this._shader);
  final FragmentShader _shader;
  int _next = 0;

  /// Write width and height.
  void setSize(Size size) {
    _shader.setFloat(_next++, size.width);
    _shader.setFloat(_next++, size.height);
  }

  /// Write horizontal and vertical coordinates.
  void setOffset(Offset offset) {
    _shader.setFloat(_next++, offset.dx);
    _shader.setFloat(_next++, offset.dy);
  }

  /// Append a contiguous group of floats.
  void setFloats(List<double> values) {
    for (final value in values) {
      _shader.setFloat(_next++, value);
    }
  }
}
