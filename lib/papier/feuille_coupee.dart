import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/defilement.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/theme/trips_theme.dart';

/// Une feuille que des ciseaux coupent en travers, puis dont les deux moitiés
/// s'envolent.
///
/// Tant que la coupe n'a pas commencé, [child] est un widget ordinaire : ses
/// champs et ses liens répondent. Dès le premier coup de ciseaux, il est
/// photographié, et la photo est étirée sur un maillage : le papier se courbe
/// vraiment derrière la lame.
class CutSheet extends StatefulWidget {
  const CutSheet({
    super.key,
    required this.progress,
    required this.cutY,
    required this.from,
    required this.to,
    required this.cut,
    required this.open,
    required this.child,
  });

  final SceneProgress progress;

  /// Hauteur du trait de coupe, et ses deux extrémités.
  final double cutY;
  final double from;
  final double to;

  /// Avancées de la coupe puis de l'envol, de 0 à 1, selon la scène.
  final double Function(double s) cut;
  final double Function(double s) open;
  final Widget child;

  @override
  State<CutSheet> createState() => _CutSheetState();
}

class _CutSheetState extends State<CutSheet> {
  final _snapshot = SnapshotController();
  late _SheetPainter _painter = _SheetPainter(widget);
  bool _untouched = true;
  bool _gone = false;

  @override
  void initState() {
    super.initState();
    widget.progress.addListener(_onProgress);
  }

