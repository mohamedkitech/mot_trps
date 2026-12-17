import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/theme/trips_theme.dart';

/// Changement de page « découpe » : des ciseaux traversent l'écran, la page
/// quittée s'ouvre en deux morceaux et découvre la suivante. Au retour, les
/// deux morceaux se recollent.
class TripsPageTransitionsBuilder extends PageTransitionsBuilder {
  const TripsPageTransitionsBuilder();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 720);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 420);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return FadeTransition(opacity: animation, child: child);
    }
    return _CutAway(
      animation: secondaryAnimation,
      child: _CutReveal(animation: animation, child: child),
    );
  }
}

/// Géométrie partagée par la page qui part et celle qui arrive.
class _CutGeometry {
  _CutGeometry(this.size, Animation<double> animation)
    : _value = animation.value,
      _backwards = animation.status == AnimationStatus.reverse;

  static const _scissorsShare = .4;
  static const _points = 26;

  final Size size;
  final double _value;
  final bool _backwards;

  /// Avancée des ciseaux, de 0 à 1.
  double get cut => _backwards
      ? 1
      : Curves.easeInOut.transform(interval(_value, 0, _scissorsShare));

  /// Écartement des deux morceaux, de 0 à 1.
  double get apart => Curves.easeInOutCubic.transform(
    _backwards ? _value : interval(_value, _scissorsShare, 1),
  );

  double get tip => size.width * cut;

  double lineY(double x) =>
      size.height * (.55 - .1 * x / size.width) +
      2.4 * paperNoise(5, (x / 37).round());

  Matrix4 half(double side) {
    final e = apart;
    final center = Offset(size.width / 2, size.height / 2);
    return Matrix4.identity()
      ..translateByDouble(
        side * -size.width * .03 * e,
        side * -size.height * .68 * e,
        0,
        1,
      )
      ..translateByDouble(center.dx, center.dy, 0, 1)
      ..rotateZ(side * .075 * e)
      ..translateByDouble(-center.dx, -center.dy, 0, 1);
  }

  /// Bord coupé d'un morceau, à sa place actuelle. [side] : 1 en haut, -1 en
  /// bas. Derrière les ciseaux, la fente s'entrouvre déjà un peu.
  List<Offset> edge(double side) {
    final matrix = half(side);
    final slit = size.width * .011 * (_backwards ? apart : 1);
    return [
      for (var i = 0; i <= _points; i++)
        () {
          final x = size.width * i / _points;
          final moved = MatrixUtils.transformPoint(matrix, Offset(x, lineY(x)));
          final opening = math.max(0.0, (tip - x) / size.width) * slit;
          return moved.translate(0, -side * opening);
        }(),
    ];
  }

  Path get gap {
    final upper = edge(1);
    final lower = edge(-1);
    // Les bords du trou dépassent de l'écran une fois les morceaux écartés.
    return Path()..addPolygon([
      Offset(-80, upper.first.dy),
      ...upper,
      Offset(size.width + 80, upper.last.dy),
      Offset(size.width + 80, lower.last.dy),
      ...lower.reversed,
      Offset(-80, lower.first.dy),
    ], true);
  }

  Path silhouette(double side) {
    final points = edge(side);
    final far = side > 0 ? -size.height : size.height * 2;
    return Path()..addPolygon([
      Offset(-200, far),
      Offset(-200, points.first.dy),
      ...points,
      Offset(size.width + 200, points.last.dy),
      Offset(size.width + 200, far),
    ], true);
  }
}

// -----------------------------------------------------------------------------
// La page qui arrive : visible seulement dans l'ouverture
// -----------------------------------------------------------------------------

class _CutReveal extends StatelessWidget {
  const _CutReveal({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    child: child,
    builder: (context, child) {
      // Même arbre de widgets pendant et après l'animation : la page garde
      // son état.
      final moving = !animation.isCompleted && animation.value > 0;
      final depth = moving
          ? 1 - Curves.easeOut.transform(animation.value)
          : 0.0;
      return CustomPaint(
        foregroundPainter: moving ? _GapEdgesPainter(animation) : null,
        child: ClipPath(
          clipper: moving ? _GapClipper(animation) : null,
          clipBehavior: moving ? Clip.antiAlias : Clip.none,
          child: Transform.scale(
            scale: 1 - depth * .04,
            child: ColoredBox(color: TripsColors.forest, child: child),
          ),
        ),
      );
    },
  );
}

class _GapClipper extends CustomClipper<Path> {
  _GapClipper(this.animation) : super(reclip: animation);

  final Animation<double> animation;

  @override
  Path getClip(Size size) => _CutGeometry(size, animation).gap;

