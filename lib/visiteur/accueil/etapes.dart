import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/defilement.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/page.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/visiteur/accueil/monde.dart';

/// Les quatre gestes d'un voyage avec YaPlace. Chacun a sa ville.
class Etape {
  const Etape(this.titre, this.texte, this.maquette);

  final String titre;
  final String texte;

  /// Un morceau de l'application. [t] va de 0 à 1 pendant l'arrêt.
  final Widget Function(double t) maquette;
}

final etapes = [
  Etape(
    'Cherchez.',
    'Une ville de départ, une ville d’arrivée, une date. Les trajets publiés '
        's’affichent avec leur prix par place.',
    _MiniBillet.new,
  ),
  Etape(
    'Réservez.',
    'Choisissez vos places. La réservation est confirmée tout de suite, et le '
        'conducteur la voit aussitôt.',
    _MiniPlaces.new,
  ),
  Etape(
    'Parlez-vous.',
    'Point de rendez-vous, bagages, retard : chaque réservation ouvre une '
        'messagerie entre le passager et le conducteur.',
    _MiniMessages.new,
  ),
  Etape(
    'Notez-vous.',
    'À l’arrivée, le passager note le conducteur et le conducteur note le '
        'passager. La confiance se lit des deux côtés.',
    _MiniNotes.new,
  ),
];

/// Une carte pendue à deux fils. Elle descend quand la voiture arrive en
/// ville et se balance avec le défilement.
class CarteEtape extends StatelessWidget {
  const CarteEtape({
    super.key,
    required this.index,
    required this.progress,
    required this.cadre,
    required this.top,
  });

  final int index;
  final SceneProgress progress;
  final CadreMonde cadre;
  final double top;