  @override
  void didUpdateWidget(CutSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.progress != widget.progress) {
      oldWidget.progress.removeListener(_onProgress);
      widget.progress.addListener(_onProgress);
    }
    _painter.dispose();
    _painter = _SheetPainter(widget);
    if (_snapshot.allowSnapshotting) _snapshot.clear();
  }

  @override
  void dispose() {
    widget.progress.removeListener(_onProgress);
    _painter.dispose();
    _snapshot.dispose();
    super.dispose();
  }

  void _onProgress() {
    final s = widget.progress.value;
    final untouched = widget.cut(s) <= .001;
    final gone = widget.open(s) >= .999;
    _snapshot.allowSnapshotting = !untouched;
    if (untouched != _untouched || gone != _gone) {
      setState(() {
        _untouched = untouched;
        _gone = gone;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Visibility(
    visible: !_gone,
    maintainState: true,
    child: IgnorePointer(
      ignoring: !_untouched,
      child: ExcludeFocus(
        excluding: !_untouched,
        child: SnapshotWidget(
          controller: _snapshot,
          painter: _painter,
          autoresize: true,
          child: widget.child,
        ),
      ),
    ),
  );
}

class _SheetPainter extends SnapshotPainter {
  _SheetPainter(this.sheet) {
    sheet.progress.addListener(notifyListeners);
  }

  static const _columns = 34;
  static const _rows = 7;

  final CutSheet sheet;

  @override
  void dispose() {
    sheet.progress.removeListener(notifyListeners);
    super.dispose();
  }

  @override
  bool shouldRepaint(_SheetPainter oldPainter) => oldPainter.sheet != sheet;

  @override
  void paint(
    PaintingContext context,
    Offset offset,
    Size size,
    PaintingContextCallback painter,
  ) => painter(context, offset);

  double _lineY(double x) => sheet.cutY + 1.6 * paperNoise(5, (x / 41).round());

  /// Écart vertical du papier à [x], derrière la lame.
  double _gap(double x, double tip, Size size) {
    final behind = ((tip - x) / size.width).clamp(0.0, 1.2);
    return size.height * .15 * math.pow(behind, 1.35);
  }

  @override
  void paintSnapshot(
    PaintingContext context,
    Offset offset,
    Size size,
    ui.Image image,
    Size sourceSize,
    double pixelRatio,
  ) {
    final s = sheet.progress.value;
    final cut = sheet.cut(s);
    final open = Curves.easeInCubic.transform(sheet.open(s));
    final tip = ui.lerpDouble(sheet.from - 30, sheet.to + 40, cut)!;
    final canvas = context.canvas
      ..save()
      ..translate(offset.dx, offset.dy);

    for (final side in const [-1.0, 1.0]) {
      canvas.save();
      if (open > 0) _fly(canvas, size, side, open);
      _shadow(canvas, size, side, tip, open);
      _half(canvas, size, side, tip, image, pixelRatio);
      _edge(canvas, size, side, tip);
      canvas.restore();
    }
    canvas.restore();
  }

  /// [side] : 1 pour la moitié haute, -1 pour la moitié basse.
  void _fly(Canvas canvas, Size size, double side, double open) {
    final pivot = Offset(
      size.width * (side > 0 ? .62 : .4),
      side > 0 ? sheet.cutY * .5 : (sheet.cutY + size.height) * .5,
    );
    canvas.transform(
      (Matrix4.identity()
            ..translateByDouble(
              pivot.dx + size.width * .05 * open * side,
              pivot.dy - side * size.height * .92 * open,
              0,
              1,
            )
            ..setEntry(3, 2, .0007)
            ..rotateX(side * .85 * open)
            ..rotateZ(-side * .11 * open)
            ..translateByDouble(-pivot.dx, -pivot.dy, 0, 1))
          .storage,
    );
  }

  void _shadow(Canvas canvas, Size size, double side, double tip, double open) {
    final far = side > 0 ? sheet.cutY - size.height * .3 : size.height * .86;
    final points = <Offset>[Offset(sheet.from + 6, far)];
    for (var i = 0; i <= _columns; i++) {
      final x = ui.lerpDouble(sheet.from + 6, sheet.to - 6, i / _columns)!;
      points.add(Offset(x, _lineY(x) - side * _gap(x, tip, size)));
    }
    points.add(Offset(sheet.to - 6, far));
    canvas.drawPath(
      (Path()..addPolygon(points, true)).shift(Offset(7 + 16 * open, 12)),
      Paint()
        ..color = const Color(0x3D1C2216)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 9 + 14 * open),
    );
  }

  void _half(
    Canvas canvas,
    Size size,
    double side,
    double tip,
    ui.Image image,
    double pixelRatio,
  ) {
    const vertices = (_columns + 1) * (_rows + 1);
    final positions = Float32List(vertices * 2);
    final texture = Float32List(vertices * 2);
    final colors = Int32List(vertices);
    final far = side > 0 ? 0.0 : size.height;
    var i = 0;
    for (var row = 0; row <= _rows; row++) {
      // Les rangées se resserrent près de la coupe, où le papier se courbe.
      final v = math.pow(row / _rows, 1.9).toDouble();
      for (var column = 0; column <= _columns; column++) {
        final x = size.width * column / _columns;
        final line = _lineY(x);
        final y = line + (far - line) * v;
        final gap = _gap(x, tip, size);
        final curl = (1 - v) * (1 - v);
        positions[i * 2] = x;
        positions[i * 2 + 1] = y - side * gap * (.42 + .58 * curl);
        texture[i * 2] = x * pixelRatio;
        texture[i * 2 + 1] = y * pixelRatio;
        // La feuille qui se relève s'écarte de la lumière.
        final bend = (gap / (size.height * .11)).clamp(0.0, 1.0);
        final shade = bend * curl * (side > 0 ? .13 : .2);
        final level = (255 * (1 - shade)).round();
        colors[i] = 0xFF000000 | level << 16 | level << 8 | level;
        i++;
      }
    }
    final indices = Uint16List(_columns * _rows * 6);
    var k = 0;
    for (var row = 0; row < _rows; row++) {
      for (var column = 0; column < _columns; column++) {
        final a = row * (_columns + 1) + column;
        final b = a + _columns + 1;
        indices
          ..[k++] = a
          ..[k++] = a + 1
          ..[k++] = b
          ..[k++] = a + 1
          ..[k++] = b + 1
          ..[k++] = b;
      }
    }
    final mesh = ui.Vertices.raw(
      VertexMode.triangles,
      positions,
      textureCoordinates: texture,
      colors: colors,
      indices: indices,
    );
    canvas.drawVertices(
      mesh,
      BlendMode.modulate,
      Paint()
        ..shader = ui.ImageShader(
          image,
          TileMode.decal,
          TileMode.decal,
          Matrix4.identity().storage,
          filterQuality: FilterQuality.medium,
        ),
    );
    mesh.dispose();
  }

  /// La tranche du papier, le long de la coupe.
  void _edge(Canvas canvas, Size size, double side, double tip) {
    final end = math.min(tip, sheet.to - 2);
    if (end <= sheet.from + 2) return;
    final path = Path();
    const steps = 48;
    for (var i = 0; i <= steps; i++) {
      final x = ui.lerpDouble(sheet.from + 2, end, i / steps)!;
      final y = _lineY(x) - side * _gap(x, tip, size);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..drawPath(
        path.shift(Offset(0, side * .9)),
        pen
          ..strokeWidth = 1.6
          ..color = const Color(0x2E1C2216),
      )
      ..drawPath(
        path,
        pen
          ..strokeWidth = 1.5
          ..color = TripsColors.card,
      );
  }
}

/// Les ciseaux qui suivent la coupe. Au repos, ils claquent de temps en temps.
void paintTravellingScissors(
  Canvas canvas, {
  required double x,
  required double y,
  required double scale,
  required double open,
  double tilt = 0,
}) {
  canvas
    ..save()
    ..translate(x, y)
    ..rotate(tilt)
    ..scale(scale);
  paintScissors(canvas, open: open, lift: 10);
  canvas.restore();
}
