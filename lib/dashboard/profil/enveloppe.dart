import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/defilement.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';

/// L'enveloppe d'un dossier. Ouverte, elle montre les papiers déjà réunis.
/// Quand [envoi] va de 0 à 1, ils glissent dedans, le rabat se ferme et le
/// tampon tombe.
class Enveloppe extends StatelessWidget {
  const Enveloppe({
    super.key,
    required this.total,
    required this.presents,
    this.envoi = 0,
    this.hauteur = 320,
  });

  final int total;

  /// Combien de papiers sont prêts.
  final int presents;
  final double envoi;
  final double hauteur;

  @override
  Widget build(BuildContext context) => Semantics(
    label: envoi >= 1
        ? 'Enveloppe fermée'
        : 'Enveloppe du dossier : $presents pièces sur $total',
    image: true,
    child: TweenAnimationBuilder<double>(
      tween: Tween(end: presents.toDouble()),
      duration: reduceMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 700),
      curve: Curves.easeOutBack,
      builder: (context, ready, _) => SizedBox(
        height: hauteur,
        width: double.infinity,
        child: CustomPaint(
          painter: PaperPainter(
            (canvas, size) => _draw(canvas, size, ready),
            signature: (ready, envoi, total),
          ),
        ),
      ),
    ),
  );

  void _draw(Canvas canvas, Size size, double ready) {
    final pen = PaperPen(canvas);
    final slide = Curves.easeInOutCubic.transform(interval(envoi, 0, .38));
    final fold = Curves.easeInOutCubic.transform(interval(envoi, .36, .66));
    final stamp = interval(envoi, .68, .86);
    final s = math.min(size.height / 330, size.width / 350);
    canvas
      ..save()
      ..translate(size.width / 2, size.height - 206 * s)
      ..scale(s)
      ..rotate(-.025);

    const back = Rect.fromLTRB(-158, 0, 158, 192);
    const inside = Color(0xFFB9A274);

    // Le rabat tourne autour du bord : sa hauteur passe de haut en bas.
    void flap(double turn) {
      final tip = -112 + (112 + 118) * turn;
      pen.poly(
        [const Offset(-157, 2), Offset(0, tip), const Offset(157, 2)],
        turn < .5 ? inside : const Color(0xFFE3D4B4),
        lift: turn < .5 ? 2 : 2 + 5 * (1 - turn),
        seed: 3,
      );
    }

    pen.rect(back, inside, radius: 4, lift: 9, seed: 2);
    if (fold < .5) flap(fold);

    // Les papiers, du fond vers l'avant. Rien ne dépasse sous l'enveloppe.
    canvas
      ..save()
      ..clipRect(const Rect.fromLTRB(-400, -600, 400, 186));
    for (var i = total - 1; i >= 0; i--) {
      final here = (ready - i).clamp(0.0, 1.2);
      if (here <= 0) continue;
      final spread = i - (total - 1) / 2;
      final top = 130 - (205 - (i.isOdd ? 26 : 0)) * here + 160 * slide;
      pen.at(
        Offset(spread * 48 * (1 - slide * .4), top),
        () => _paper(pen, i),
        angle: spread * .09 * (1 - slide),
      );
    }

    canvas.restore();

    // La poche de devant, pliée en trois.
    pen
      ..poly(
        const [Offset(-158, 2), Offset(6, 112), Offset(-158, 192)],
        const Color(0xFFD2BE96),
        lift: 3,
        seed: 5,
      )
      ..poly(
        const [Offset(158, 2), Offset(-6, 112), Offset(158, 192)],
        const Color(0xFFD2BE96),
        lift: 3,
        seed: 6,
      )
      ..poly(
        const [Offset(-158, 192), Offset(0, 88), Offset(158, 192)],
        TripsColors.kraft,
        lift: 4,
        seed: 7,
      );
    if (fold >= .5) flap(fold);

    if (stamp > 0) {
      final drop = spring(stamp);
      pen.at(const Offset(0, 112), () {
        pen.circle(Offset.zero, 27, TripsColors.tomato, lift: 4, seed: 4);
        canvas.drawPath(
          Path()
            ..moveTo(-11, 1)
            ..lineTo(-3, 9)
            ..lineTo(12, -9),
          Paint()
            ..color = TripsColors.card
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }, s: 2.2 - 1.2 * drop);
    }
    canvas.restore();
  }

  void _paper(PaperPen pen, int i) {
    pen.rect(
      const Rect.fromLTWH(-66, 0, 132, 170),
      i.isEven ? TripsColors.card : TripsColors.sageMist,
      lift: 4,
      seed: 10 + i,
    );
    const ink = TripsColors.sageMid;
    switch (i % 3) {
      case 0:
        pen
          ..rect(
            const Rect.fromLTWH(-52, 14, 34, 42),
            TripsColors.sageLight,
            lift: 1,
          )
          ..circle(const Offset(-35, 30), 8, TripsColors.forest, lift: 1);
        for (var line = 0; line < 3; line++) {
          pen.strip(
            Offset(-6, 20.0 + line * 14),
            Offset(line == 2 ? 26 : 50, 20.0 + line * 14),
            ink,
            width: 4,
          );
        }
      case 1:
        for (var line = 0; line < 4; line++) {
          pen.strip(
            Offset(-50, 20.0 + line * 14),
            Offset(line.isOdd ? 30 : 50, 20.0 + line * 14),
            ink,
            width: 4,
          );
        }
      default:
        pen
          ..circle(const Offset(0, 34), 15, const Color(0xFF57432C), lift: 2)
          ..piece(
            Path()
              ..moveTo(-34, 78)
              ..quadraticBezierTo(0, 34, 34, 78)
              ..close(),
            TripsColors.tomato,
            lift: 2,
          );
    }
  }
}
