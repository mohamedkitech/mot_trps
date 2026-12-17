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
import 'package:trips/visiteur/entete_visiteur.dart';
import 'package:trips/widgets/navigation.dart';

/// La fin de l'histoire : les deux moitiés de l'affiche reviennent, se
/// recollent avec du ruban, et la voiture se gare sur la cicatrice.
class SceneFin extends StatefulWidget {
  const SceneFin({super.key});

  static const duree = 1.25;

  @override
  State<SceneFin> createState() => _SceneFinState();
}

class _SceneFinState extends State<SceneFin> {
  final _car = CarSprites();

  @override
  void dispose() {
    _car.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final header = EnteteVisiteur.heightOf(context);
    final ratio = spriteRatio(context);
    return PinnedScene(
      length: SceneFin.duree,
      still: SceneFin.duree,
      minHeight: 540,
      builder: (context, progress) => LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          final compact = size.width < 760;
          final sheet = Rect.fromLTRB(
            compact ? 12 : size.width * .06,
            header + (compact ? 22 : 40),
            size.width - (compact ? 12 : size.width * .06),
            size.height - (compact ? 22 : 46),
          );
          final line = sheet.top + sheet.height * (compact ? .5 : .56);
          final title = compact
              ? (size.width * .19).clamp(50.0, 110.0)
              : math.min(size.width * .112, size.height * .25).clamp(70, 220);
          return CustomPaint(
            painter: PaperPainter(
              (canvas, size) => paintTornSheet(
                canvas,
                size,
                TripsColors.sage,
                seed: 31,
                fibre: TripsColors.sageLight,
              ),
              signature: size,
            ),
            child: ClipRect(
              child: Stack(
                children: [
                  _Moitie(
                    progress: progress,
                    sheet: sheet,
                    line: line,
                    top: true,
                    child: Align(
                      alignment: Alignment.bottomLeft,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          compact ? 20 : 48,
                          10,
                          20,
                          compact ? 62 : 74,
                        ),
                        child: Text(
                          compact ? 'On part\nquand ?' : 'On part quand ?',
                          style: TripsType.display(title * 1.0, height: .92),
                        ),
                      ),
                    ),
                  ),
                  _Moitie(
                    progress: progress,
                    sheet: sheet,
                    line: line,
                    top: false,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          compact ? 20 : 48,
                          compact ? 34 : 40,
                          compact ? 20 : 48,
                          14,
                        ),
                        child: const _Actions(),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(
                        painter: PaperPainter(
                          repaint: progress,
                          (canvas, size) => _paint(
                            canvas,
                            size,
                            progress.value,
                            sheet,
                            line,
                            compact,
                            ratio,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _paint(
    Canvas canvas,
    Size size,
    double s,
    Rect sheet,
    double line,
    bool compact,
    double ratio,
  ) {
    // La cicatrice : le papier recollé garde la trace de la coupe.
    final scar = interval(s, .38, .5);
    if (scar > 0) {
      final cut = Path();
      for (var i = 0; i <= 24; i++) {
        final point = Offset(
          sheet.left + sheet.width * i / 24,
          line + 1.8 * paperNoise(5, i),
        );
        i == 0
            ? cut.moveTo(point.dx, point.dy)
            : cut.lineTo(point.dx, point.dy);
      }
      canvas
        ..drawPath(
          cut.shift(const Offset(0, 1.4)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..color = TripsColors.card.withValues(alpha: scar),
        )
        ..drawPath(
          cut,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.3
            ..color = TripsColors.ink.withValues(alpha: .34 * scar),
        );
    }
    // Les rubans tombent l'un après l'autre.
    for (final (i, at) in const [.1, .36, .64, .9].indexed) {
      if (compact && i == 1) continue;
      final t = interval(s, .52 + i * .07, .64 + i * .07);
      if (t <= 0) continue;
      final width = compact ? 30.0 : 44.0;
      final height = compact ? 82.0 : 116.0;
      canvas
        ..save()
        ..translate(sheet.left + sheet.width * at, line)
        ..rotate(math.pi / 2 + .12 * paperNoise(4, i))
        ..scale(1 + 1.2 * (1 - Curves.easeInCubic.transform(t)))
        ..translate(-height / 2, -width / 2);
      paintPaper(
        canvas,
        tapePath(Size(height, width), seed: i + 2),
        TripsColors.kraft.withValues(alpha: .84 * t),
        lift: 1.4,
        grain: .6,
      );
      canvas.restore();
    }
    // La voiture arrive et se gare.
    final drive = Curves.easeOutCubic.transform(interval(s, .72, 1.2));
    if (drive <= 0) return;
    final scale = compact
        ? .5
        : math.min(size.height / 900, size.width / 1380).clamp(.5, 1.25);
    final stop = sheet.right - (compact ? 92 : 215 * scale);
    final x = -180 * scale + (stop + 180 * scale) * drive;
    canvas
      ..save()
      ..translate(x, line - 2)
      ..scale(scale);
    _car.paint(
      canvas,
      scale: scale * ratio,
      roll: x / scale,
      bounce: math.sin(x / 26) * 1.2 * (1 - drive),
      pitch: .03 * math.sin(math.pi * interval(s, 1.05, 1.22)),
      passengers: 4,
    );
    canvas.restore();
  }
}

/// Une moitié de l'affiche, qui revient à sa place.
class _Moitie extends StatelessWidget {
  const _Moitie({
    required this.progress,
    required this.sheet,
    required this.line,
    required this.top,
    required this.child,
  });

  final SceneProgress progress;
  final Rect sheet;
  final double line;
  final bool top;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final rect = top
        ? Rect.fromLTRB(sheet.left, sheet.top, sheet.right, line)
        : Rect.fromLTRB(sheet.left, line, sheet.right, sheet.bottom);
    final side = top ? -1.0 : 1.0;
    return Positioned.fromRect(
      rect: rect,
      child: AnimatedBuilder(
        animation: progress,
        builder: (context, child) {
          final t = interval(progress.value, -.55, .5);
          final left = 1 - Curves.easeOutCubic.transform(t);
          return Transform.translate(
            offset: Offset(
              side * 60 * left,
              side * MediaQuery.sizeOf(context).height * .8 * left,
            ),
            child: Transform.rotate(angle: side * .16 * left, child: child),
          );
        },
        child: RepaintBoundary(
          child: CustomPaint(
            painter: PaperPainter((canvas, size) {
              // Le bord coupé est le même des deux côtés : il se recolle.
              final cut = [
                for (var i = 0; i <= 24; i++)
                  Offset(
                    size.width * i / 24,
                    (top ? size.height : 0) + 1.8 * paperNoise(5, i),
                  ),
              ];
              final far = top ? 0.0 : size.height;
              final path = Path()
                ..moveTo(0, far)
                ..addPolygon([
                  Offset(1.5, far),
                  ...cut,
                  Offset(size.width - 1, far + 1.5),
                ], true);
              paintPaper(
                canvas,
                path,
                TripsColors.paper,
                shadows: TripsShadows.card,
              );
            }, signature: rect.size),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: TripsSession.instance,
    builder: (context, _) {
      void go(String route) => allerA(context, route);
      final signedIn = TripsSession.instance.signedIn;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            signedIn
                ? 'Votre prochain trajet est peut-être déjà publié.'
                : 'Le compte est gratuit. Un e-mail, un numéro de téléphone, '
                      'et vous voyez tous les trajets publiés.',
            style: const TextStyle(
              color: TripsColors.inkSoft,
              fontSize: 18,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 22),
          Wrap(
            spacing: 18,
            runSpacing: 14,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              PaperButton(
                label: signedIn ? 'Chercher un trajet' : 'Créer un compte',
                large: true,
                onPressed: () =>
                    go(signedIn ? rechercherRoute : '/inscription'),
              ),
              PaperButton(
                label: signedIn ? 'Publier un trajet' : 'Se connecter',
                large: true,
                tone: PaperTone.sage,
                onPressed: () => go(signedIn ? annonceRoute : '/connexion'),
              ),
            ],
          ),
        ],
      );
    },
  );
}
