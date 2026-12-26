import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:trips/theme/trips_theme.dart';

/// La matière du site : découpe à la main, grain, épaisseur, ombre portée.
///
/// Tout ce qui se pose à l'écran passe par ici, pour que chaque feuille soit
/// coupée avec les mêmes ciseaux et éclairée par la même lampe.

/// Bruit déterministe dans [-1, 1]. Une feuille garde ainsi toujours la même
/// découpe, d'une image à l'autre.
double paperNoise(int seed, int index) {
  final value = math.sin(seed * 12.9898 + index * 78.233 + 4.1) * 43758.5453;
  return (value - value.floorToDouble()) * 2 - 1;
}

// -----------------------------------------------------------------------------
// Découpe
// -----------------------------------------------------------------------------

/// Rectangle coupé aux ciseaux : bords presque droits, coins irréguliers.
Path cutPaperPath(
  Rect rect, {
  BorderRadius borderRadius = BorderRadius.zero,
  int seed = 1,
  double wobble = 1.4,
  double step = 120,
}) {
  if (rect.isEmpty) return Path()..addRect(rect);
  final amplitude = math.min(wobble, rect.shortestSide * .045);
  final limit = rect.shortestSide / 2;
  var index = 0;
  double next() => paperNoise(seed, index++);
  double corner(Radius radius) =>
      math.min(radius.x * (1 + .24 * next()), limit).clamp(0.0, limit);

  final tl = corner(borderRadius.topLeft);
  final tr = corner(borderRadius.topRight);
  final br = corner(borderRadius.bottomRight);
  final bl = corner(borderRadius.bottomLeft);
  Offset shake(double x, double y) =>
      Offset(x + next() * amplitude * .6, y + next() * amplitude * .6);

  final path = Path();
  void side(Offset from, Offset to, Offset normal) {
    final count = math.max(1, ((to - from).distance / step).round());
    var previous = from;
    for (var i = 1; i < count; i++) {
      final t = (i + next() * .2) / count;
      final point = Offset.lerp(from, to, t)! + normal * (next() * amplitude);
      final middle = Offset.lerp(previous, point, .5)!;
      path.quadraticBezierTo(previous.dx, previous.dy, middle.dx, middle.dy);
      previous = point;
    }
    path.quadraticBezierTo(previous.dx, previous.dy, to.dx, to.dy);
  }

  final start = shake(rect.left + tl, rect.top);
  path.moveTo(start.dx, start.dy);
  final topEnd = shake(rect.right - tr, rect.top);
  side(start, topEnd, const Offset(0, 1));
  final rightStart = shake(rect.right, rect.top + tr);
  path.quadraticBezierTo(rect.right, rect.top, rightStart.dx, rightStart.dy);
  final rightEnd = shake(rect.right, rect.bottom - br);
  side(rightStart, rightEnd, const Offset(1, 0));
  final bottomStart = shake(rect.right - br, rect.bottom);
  path.quadraticBezierTo(
    rect.right,
    rect.bottom,
    bottomStart.dx,
    bottomStart.dy,
  );
  final bottomEnd = shake(rect.left + bl, rect.bottom);
  side(bottomStart, bottomEnd, const Offset(0, 1));
  final leftStart = shake(rect.left, rect.bottom - bl);
  path.quadraticBezierTo(rect.left, rect.bottom, leftStart.dx, leftStart.dy);
  final leftEnd = shake(rect.left, rect.top + tl);
  side(leftStart, leftEnd, const Offset(1, 0));
  path.quadraticBezierTo(rect.left, rect.top, start.dx, start.dy);
  return path..close();
}

/// Disque découpé : on sent les petits à-coups des lames.
Path cutPaperCircle(
  Offset center,
  double radius, {
  int seed = 1,
  double wobble = .03,
  int points = 18,
}) {
  final vertices = [
    for (var i = 0; i < points; i++)
      center +
          Offset.fromDirection(
            i * 2 * math.pi / points,
            radius * (1 + wobble * paperNoise(seed, i)),
          ),
  ];
  return smoothClosedPath(vertices);
}

/// Courbe fermée passant entre les points : la silhouette d'une forme coupée
/// en tournant la feuille.
Path smoothClosedPath(List<Offset> points) {
  final path = Path();
  final first = Offset.lerp(points.last, points.first, .5)!;
  path.moveTo(first.dx, first.dy);
  for (var i = 0; i < points.length; i++) {
    final point = points[i];
    final middle = Offset.lerp(point, points[(i + 1) % points.length], .5)!;
    path.quadraticBezierTo(point.dx, point.dy, middle.dx, middle.dy);
  }
  return path..close();
}

