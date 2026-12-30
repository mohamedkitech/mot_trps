import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/dashboard/annonce/billet_vivant.dart';
import 'package:trips/dashboard/app_drawer.dart';
import 'package:trips/dashboard/recherche/voiture.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/defilement.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/navigation.dart';
import 'package:trips/widgets/partage_whatsapp.dart';
import 'package:trips/widgets/trips_motion.dart';

/// Le trajet vient de partir : les ciseaux détachent le billet de la machine,
/// le tampon tombe, et on propose la suite.
class TrajetPublie extends StatelessWidget {
  const TrajetPublie({
    super.key,
    required this.trajet,
    required this.onRetour,
    required this.onAutre,
  });

  final Trajet trajet;
  final VoidCallback onRetour;
  final VoidCallback onAutre;

  @override
  Widget build(BuildContext context) {
    const after = Duration(milliseconds: 1500);
    return DeuxColonnes(
      flexGauche: 1,
      flexDroite: 1,
      gap: 44,
      gauche: _Detache(trajet),
      droite: FadeSlideIn(
        delay: after,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              liveRegion: true,
              header: true,
              child: Text(
                'Votre trajet est en ligne',
                style: TripsType.display(
                  MediaQuery.sizeOf(context).width < 600 ? 38 : 50,
                  height: 1,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              insecable(
                'Les voyageurs le trouvent dès maintenant dans la recherche. '
                'Les réservations s’afficheront dans « Mes trajets ».',
              ),
              style: const TextStyle(
                color: TripsColors.ink,
                fontSize: 17,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 26),
            PaperButton(
              label: 'Voir mes trajets',
              large: true,
              onPressed: () => allerA(context, trajetsRoute),
            ),
            const SizedBox(height: 14),
            BoutonWhatsApp(message: () => messageTrajet(trajet)),
            const SizedBox(height: 28),
            CutLink(
              label:
                  'Publier le retour, de ${trajet.villeArrivee} '
                  'à ${trajet.villeDepart}',
              icon: Icons.swap_vert_rounded,
              size: 17,
              onTap: onRetour,
            ),
            const SizedBox(height: 16),
            CutLink(
              label: 'Publier un autre trajet',
              icon: Icons.add_rounded,
              size: 17,
              onTap: onAutre,
            ),
          ],
        ),
      ),
    );
  }
}

class _Detache extends StatefulWidget {
  const _Detache(this.trajet);

  final Trajet trajet;

  @override
  State<_Detache> createState() => _DetacheState();
}