  @override
  Widget build(BuildContext context) {
    final etape = etapes[index];
    final size = cadre.size;
    final compact = cadre.etroit;
    final width = compact
        ? size.width - 36
        : (size.width * .31).clamp(330.0, 450.0);
    final tight = compact || size.height < 700;
    return Positioned(
      left: compact ? 18 : size.width * .065,
      top: top,
      width: width,
      child: AnimatedBuilder(
        animation: progress,
        builder: (context, child) {
          final s = progress.value;
          final here = Voyage.etape(index, s);
          if (here <= 0) return const SizedBox.shrink();
          final leaving = s > Voyage.departs[index] - .03;
          final t = leaving ? smooth(here) : spring(here);
          return Transform.translate(
            offset: Offset(0, -(1 - t) * size.height * .62),
            child: Transform.rotate(
              alignment: Alignment.topCenter,
              origin: Offset(0, -top),
              angle: progress.swing * .5 + (index.isEven ? -.008 : .008),
              child: child,
            ),
          );
        },
        child: RepaintBoundary(
          child: CustomPaint(
            painter: PaperPainter((canvas, box) {
              final thread = Paint()
                ..color = const Color(0x8A1C2216)
                ..strokeWidth = 1.2;
              for (final x in [box.width * .14, box.width * .86]) {
                canvas.drawLine(Offset(x, -900), Offset(x, 10), thread);
              }
            }, signature: width),
            child: PaperSheet(
              shadows: TripsShadows.lifted,
              seed: index + 2,
              padding: compact
                  ? const EdgeInsets.all(19)
                  : const EdgeInsets.all(28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    etape.titre,
                    style: TripsType.display(
                      tight ? 36 : (width * .145).clamp(48, 64),
                      height: 1,
                    ),
                  ),
                  SizedBox(height: tight ? 6 : 12),
                  Text(
                    etape.texte,
                    style: TextStyle(
                      color: TripsColors.inkSoft,
                      fontSize: compact ? 15 : 17,
                      height: 1.45,
                    ),
                  ),
                  SizedBox(height: tight ? 12 : 20),
                  AnimatedBuilder(
                    animation: progress,
                    builder: (context, _) => etape.maquette(
                      interval(
                        progress.value,
                        Voyage.arrivees[index],
                        Voyage.arrivees[index] + .55,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Les mêmes étapes, posées à plat, pour qui a réduit les animations.
class EtapesFixes extends StatelessWidget {
  const EtapesFixes({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(
      horizontal: pageMargin(context),
      vertical: 48,
    ),
    child: Wrap(
      spacing: 22,
      runSpacing: 22,
      children: [
        for (final etape in etapes)
          PaperSheet(
            width: 340,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(etape.titre, style: TripsType.display(36)),
                const SizedBox(height: 10),
                Text(etape.texte, style: const TextStyle(height: 1.5)),
                const SizedBox(height: 16),
                etape.maquette(1),
              ],
            ),
          ),
      ],
    ),
  );
}

// -----------------------------------------------------------------------------
// Les morceaux d'application
// -----------------------------------------------------------------------------

class _MiniBillet extends StatelessWidget {
  const _MiniBillet(this.t);

  final double t;

  @override
  Widget build(BuildContext context) {
    Widget ticket(String time, String price, Color color) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
      decoration: PaperBox(
        color: color,
        borderRadius: BorderRadius.circular(4),
        boxShadow: TripsShadows.soft,
        seed: 2,
      ),
      child: Row(
        children: [
          Text(time, style: TripsType.data(14)),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Abidjan → Bouaké',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: TripsColors.ink,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text('$price F', style: TripsType.display(17)),
        ],
      ),
    );
    Widget slide(double from, Widget child) => Opacity(
      opacity: interval(t, from, from + .15),
      child: Transform.translate(
        offset: Offset(90 * (1 - spring(interval(t, from, from + .6))), 0),
        child: child,
      ),
    );
    return Column(
      children: [
        slide(0, ticket('07:30', '5 000', TripsColors.sageMist)),
        const SizedBox(height: 8),
        slide(.3, ticket('13:00', '4 500', TripsColors.sageLight)),
      ],
    );
  }
}

class _MiniPlaces extends StatelessWidget {
  const _MiniPlaces(this.t);

  final double t;

  static Path _seat(int seed) => Path()
    ..addPath(
      cutPaperPath(
        const Rect.fromLTWH(6, 0, 32, 30),
        borderRadius: BorderRadius.circular(9),
        seed: seed + 1,
      ),
      Offset.zero,
    )
    ..addPath(
      cutPaperPath(
        const Rect.fromLTWH(1, 26, 42, 20),
        borderRadius: BorderRadius.circular(7),
        seed: seed + 5,
      ),
      Offset.zero,
    );

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < 4; i++)
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: CustomPaint(
            size: const Size(44, 50),
            painter: PaperPainter((canvas, size) {
              final seat = _seat(i);
              PaperPen(canvas).hole(seat, const Color(0xFFE2DDCE));
              if (i != 1 && i != 2) return;
              final from = .15 + .3 * (i - 1);
              final chosen = interval(t, from, from + .45);
              if (chosen <= 0) return;
              canvas.translate(0, -(1 - spring(chosen)) * 60);
              paintPaper(canvas, seat, TripsColors.tomato, lift: 2.5);
            }, signature: t),
          ),
        ),
      const SizedBox(width: 4),
      Expanded(
        child: Opacity(
          opacity: interval(t, .7, 1),
          child: const Align(
            alignment: Alignment.centerLeft,
            child: PaperTag('Confirmée', icon: Icons.check_rounded),
          ),
        ),
      ),
    ],
  );
}

class _MiniMessages extends StatelessWidget {
  const _MiniMessages(this.t);

  final double t;

  @override
  Widget build(BuildContext context) {
    Widget bubble(double from, String text, {required bool mine}) => Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Opacity(
        opacity: interval(t, from, from + .12),
        child: Transform.scale(
          scale: math.max(.01, spring(interval(t, from, from + .5))),
          alignment: mine ? Alignment.bottomRight : Alignment.bottomLeft,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
            decoration: PaperBox(
              color: mine ? TripsColors.sage : TripsColors.greenTint,
              borderRadius: BorderRadius.circular(7),
              boxShadow: TripsShadows.soft,
              seed: text.length,
            ),
            child: Text(
              text,
              style: const TextStyle(color: TripsColors.ink, fontSize: 14.5),
            ),
          ),
        ),
      ),
    );
    return Column(
      children: [
        bubble(0, 'Rendez-vous gare d’Adjamé ?', mine: true),
        const SizedBox(height: 8),
        bubble(.4, 'Parfait, je serai devant à 7 h.', mine: false),
      ],
    );
  }
}

class _MiniNotes extends StatelessWidget {
  const _MiniNotes(this.t);

  final double t;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final (label, from) in const [
        ('Conducteur', 0.0),
        ('Passager', .35),
      ])
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: TripsColors.inkSoft,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              PaperStars(
                (interval(t, from, from + .6) * 5).roundToDouble(),
                size: 21,
              ),
            ],
          ),
        ),
    ],
  );
}
