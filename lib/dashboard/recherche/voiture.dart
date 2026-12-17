import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';

/// Les couleurs proposées à la publication.
const couleursVoiture = ['Blanc', 'Noir', 'Gris', 'Rouge', 'Bleu'];

/// La couleur de papier d'une voiture. Les anciennes fiches l'écrivent comme
/// elles veulent : une couleur inconnue donne une voiture verte.
Color papierVoiture(String couleur) {
  final name = sansAccents(couleur);
  bool has(String stem) => name.contains(stem);
  return has('blanc')
      ? const Color(0xFFF4F0E4)
      : has('noir')
      ? const Color(0xFF3A3F36)
      : has('gris') || has('argent')
      ? const Color(0xFFA3A89E)
      : has('roug')
      ? TripsColors.tomato
      : has('bleu')
      ? const Color(0xFF5A7F9C)
      : has('jaun') || has('beige')
      ? TripsColors.kraft
      : TripsColors.sageMid;
}

/// La voiture du trajet, à sa couleur, posée sur un bout de route. Elle arrive
/// en roulant, et repart de la gauche quand la couleur change.
class VoitureDessinee extends StatefulWidget {
  const VoitureDessinee({
    super.key,
    required this.couleur,
    this.passagers = 1,
    this.bagages = true,
    this.hauteur = 120,
    this.fond = TripsColors.sageLight,
  });

  /// Vide : la voiture n'est pas encore choisie, il n'y a que la route.
  final String? couleur;
  final int passagers;
  final bool bagages;
  final double hauteur;
  final Color fond;

  @override
  State<VoitureDessinee> createState() => _VoitureDessineeState();
}

class _VoitureDessineeState extends State<VoitureDessinee>
    with SingleTickerProviderStateMixin {
  late final _arrive = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_arrive.isDismissed) _play();
  }

  @override
  void didUpdateWidget(VoitureDessinee old) {
    super.didUpdateWidget(old);
    if (old.couleur != widget.couleur) _play();
  }

  void _play() {
    if (reduceMotion(context)) {
      _arrive.value = 1;
    } else {
      _arrive.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _arrive.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: widget.hauteur,
      width: double.infinity,
      child: CustomPaint(
        painter: PaperPainter(
          repaint: _arrive,
          signature: (widget.couleur, widget.passagers, widget.bagages),
          _paint,
        ),
      ),
    ),
  );

  void _paint(Canvas canvas, Size size) {
    final t = Curves.easeOutCubic.transform(_arrive.value);
    final ground = size.height * .8;
    final s = size.height / 182;
    canvas
      ..save()
      ..clipPath(
        cutPaperPath(
          Offset.zero & size,
          borderRadius: BorderRadius.circular(5),
          seed: 4,
          wobble: 1,
        ),
      )
      ..drawRect(Offset.zero & size, Paint()..color = widget.fond);
    final pen = PaperPen(canvas);
    for (var x = 30.0, i = 0; x < size.width; x += 104 * s + 46, i++) {
      final high = (i.isEven ? 78 : 56) * s;
      pen
        ..rect(
          Rect.fromLTRB(x - 2.5, ground - high, x + 2.5, ground + 2),
          TripsColors.kraftDark,
          lift: 0,
        )
        ..circle(
          Offset(x, ground - high),
          (i.isEven ? 30 : 22) * s,
          i.isEven ? TripsColors.sage : TripsColors.sageMid,
          lift: 1,
        );
    }
    canvas.drawRect(
      Rect.fromLTRB(0, ground, size.width, size.height),
      Paint()..color = TripsColors.forest,
    );
    paintCutLine(
      canvas,
      [
        Offset(0, (ground + size.height) / 2 + 2),
        Offset(size.width, (ground + size.height) / 2 + 2),
      ],
      color: TripsColors.paper,
      dash: 15,
      gap: 13,
      opacity: .9,
    );
    if (widget.couleur case final color?) {
      final end = size.width / 2;
      final x = -130 * s + (end + 130 * s) * t;
      canvas
        ..translate(x, ground + size.height * .05)
        ..scale(s);
      paintCar(
        canvas,
        body: papierVoiture(color),
        roll: (x - end) / s,
        bounce: math.sin(_arrive.value * 26) * 1.6 * (1 - _arrive.value),
        passengers: widget.passagers.clamp(1, 3),
        luggage: widget.bagages,
      );
    }
    canvas.restore();
  }
}