class _DetacheState extends State<_Detache>
    with SingleTickerProviderStateMixin {
  late final _play = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );

  static const _size = Size(460, 400);
  static const _seam = 34.0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _play.value = 1;
    } else if (_play.isDismissed) {
      unawaited(_play.forward());
    }
  }

  @override
  void dispose() {
    _play.dispose();
    super.dispose();
  }

  void _write(
    Canvas canvas,
    String text,
    Offset at,
    TextStyle style, {
    double maxWidth = 300,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
    painter
      ..paint(canvas, at)
      ..dispose();
  }

  void _paint(Canvas canvas, Size box) {
    final trip = widget.trajet;
    final t = _play.value;
    final s = box.width / _size.width;
    final cut = smooth(interval(t, .06, .5));
    final free = spring(interval(t, .5, .78));
    // Le coup de tampon fait sursauter le billet.
    final hit = interval(t, .82, 1);
    final jolt = math.sin(hit * 20) * 2.4 * (1 - hit) * (hit > 0 ? 1 : 0);
    canvas.scale(s);
    final pen = PaperPen(canvas);

    const ticket = Rect.fromLTWH(30, 0, 400, 352);
    var outline = cutPaperPath(
      ticket.translate(0, 8),
      borderRadius: BorderRadius.circular(6),
      seed: 5,
    );
    final below = Path()..addRect(const Rect.fromLTRB(-20, _seam, 480, 500));
    final above = Path()..addRect(const Rect.fromLTRB(-20, 0, 480, _seam));
    final stump = Path.combine(PathOperation.intersect, outline, above);
    outline = Path.combine(PathOperation.intersect, outline, below);

    if (t < .5) {
      pen.piece(stump, TripsColors.card, lift: 4);
    } else {
      // Le reste rentre dans la machine.
      canvas
        ..save()
        ..clipRect(const Rect.fromLTRB(0, 10, 460, 60))
        ..translate(0, -26 * smooth(interval(t, .56, .7)));
      pen.piece(stump, TripsColors.card, lift: 2);
      canvas.restore();
    }

    canvas
      ..save()
      ..translate(230, _seam)
      ..translate(0, 22 * free + jolt)
      ..rotate(-.028 * free)
      ..translate(-230, -_seam);
    pen.piece(outline, TripsColors.card, lift: 4 + 4 * free);
    _write(
      canvas,
      trip.heure,
      const Offset(54, 52),
      TripsType.display(46, height: 1, width: 82),
    );
    _write(
      canvas,
      majuscule(jourRelatif(trip.departLe)),
      const Offset(172, 72),
      TripsType.display(20, color: TripsColors.tomatoDark, height: 1),
      maxWidth: 130,
    );
    const top = Offset(64, 132);
    const bottom = Offset(64, 190);
    canvas.drawPath(
      Path()
        ..moveTo(top.dx, top.dy)
        ..quadraticBezierTo(56, 161, bottom.dx, bottom.dy),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..color = TripsColors.tomato,
    );
    paintPin(canvas, top, radius: 7, color: TripsColors.sageMid);
    paintPin(canvas, bottom, radius: 7);
    _write(
      canvas,
      trip.villeDepart,
      const Offset(86, 116),
      TripsType.display(28, height: 1.1, width: 88),
    );
    _write(
      canvas,
      trip.villeArrivee,
      const Offset(86, 174),
      TripsType.display(28, height: 1.1, width: 88),
    );
    paintCutLine(canvas, const [
      Offset(54, 232),
      Offset(406, 232),
    ], opacity: .3);
    _write(
      canvas,
      montant(trip.prix),
      const Offset(54, 256),
      TripsType.display(34, height: 1, width: 86),
    );
    _write(
      canvas,
      'par place, ${pluriel(trip.placesLibres, 'place')}',
      const Offset(54, 296),
      const TextStyle(
        fontFamily: TripsType.family,
        color: TripsColors.inkSoft,
        fontSize: 16,
      ),
    );
    canvas
      ..save()
      ..translate(332, 330)
      ..scale(.52);
    paintCar(
      canvas,
      body: papierVoiture(trip.couleur),
      passengers: 1,
      roll: 90 * free,
      lift: 4,
    );
    canvas
      ..restore()
      ..restore();

    canvas.save();
    peindreFente(canvas, const Size(460, 20));
    canvas.restore();

    if (cut < 1 || t < .64) {
      final x = -50 + 530 * cut + 160 * interval(t, .5, .64);
      canvas
        ..save()
        ..translate(x, _seam)
        ..scale(.5);
      paintScissors(canvas, open: .12 + .62 * snip(x, bite: 62), lift: 9);
      canvas.restore();
    }
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Billet publié : ${widget.trajet.route}, ${widget.trajet.quand}',
    excludeSemantics: true,
    child: Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: _size.width),
        child: AspectRatio(
          aspectRatio: _size.aspectRatio,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final s = constraints.maxWidth / _size.width;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: PaperPainter(repaint: _play, _paint),
                    ),
                  ),
                  Positioned(
                    right: 30 * s,
                    top: 130 * s,
                    child: AnimatedBuilder(
                      animation: _play,
                      builder: (context, stamp) =>
                          _play.value < .78 ? const SizedBox.shrink() : stamp!,
                      child: PaperStamp('PUBLIÉ', size: 34 * s, animate: true),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}