/// Polygone aux arêtes nettes, coupé au cutter.
Path cutPolygon(List<Offset> points, {int seed = 1, double wobble = 0}) {
  final path = Path();
  for (var i = 0; i < points.length; i++) {
    final point =
        points[i] +
        Offset(
          paperNoise(seed, i * 2) * wobble,
          paperNoise(seed, i * 2 + 1) * wobble,
        );
    i == 0 ? path.moveTo(point.dx, point.dy) : path.lineTo(point.dx, point.dy);
  }
  return path..close();
}

/// Points d'un bord déchiré, de gauche à droite.
List<Offset> tornEdge({
  required double width,
  required double y,
  int seed = 1,
  double amplitude = 7,
  double step = 11,
}) {
  final count = math.max(2, (width / step).ceil());
  return [
    for (var i = 0; i <= count; i++)
      Offset(
        width * i / count,
        y +
            amplitude *
                (.55 * math.sin(i * .37 + seed * 1.7) +
                    .3 * math.sin(i * .93 + seed * .6) +
                    .45 * paperNoise(seed, i)),
      ),
  ];
}

// -----------------------------------------------------------------------------
// Grain
// -----------------------------------------------------------------------------

/// Grain de papier : une tuile de 256 px répétée, calculée une seule fois.
abstract final class PaperGrain {
  static const _size = 256;
  static ui.Image? _tile;
  static ui.Shader? _shader;

  static ui.Shader get shader => _shader ??= ui.ImageShader(
    _tile ??= _buildTile(),
    TileMode.repeated,
    TileMode.repeated,
    (Matrix4.identity()..scaleByDouble(.62, .62, 1, 1)).storage,
  );

  static void paint(Canvas canvas, Path path, {double strength = 1}) {
    if (strength <= 0) return;
    canvas.drawPath(
      path,
      Paint()
        ..shader = shader
        ..color = Color.fromRGBO(0, 0, 0, strength.clamp(0, 1)),
    );
  }

  static ui.Image _buildTile() {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, _size.toDouble(), _size.toDouble()),
    );
    final random = math.Random(7);
    const buckets = 5;
    for (var tone = 0; tone < 2; tone++) {
      final base = tone == 0
          ? const Color(0xFF1C2216)
          : const Color(0xFFFFFFFF);
      for (var bucket = 1; bucket <= buckets; bucket++) {
        canvas.drawPoints(
          ui.PointMode.points,
          [
            for (var i = 0; i < 3600; i++)
              Offset(random.nextInt(_size) + .5, random.nextInt(_size) + .5),
          ],
          // Un point couvre un pixel exact : le lisser ne change rien à
          // l'image et coûtait un quart de seconde à l'ouverture.
          Paint()
            ..isAntiAlias = false
            ..strokeWidth = 1
            ..color = base.withValues(
              alpha: bucket * (tone == 0 ? .011 : .022),
            ),
        );
      }
      // Les fibres : de courts filaments, répétés pour que la tuile raccorde.
      // Une fibre fait 18 px au plus : on ignore ses copies hors de la tuile,
      // qui prenaient l'essentiel du temps sans rien dessiner.
      final visible = (Offset.zero & const Size.square(_size * 1.0)).inflate(
        20,
      );
      final fibre = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8
        ..strokeCap = StrokeCap.round
        ..color = base.withValues(alpha: tone == 0 ? .045 : .11);
      for (var i = 0; i < 150; i++) {
        final start = Offset(
          random.nextDouble() * _size,
          random.nextDouble() * _size,
        );
        final angle = random.nextDouble() * math.pi * 2;
        final length = 5 + random.nextDouble() * 13;
        final bend = (random.nextDouble() - .5) * 1.2;
        for (final dx in [-_size, 0, _size]) {
          for (final dy in [-_size, 0, _size]) {
            final origin = start.translate(dx.toDouble(), dy.toDouble());
            if (!visible.contains(origin)) continue;
            final middle =
                origin + Offset.fromDirection(angle + bend, length * .5);
            final end = origin + Offset.fromDirection(angle, length);
            canvas.drawPath(
              Path()
                ..moveTo(origin.dx, origin.dy)
                ..quadraticBezierTo(middle.dx, middle.dy, end.dx, end.dy),
              fibre,
            );
          }
        }
      }
    }
    final picture = recorder.endRecording();
    final image = picture.toImageSync(_size, _size);
    picture.dispose();
    return image;
  }
}

