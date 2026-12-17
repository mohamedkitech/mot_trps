import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/dashboard/app_drawer.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/defilement.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/visiteur/accueil/partage.dart';
import 'package:trips/visiteur/accueil/scene_voyage.dart';
import 'package:trips/visiteur/entete_visiteur.dart';
import 'package:trips/widgets/navigation.dart';

/// Côté conducteur : la voiture vue de dessus remonte l'écran et ses sièges se
/// remplissent.
class SceneConducteur extends StatefulWidget {
  const SceneConducteur({super.key});

  static const duree = 1.7;

  @override
  State<SceneConducteur> createState() => _SceneConducteurState();
}

class _SceneConducteurState extends State<SceneConducteur> {
  final _atelier = SpriteAtelier();

  static const _places = 3;

  @override
  void initState() {
    super.initState();
    for (var i = 0; i <= _places; i++) {
      _atelier.add(
        ('auto', i),
        const Rect.fromLTRB(-110, -180, 130, 190),
        (canvas) => paintCarFromAbove(canvas, filled: i.toDouble()),
      );
    }
    for (var i = 0; i < 3; i++) {
      _atelier.add(('arbre', i), const Rect.fromLTRB(-80, -80, 95, 100), (
        canvas,
      ) {
        // Une cime vue du ciel.
        final pen = PaperPen(canvas);
        for (var r = 0; r < 3; r++) {
          pen.circle(
            Offset(-r * 5.0, -r * 6.0),
            56 - r * 17,
            const [TripsColors.moss, TripsColors.sageMid, TripsColors.sage][r],
            lift: 7 - r * 2,
            seed: i * 4 + r + 1,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _atelier.dispose();
    super.dispose();
  }

  static int _remplis(double s) {
    var count = 0;
    for (var i = 0; i < _places; i++) {
      if (s > .22 + i * .34) count++;
    }
    return count;
  }

  void _paint(Canvas canvas, Size size, double s, _Cadre cadre, double ratio) {
    final k = cadre.echelle;
    final scale = k * ratio;
    final x = cadre.routeX;
    final half = 112 * k;
    final road = Rect.fromLTRB(x - half, -60, x + half, size.height + 20);
    // Le ruban de route traverse la feuille.
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(0, -8, size.width, size.height));
    paintPaper(
      canvas,
      cutPaperPath(road, wobble: 3, seed: 5),
      TripsColors.forest,
      lift: 7,
    );
    final run = s * size.height * 1.15;
    const dash = 58.0;
    const gap = 44.0;
    final step = (dash + gap) * k;
    final line = Paint()
      ..color = TripsColors.paper
      ..strokeWidth = 6 * k;
    for (var y = (run % step) - step; y < size.height; y += step) {
      canvas.drawLine(Offset(x, y), Offset(x, y + dash * k), line);
    }
    // Les arbres défilent de chaque côté.
    final lane = size.height + 260 * k;
    for (var i = 0; i < 7; i++) {
      final side = i.isEven ? -1 : 1;
      // Sur téléphone, le titre occupe la gauche : pas d'arbre dessous.
      if (cadre.compact && side < 0) continue;
      final y = (i * lane / 7 + run * 1.06) % lane - 130 * k;
      final away =
          half +
          (74 + 46 * paperNoise(3, i).abs()) * k * (i % 3 == 0 ? 1.3 : 1);
      canvas
        ..save()
        ..translate(x + side * away, y)
        ..scale(k * (.82 + .3 * paperNoise(8, i)));
      _atelier[('arbre', i % 3)].paint(canvas, scale: scale);
      canvas.restore();
    }
    // La voiture tangue un peu ; elle s'enfonce à chaque passager.
    final count = _remplis(s);
    var dip = 0.0;
    for (var i = 0; i < _places; i++) {
      dip += math.sin(math.pi * interval(s, .22 + i * .34, .36 + i * .34));
    }
    final enter = 1 - spring(interval(s, -.5, .15));
    final leave = Curves.easeInCubic.transform(
      interval(s, SceneConducteur.duree - .1, SceneConducteur.duree + .9),
    );
    canvas
      ..translate(
        x + math.sin(s * 5) * 7 * k,
        cadre.autoY + enter * size.height * .7 - leave * size.height,
      )
      ..rotate(math.cos(s * 5) * .02)
      ..scale(k * 1.12 * (1 + .05 * dip));
    _atelier[('auto', count)].paint(canvas, scale: scale * 1.12);
    canvas.restore();
  }

  @override
  Widget build(BuildContext context) {
    final ratio = spriteRatio(context);
    final header = EnteteVisiteur.heightOf(context);
    return PinnedScene(
      length: SceneConducteur.duree,
      still: SceneConducteur.duree - .3,
      minHeight: 560,
      builder: (context, progress) => LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          final cadre = _Cadre(size, header);
          final title = Text(
            'Vous partez ?\nEmmenez\ndu monde.',
            style: TripsType.display(
              cadre.titre,
              color: TripsColors.card,
              height: .93,
            ),
          );
          final sheet = PaperSheet(
            width: cadre.compact ? null : 430,
            padding: EdgeInsets.all(cadre.compact ? 18 : 26),
            angle: cadre.compact ? 0 : -.008,
            seed: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _Recette(progress: progress, places: _remplis),
                const SizedBox(height: 10),
                Text(
                  'Vous fixez le prix de la place et le nombre de sièges. Les '
                  'réservations arrivent toutes seules, et vous parlez à vos '
                  'passagers avant de partir.',
                  style: TextStyle(
                    color: TripsColors.inkSoft,
                    fontSize: cadre.compact ? 15 : 17,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 18),
                PaperButton(
                  label: 'Publier un trajet',
                  icon: Icons.add_road_rounded,
                  tone: PaperTone.forest,
                  expanded: cadre.compact,
                  onPressed: () => allerA(
                    context,
                    TripsSession.instance.signedIn
                        ? annonceRoute
                        : '/inscription',
                  ),
                ),
              ],
            ),
          );
          return CustomPaint(
            painter: PaperPainter((canvas, size) {
              paintTornSheet(
                canvas,
                size,
                TripsColors.tomato,
                seed: 21,
                fibre: TripsColors.tomatoSoft,
              );
            }, signature: size),
            child: CustomPaint(
              painter: PaperPainter(
                repaint: progress,
                (canvas, size) =>
                    _paint(canvas, size, progress.value, cadre, ratio),
              ),
              child: Padding(
                padding: cadre.texte,
                child: cadre.compact
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [title, const Spacer(), sheet],
                      )
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [title, const SizedBox(height: 34), sheet],
                      ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Cadre {
  _Cadre(this.size, this.header);

  final Size size;
  final double header;

  bool get compact => size.width < 820;
  double get echelle => compact
      ? size.height / 1350
      : math.min(size.height / 760, size.width / 1180);
  double get routeX => size.width * (compact ? .76 : .745);
  double get autoY => compact
      ? header + size.height * .25
      : header + (size.height - header) * .5;
  double get titre => compact
      ? (size.width * .125).clamp(38, 70)
      : math.min(size.width * .072, size.height * .125).clamp(48, 128);
  EdgeInsets get texte => compact
      ? EdgeInsets.fromLTRB(18, header + 28, 18, 20)
      : EdgeInsets.fromLTRB(size.width * .065, header, size.width * .45, 0);
}

/// Le compte du conducteur, qui monte avec les sièges occupés.
class _Recette extends StatelessWidget {
  const _Recette({required this.progress, required this.places});

  final SceneProgress progress;
  final int Function(double s) places;

  static const _prix = 5000;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: progress,
    builder: (context, _) {
      final count = places(progress.value);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(end: count * _prix * 1.0),
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) => Text(
              '${PartDeChacun.montant((value / 100).round() * 100)} FCFA',
              style: TripsType.display(46, height: 1),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Exemple : $count place${count > 1 ? 's' : ''} '
            'prise${count > 1 ? 's' : ''} à 5 000 FCFA',
            style: const TextStyle(
              color: TripsColors.muted,
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      );
    },
  );
}