  @override
  bool shouldReclip(_GapClipper oldClipper) => true;
}

/// Ombre du morceau du haut, tranche claire du papier, ciseaux.
class _GapEdgesPainter extends CustomPainter {
  _GapEdgesPainter(this.animation) : super(repaint: animation);

  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final geometry = _CutGeometry(size, animation);
    final gap = geometry.gap;
    final apart = geometry.apart;
    final reach = 8 + apart * 30;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..save()
      ..clipPath(gap)
      ..drawPath(
        geometry.silhouette(1).shift(Offset(reach * .4, reach)),
        Paint()
          ..color = const Color(0x661C2216)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, reach * .5),
      )
      ..drawPath(
        geometry.silhouette(-1).shift(const Offset(-1, -2)),
        Paint()
          ..color = const Color(0x401C2216)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      )
      ..restore();
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeJoin = StrokeJoin.round
      ..color = TripsColors.card;
    for (final side in const [1.0, -1.0]) {
      final points = [
        for (final point in geometry.edge(side))
          if (apart > 0 || point.dx <= geometry.tip) point,
      ];
      if (points.length > 1) {
        canvas.drawPoints(ui.PointMode.polygon, points, rim);
      }
    }
    // Les ciseaux sortent à droite pendant que la page s'ouvre.
    if (animation.status != AnimationStatus.reverse && apart < .5) {
      final x = geometry.tip + apart * size.width * .9;
      final scale = (size.width / 1100).clamp(.55, 1.1);
      canvas
        ..save()
        ..translate(x - 46 * scale, geometry.lineY(x.clamp(0, size.width)))
        ..rotate(-math.atan(size.height * .1 / size.width))
        ..scale(scale);
      paintScissors(
        canvas,
        open: snip(x, bite: size.width / 3.2) * .9,
        lift: 12,
      );
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GapEdgesPainter oldDelegate) => true;
}

// -----------------------------------------------------------------------------
// La page qui part : une photo d'elle-même, coupée en deux
// -----------------------------------------------------------------------------

class _CutAway extends StatefulWidget {
  const _CutAway({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  State<_CutAway> createState() => _CutAwayState();
}

class _CutAwayState extends State<_CutAway> {
  final _controller = SnapshotController();
  late _HalvesPainter _painter = _HalvesPainter(widget.animation);

  @override
  void initState() {
    super.initState();
    widget.animation.addStatusListener(_onStatus);
    _onStatus(widget.animation.status);
  }

  @override
  void didUpdateWidget(_CutAway oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation) {
      oldWidget.animation.removeStatusListener(_onStatus);
      widget.animation.addStatusListener(_onStatus);
      _painter.dispose();
      _painter = _HalvesPainter(widget.animation);
      _onStatus(widget.animation.status);
    }
  }

  void _onStatus(AnimationStatus status) {
    _controller.allowSnapshotting = status.isAnimating;
  }

  @override
  void dispose() {
    widget.animation.removeStatusListener(_onStatus);
    _controller.dispose();
    _painter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SnapshotWidget(
    controller: _controller,
    painter: _painter,
    mode: SnapshotMode.permissive,
    autoresize: true,
    child: widget.child,
  );
}

class _HalvesPainter extends SnapshotPainter {
  _HalvesPainter(this.animation) {
    animation.addListener(notifyListeners);
  }

  final Animation<double> animation;

  @override
  void dispose() {
    animation.removeListener(notifyListeners);
    super.dispose();
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset,
    Size size,
    PaintingContextCallback painter,
  ) => painter(context, offset);

  @override
  void paintSnapshot(
    PaintingContext context,
    Offset offset,
    Size size,
    ui.Image image,
    Size sourceSize,
    double pixelRatio,
  ) {
    final geometry = _CutGeometry(size, animation);
    final canvas = context.canvas;
    final source =
        Offset.zero & Size(image.width.toDouble(), image.height.toDouble());
    final target = Offset.zero & size;
    final paint = Paint()..filterQuality = FilterQuality.medium;
    canvas
      ..save()
      ..translate(offset.dx, offset.dy);
    if (geometry.apart == 0) {
      canvas.drawImageRect(image, source, target, paint);
    } else {
      for (final side in const [1.0, -1.0]) {
        final edge = [
          for (var i = 0; i <= 26; i++)
            Offset(size.width * i / 26, geometry.lineY(size.width * i / 26)),
        ];
        final far = side > 0 ? 0.0 : size.height;
        canvas
          ..save()
          ..transform(geometry.half(side).storage)
          ..clipPath(
            Path()..addPolygon([
              Offset(0, far),
              ...edge,
              Offset(size.width, far),
            ], true),
          )
          ..drawImageRect(image, source, target, paint)
          ..restore();
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HalvesPainter oldPainter) =>
      oldPainter.animation != animation;
}