// -----------------------------------------------------------------------------
// Peindre une pièce de papier
// -----------------------------------------------------------------------------

Color _shade(Color color, double amount) => amount >= 0
    ? Color.lerp(color, TripsColors.ink, amount)!
    : Color.lerp(color, const Color(0xFFFFFFFF), -amount)!;

/// Pose une pièce de papier : ombre, tranche, aplat, grain, arête éclairée.
///
/// [lift] est la hauteur de la pièce au-dessus de ce qu'elle recouvre, en
/// pixels : plus elle est haute, plus son ombre est longue et douce.
void paintPaper(
  Canvas canvas,
  Path path,
  Color color, {
  double lift = 3,
  double grain = 1,
  double thickness = 1,
  List<BoxShadow>? shadows,
  Shader? shader,
}) {
  if (shadows != null) {
    for (final shadow in shadows) {
      canvas.drawPath(path.shift(shadow.offset), shadow.toPaint());
    }
  } else if (lift > 0) {
    canvas
      ..drawPath(
        path.shift(Offset(.5 + lift * .12, .9 + lift * .2)),
        Paint()
          ..color = const Color(0x3D1C2216)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, .6 + lift * .12),
      )
      ..drawPath(
        path.shift(Offset(lift * .75, lift * 1.45)),
        Paint()
          ..color = const Color(0x2E1C2216)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, .8 + lift * .72),
      );
  }
  if (thickness > 0) {
    canvas.drawPath(
      path.shift(Offset(.55 * thickness, .95 * thickness)),
      Paint()..color = _shade(color, .2).withValues(alpha: color.a),
    );
  }
  canvas.drawPath(
    path,
    Paint()
      ..color = color
      ..shader = shader,
  );
  PaperGrain.paint(canvas, path, strength: grain * color.a);
  if (thickness > 0) {
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .9 * thickness
        ..color = _shade(color, -.62).withValues(alpha: .5 * color.a),
    );
  }
}

// -----------------------------------------------------------------------------
// Décoration : le remplaçant de BoxDecoration
// -----------------------------------------------------------------------------

/// Même usage que [BoxDecoration], mais la boîte est une feuille découpée.
class PaperBox extends Decoration {
  const PaperBox({
    this.color,
    this.image,
    this.border,
    this.borderRadius,
    this.boxShadow,
    this.gradient,
    this.shape = BoxShape.rectangle,
    this.seed = 0,
    this.wobble = 1.4,
    this.grain = 1,
  });

  final Color? color;
  final DecorationImage? image;
  final BoxBorder? border;
  final BorderRadiusGeometry? borderRadius;
  final List<BoxShadow>? boxShadow;
  final Gradient? gradient;
  final BoxShape shape;

  /// Change la découpe. À 0, elle est déduite de la taille de la feuille.
  final int seed;

  /// Amplitude des irrégularités de coupe, en pixels.
  final double wobble;
  final double grain;

  @override
  EdgeInsetsGeometry get padding => border?.dimensions ?? EdgeInsets.zero;

  @override
  bool get isComplex => boxShadow != null;

  Path outline(Rect rect, TextDirection? direction) {
    final usedSeed = seed != 0
        ? seed
        : 1 + (rect.width * 3 + rect.height * 7).round() % 997;
    if (shape == BoxShape.circle) {
      return cutPaperCircle(
        rect.center,
        rect.shortestSide / 2,
        seed: usedSeed,
        wobble: (wobble * .9 / rect.shortestSide).clamp(0, .035),
      );
    }
    return cutPaperPath(
      rect,
      borderRadius:
          borderRadius?.resolve(direction ?? TextDirection.ltr) ??
          BorderRadius.zero,
      seed: usedSeed,
      wobble: wobble,
    );
  }

  @override
  Path getClipPath(Rect rect, TextDirection textDirection) =>
      outline(rect, textDirection);

  @override
  bool hitTest(Size size, Offset position, {TextDirection? textDirection}) =>
      outline(Offset.zero & size, textDirection).contains(position);

  @override
  PaperBox? lerpFrom(Decoration? a, double t) {
    if (a == null) return _scale(t);
    return a is PaperBox ? lerp(a, this, t) : null;
  }

  @override
  PaperBox? lerpTo(Decoration? b, double t) {
    if (b == null) return _scale(1 - t);
    return b is PaperBox ? lerp(this, b, t) : null;
  }

