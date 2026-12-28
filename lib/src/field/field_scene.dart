import 'dart:math';
import 'dart:ui';

import 'package:libremon/src/field/layers.dart';
import 'package:libremon/src/field/occlusion.dart';
import 'package:libremon/src/field/placement.dart';

/// A depth queue that lets characters show through the scenery in front
/// of them.
///
/// Register everything for a frame with [actor] and [scenery], then call
/// [draw]. Actors are painted in depth order and remembered. When an
/// object that is not [Cover.opaque] is painted over one of them, the
/// part of the actor that should stay visible is cut out of the object,
/// with soft bands taken from [Occlusion].
///
/// All rectangles are in the coordinates of [canvas].
class FieldScene {
  /// A scene drawn on [canvas], showing characters through scenery at [cutoutOpacity].
  FieldScene(this.canvas, {this.cutoutOpacity = .92, this.mask});

  /// Where the scene is drawn.
  final Canvas canvas;

  /// How much of an occluding object is removed over an actor.
  final double cutoutOpacity;

  /// Another canvas that receives the same cutouts, such as a depth mask.
  final Canvas? mask;

  final _layers = FieldLayers();
  final _silhouettes = <({Image sprite, Rect src, Rect dst})>[];

  /// Draws a character sprite and remembers its silhouette.
  void actor(
    double depth,
    Image sprite,
    Rect src,
    Rect dst, {
    int level = 0,
    FieldOrder order = FieldOrder.resident,
    Paint? paint,
    void Function()? extra,
  }) {
    _layers.add(
      depth,
      () {
        canvas.drawImageRect(sprite, src, dst, paint ?? _ink);
        extra?.call();
        _silhouettes.add((sprite: sprite, src: src, dst: dst));
      },
      level: level,
      tie: order,
    );
  }

  /// Draws a piece of scenery covering [bounds].
  void scenery(
    double depth,
    Rect bounds,
    void Function() paint, {
    Cover cover = Cover.opaque,
    double opaqueBase = 0,
    int level = 0,
    FieldOrder order = FieldOrder.scenery,
  }) {
    _layers.add(
      depth,
      () {
        if (cover == Cover.opaque) {
          paint();
        } else {
          _foreground(bounds, paint, cover, opaqueBase);
        }
      },
      level: level,
      tie: order,
    );
  }

  /// Draws a [FieldObject] whose painter receives its screen [bounds].
  void object(FieldObject obj, Rect bounds, void Function() paint) => scenery(
    obj.depth,
    bounds,
    paint,
    cover: obj.shape.cover,
    opaqueBase: obj.shape.opaqueBase * bounds.height / max(1, obj.shape.height),
    level: obj.level,
  );

  /// Draws anything else, such as an effect or a shadow, in depth order.
  void add(
    double depth,
    void Function() paint, {
    int level = 0,
    FieldOrder order = FieldOrder.scenery,
  }) => _layers.add(depth, paint, level: level, tie: order);

  /// Draws everything added, back to front, then clears the queue.
  void draw() {
    try {
      _layers.draw();
    } finally {
      _silhouettes.clear();
    }
  }

  static final _ink = Paint()
    ..filterQuality = FilterQuality.none
    ..isAntiAlias = false;

  final _foregroundPainter = ForegroundPainter();

  void _foreground(Rect bounds, void Function() paint, Cover cover, double opaqueBase) {
    _foregroundPainter.draw(canvas, bounds, paint, _silhouettes, cover, mask: mask, opacity: cutoutOpacity, opaqueBase: opaqueBase);
  }
}

/// One pose in the colour and depth passes.
typedef ActorSilhouette = ({Image sprite, Rect src, Rect dst});

/// Reveals faces behind scenery, applying identical cuts to colour and depth.
/// Keep one painter per scene to reuse its brushes between frames.
class ForegroundPainter {
  final _layer = Paint();
  final _cutout = Paint()
    ..filterQuality = FilterQuality.none
    ..blendMode = BlendMode.dstOut;
  final _fade = Paint()..blendMode = BlendMode.dstOut;

  /// Draws [paint] once. A [passage] exposes the whole actor when the feet
  /// are inside. [onReveal] receives each visible band once for inspectors.
  void draw(
    Canvas canvas,
    Rect bounds,
    void Function() paint,
    List<ActorSilhouette> actors,
    Cover cover, {
    Canvas? mask,
    double opacity = 1,
    double opaqueBase = 0,
    double maxRadius = double.infinity,
    double? fadeHeight,
    double fadeInset = 0,
    bool Function(Offset)? passage,
    void Function(Image, Rect, Rect, Rect, int)? onReveal,
  }) {
    final reveal = opaqueBase == 0 ? bounds : Rect.fromLTRB(bounds.left, bounds.top, bounds.right, bounds.bottom - opaqueBase);
    if (cover == Cover.opaque || !actors.any((a) => a.dst.overlaps(reveal))) {
      paint();
      return;
    }
    canvas.saveLayer(bounds, _layer);
    mask?.saveLayer(bounds, _layer);
    try {
      paint();
      if (opaqueBase > 0) {
        canvas.clipRect(reveal, doAntiAlias: false);
        mask?.clipRect(reveal, doAntiAlias: false);
      }
      final List<(int, int, int)> bands = switch (cover) {
        Cover.roof => Occlusion.roof,
        Cover.lantern => Occlusion.lantern,
        Cover.pole => Occlusion.pole,
        _ => Occlusion.foliage,
      };
      void erase(Image sprite, Rect src, Rect dst, int alpha) {
        onReveal?.call(sprite, src, dst, reveal, alpha);
        _cutout.color = Color.fromARGB(alpha, 255, 255, 255);
        canvas.drawImageRect(sprite, src, dst, _cutout);
        mask?.drawImageRect(sprite, src, dst, _cutout);
      }

      for (final ActorSilhouette a in actors) {
        if (!a.dst.overlaps(reveal)) {
          continue;
        }
        if (passage != null) {
          if (passage(a.dst.bottomCenter)) {
            erase(a.sprite, a.src, a.dst, 255);
          }
          continue;
        }
        if (cover == Cover.roof || cover == Cover.lantern) {
          final lantern = cover == Cover.lantern;
          final Offset center = a.dst.topCenter.translate(0, a.dst.height * (lantern ? .5 : .32));
          final double radius = min(maxRadius, a.dst.height * (lantern ? .5 : .39));
          final double weight = ((bounds.bottom - a.dst.bottom) / (fadeHeight ?? a.dst.height * .6)).clamp(0.0, 1.0);
          _fade.shader = Gradient.radial(
            center,
            radius,
            [
              Color.fromRGBO(255, 255, 255, (lantern ? .78 : .63) * weight),
              Color.fromRGBO(255, 255, 255, (lantern ? .67 : .45) * weight),
              const Color(0x00ffffff),
            ],
            const [0, .48, 1],
          );
          void fade(Canvas c) {
            if (fadeInset > 0) {
              c.save();
              c.clipRect(Rect.fromLTRB(bounds.left, bounds.top, bounds.right, bounds.bottom - fadeInset));
            }
            c.drawCircle(center, radius, _fade);
            if (fadeInset > 0) {
              c.restore();
            }
          }

          fade(canvas);
          if (mask != null) {
            fade(mask);
          }
        }
        for (final (start, end, alpha) in bands) {
          erase(a.sprite, Occlusion.band(a.src, start, end), Occlusion.band(a.dst, start, end), (alpha * opacity).round());
        }
      }
    } finally {
      canvas.restore();
      mask?.restore();
    }
  }
}