  PaperBox _scale(double t) => PaperBox(
    color: Color.lerp(null, color, t),
    image: image,
    border: BoxBorder.lerp(null, border, t),
    borderRadius: borderRadius,
    boxShadow: BoxShadow.lerpList(null, boxShadow, t),
    gradient: gradient?.scale(t),
    shape: shape,
    seed: seed,
    wobble: wobble,
    grain: grain * t,
  );

  static PaperBox? lerp(PaperBox? a, PaperBox? b, double t) {
    if (a == null && b == null) return null;
    if (a == null) return b!._scale(t);
    if (b == null) return a._scale(1 - t);
    return PaperBox(
      color: Color.lerp(a.color, b.color, t),
      image: t < .5 ? a.image : b.image,
      border: BoxBorder.lerp(a.border, b.border, t),
      borderRadius: BorderRadiusGeometry.lerp(
        a.borderRadius,
        b.borderRadius,
        t,
      ),
      boxShadow: BoxShadow.lerpList(a.boxShadow, b.boxShadow, t),
      gradient: Gradient.lerp(a.gradient, b.gradient, t),
      shape: t < .5 ? a.shape : b.shape,
      seed: t < .5 ? a.seed : b.seed,
      wobble: ui.lerpDouble(a.wobble, b.wobble, t)!,
      grain: ui.lerpDouble(a.grain, b.grain, t)!,
    );
  }

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _PaperBoxPainter(this, onChanged);

  @override
  bool operator ==(Object other) =>
      other is PaperBox &&
      other.color == color &&
      other.image == image &&
      other.border == border &&
      other.borderRadius == borderRadius &&
      _sameShadows(other.boxShadow, boxShadow) &&
      other.gradient == gradient &&
      other.shape == shape &&
      other.seed == seed &&
      other.wobble == wobble &&
      other.grain == grain;

  static bool _sameShadows(List<BoxShadow>? a, List<BoxShadow>? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    color,
    image,
    border,
    borderRadius,
    boxShadow == null ? null : Object.hashAll(boxShadow!),
    gradient,
    shape,
    seed,
    wobble,
    grain,
  );
}

class _PaperBoxPainter extends BoxPainter {
  _PaperBoxPainter(this._box, super.onChanged);

  final PaperBox _box;
  DecorationImagePainter? _imagePainter;
  Size? _size;
  TextDirection? _direction;
  late Path _path;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size!;
    if (_size != size || _direction != configuration.textDirection) {
      _size = size;
      _direction = configuration.textDirection;
      _path = _box.outline(Offset.zero & size, _direction);
    }
    final rect = Offset.zero & size;
    final color = _box.color;
    final gradient = _box.gradient;
    canvas
      ..save()
      ..translate(offset.dx, offset.dy);
    for (final shadow in _box.boxShadow ?? const <BoxShadow>[]) {
      canvas.drawPath(_path.shift(shadow.offset), shadow.toPaint());
    }
    if (color != null || gradient != null) {
      final raised = _box.boxShadow?.isNotEmpty ?? false;
      paintPaper(
        canvas,
        _path,
        color ?? const Color(0xFF808080),
        lift: 0,
        thickness: raised ? 1 : 0,
        grain: (color?.a ?? 1) > .55 ? _box.grain : 0,
        shader: gradient?.createShader(
          rect,
          textDirection: configuration.textDirection,
        ),
      );
    }
    if (_box.image case final image?) {
      _imagePainter ??= image.createPainter(onChanged!);
      _imagePainter!.paint(canvas, rect, _path, configuration);
    }
    final border = _box.border;
    if (border != null) {
      if (border is Border && border.isUniform) {
        final side = border.top;
        if (side.style == BorderStyle.solid && side.width > 0) {
          canvas.drawPath(
            _path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = side.width
              ..color = side.color,
          );
        }
      } else {
        canvas
          ..save()
          ..clipPath(_path);
        border.paint(canvas, rect, textDirection: configuration.textDirection);
        canvas.restore();
      }
    }
    canvas.restore();
  }

  @override
  void dispose() {
    _imagePainter?.dispose();
    super.dispose();
  }
}

// -----------------------------------------------------------------------------
// Formes pour le thème Material
// -----------------------------------------------------------------------------

/// Contour découpé, utilisable par les boutons, dialogues, menus et cartes.
class CutPaperBorder extends OutlinedBorder {
  const CutPaperBorder({
    super.side,
    this.radius = 6,
    this.wobble = 1.4,
    this.seed = 0,
  });

  final double radius;
  final double wobble;
  final int seed;

  Path _outline(Rect rect) => cutPaperPath(
    rect,
    borderRadius: BorderRadius.circular(radius),
    wobble: wobble,
    seed: seed != 0
        ? seed
        : 1 + (rect.width * 3 + rect.height * 7).round() % 997,
  );

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      _outline(rect);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      _outline(rect.deflate(side.strokeInset));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final path = _outline(rect);
    PaperGrain.paint(canvas, path, strength: .8);
    if (side.style == BorderStyle.none || side.width == 0) return;
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = side.width
        ..color = side.color,
    );
  }

  @override
  CutPaperBorder copyWith({BorderSide? side, double? radius, double? wobble}) =>
      CutPaperBorder(
        side: side ?? this.side,
        radius: radius ?? this.radius,
        wobble: wobble ?? this.wobble,
        seed: seed,
      );

  @override
  CutPaperBorder scale(double t) => CutPaperBorder(
    side: side.scale(t),
    radius: radius * t,
    wobble: wobble * t,
    seed: seed,
  );

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => a is CutPaperBorder
      ? CutPaperBorder(
          side: BorderSide.lerp(a.side, side, t),
          radius: ui.lerpDouble(a.radius, radius, t)!,
          wobble: ui.lerpDouble(a.wobble, wobble, t)!,
          seed: seed,
        )
      : super.lerpFrom(a, t);

  @override
  bool operator ==(Object other) =>
      other is CutPaperBorder &&
      other.side == side &&
      other.radius == radius &&
      other.wobble == wobble &&
      other.seed == seed;

  @override
  int get hashCode => Object.hash(side, radius, wobble, seed);
}

/// Champ de saisie : une fenêtre découpée dans la feuille. L'ombre tombe à
/// l'intérieur, puisque le fond est la couche du dessous.
class CutoutInputBorder extends InputBorder {
  const CutoutInputBorder({
    super.borderSide = BorderSide.none,
    this.radius = 5,
    this.depth = 1,
  });

  final double radius;
  final double depth;

  Path _outline(Rect rect) => cutPaperPath(
    rect,
    borderRadius: BorderRadius.circular(radius),
    wobble: 1.1,
    seed: 1 + (rect.width * 3 + rect.height).round() % 997,
  );

  @override
  bool get isOutline => false;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      _outline(rect);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      _outline(rect);

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0,
    double gapPercentage = 0,
    TextDirection? textDirection,
  }) {
    final path = _outline(rect);
    paintInnerShadow(canvas, path, rect, depth: depth);
    final focused =
        borderSide.style != BorderStyle.none && borderSide.width > 0;
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = focused ? borderSide.width : 1
        ..color = focused ? borderSide.color : const Color(0x1F1C2216),
    );
  }

  @override
  CutoutInputBorder copyWith({BorderSide? borderSide}) => CutoutInputBorder(
    borderSide: borderSide ?? this.borderSide,
    radius: radius,
    depth: depth,
  );

  @override
  CutoutInputBorder scale(double t) => CutoutInputBorder(
    borderSide: borderSide.scale(t),
    radius: radius * t,
    depth: depth * t,
  );

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => a is CutoutInputBorder
      ? CutoutInputBorder(
          borderSide: BorderSide.lerp(a.borderSide, borderSide, t),
          radius: ui.lerpDouble(a.radius, radius, t)!,
          depth: ui.lerpDouble(a.depth, depth, t)!,
        )
      : super.lerpFrom(a, t);

  @override
  bool operator ==(Object other) =>
      other is CutoutInputBorder &&
      other.borderSide == borderSide &&
      other.radius == radius &&
      other.depth == depth;

  @override
  int get hashCode => Object.hash(borderSide, radius, depth);
}

/// Ombre portée par les bords d'un trou sur la couche du dessous.
void paintInnerShadow(
  Canvas canvas,
  Path path,
  Rect bounds, {
  double depth = 1,
}) {
  if (depth <= 0) return;
  void cast(Offset offset, double sigma, Color color) {
    final frame = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(bounds.inflate(40))
      ..addPath(path, offset);
    canvas.drawPath(
      frame,
      Paint()
        ..color = color
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma),
    );
  }

  canvas
    ..save()
    ..clipPath(path);
  cast(Offset(1 * depth, 1.6 * depth), 1.1, const Color(0x331C2216));
  cast(Offset(2.4 * depth, 4 * depth), 3.4, const Color(0x1F1C2216));
  canvas.restore();
}
