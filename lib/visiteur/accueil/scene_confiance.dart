import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/defilement.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/visiteur/accueil/partage.dart';
import 'package:trips/visiteur/entete_visiteur.dart';

/// La confiance, assemblée pièce par pièce : une carte de membre se construit
/// au défilement, puis le tampon tombe.
class SceneConfiance extends StatefulWidget {
  const SceneConfiance({super.key});

  static const duree = 1.8;

  @override
  State<SceneConfiance> createState() => _SceneConfianceState();
}

const _faits = [
  (
    'Les pièces sont vérifiées à la main.',
    'Pièce d’identité, selfie, permis pour conduire : une personne de '
        'l’équipe les examine avant de tamponner le compte.',
  ),
  (
    'Les avis viennent de vrais trajets.',
    'On ne note que les personnes avec qui on a voyagé, une fois le trajet '
        'terminé. Dans les deux sens.',
  ),
  (
    'Un trajet ne disparaît pas.',
    'Ni le conducteur ni le passager ne peuvent annuler dans leur coin : '
        'seule l’équipe YaPlace le peut, avec un motif.',
  ),
];

/// Une pièce de la carte : d'où elle vient, et quand elle se pose.
class _Morceau {
  const _Morceau(
    this.key,
    this.bounds,
    this.draw, {
    required this.from,
    required this.angle,
    required this.start,
  });

  final String key;
  final Rect bounds;
  final void Function(Canvas canvas) draw;
  final Offset from;
  final double angle;
  final double start;
}

class _SceneConfianceState extends State<SceneConfiance> {
  final _atelier = SpriteAtelier();
  late final List<_Morceau> _morceaux;

  static const _carte = Size(480, 300);
  static const _tampon = 1.02;

  @override
  void initState() {
    super.initState();
    _morceaux = [
      _Morceau(
        'fond',
        const Rect.fromLTRB(-20, -20, 520, 340),
        (canvas) => paintPaper(
          canvas,
          cutPaperPath(
            Offset.zero & _carte,
            borderRadius: BorderRadius.circular(12),
            wobble: 2,
            seed: 4,
          ),
          TripsColors.sage,
          lift: 8,
        ),
        from: const Offset(-420, 240),
        angle: -.5,
        start: -.42,
      ),
      _Morceau(
        'papier',
        const Rect.fromLTRB(0, 46, 500, 310),
        (canvas) => paintPaper(
          canvas,
          cutPaperPath(
            const Rect.fromLTWH(16, 62, 448, 222),
            borderRadius: BorderRadius.circular(6),
            seed: 8,
          ),
          TripsColors.card,
          lift: 2.5,
        ),
        from: const Offset(360, 300),
        angle: .4,
        start: -.22,
      ),
      _Morceau(
        'titre',
        const Rect.fromLTRB(0, 4, 320, 64),
        (canvas) => _write(
          canvas,
          'Carte de membre',
          const Offset(22, 16),
          29,
          TripsColors.ink,
        ),
        from: const Offset(0, -260),
        angle: -.12,
        start: -.05,
      ),
      _Morceau(
        'photo',
        const Rect.fromLTRB(20, 66, 180, 288),
        (canvas) {
          const frame = Rect.fromLTWH(34, 80, 124, 168);
          paintPaper(
            canvas,
            cutPaperPath(frame, borderRadius: BorderRadius.circular(4)),
            TripsColors.tomatoSoft,
            lift: 3,
          );
          canvas
            ..save()
            ..clipPath(cutPaperPath(frame.deflate(1)))
            ..translate(96, 378)
            ..scale(1.68);
          paintPerson(
            canvas,
            style: 1,
            clothes: TripsColors.tomato,
            accent: TripsColors.paper,
          );
          canvas.restore();
        },
        from: const Offset(-380, -120),
        angle: -.7,
        start: .08,
      ),
      _Morceau(
        'nom',
        const Rect.fromLTRB(170, 72, 460, 130),
        (canvas) => _write(
          canvas,
          'Votre nom',
          const Offset(178, 76),
          40,
          TripsColors.ink,
        ),
        from: const Offset(380, -140),
        angle: .3,
        start: .2,
      ),
      for (var i = 0; i < 3; i++)
        _Morceau(
          'ligne$i',
          Rect.fromLTRB(170, 124 + i * 30.0, 450, 162 + i * 30.0),
          (canvas) {
            final y = 142 + i * 30.0;
            PaperPen(canvas).circle(
              Offset(189, y),
              9.5,
              TripsColors.sage,
              lift: 1.6,
              seed: i + 2,
            );
            canvas.drawPath(
              Path()
                ..moveTo(184.5, y)
                ..lineTo(188, y + 3.8)
                ..lineTo(194, y - 4),
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 2.4
                ..strokeCap = StrokeCap.round
                ..strokeJoin = StrokeJoin.round
                ..color = TripsColors.ink,
            );
            _write(
              canvas,
              const ['Pièce d’identité', 'Selfie', 'Permis de conduire'][i],
              Offset(207, y - 11),
              18,
              TripsColors.inkSoft,
              body: true,
            );
          },
          from: Offset(430, 40.0 - i * 60),
          angle: .2,
          start: .34 + i * .1,
        ),
      for (var i = 0; i < 5; i++)
        _Morceau(
          'etoile$i',
          Rect.fromLTRB(174 + i * 26.0, 232, 214 + i * 26.0, 276),
          (canvas) => paintPaper(
            canvas,
            starPath(Offset(191 + i * 26.0, 249), 12.5, seed: i + 1),
            TripsColors.tomato,
            lift: 2,
          ),
          from: Offset(60.0 * i - 80, 280),
          angle: 2.2,
          start: .62 + i * .05,
        ),
    ];
    for (final morceau in _morceaux) {
      _atelier.add(morceau.key, morceau.bounds, morceau.draw);
    }
    _atelier.add(
      'tampon',
      const Rect.fromLTRB(-150, -60, 150, 60),
      _paintStamp,
    );
  }

  @override
  void dispose() {
    _atelier.dispose();
    super.dispose();
  }

  static void _write(
    Canvas canvas,
    String text,
    Offset at,
    double size,
    Color color, {
    bool body = false,
  }) {
    TextPainter(
        text: TextSpan(
          text: text,
          style: body
              ? TextStyle(
                  fontFamily: TripsType.family,
                  fontSize: size,
                  height: 1.2,
                  color: color,
                  fontWeight: FontWeight.w600,
                )
              : TripsType.display(size, color: color, height: 1.1),
        ),
        textDirection: TextDirection.ltr,
      )
      ..layout()
      ..paint(canvas, at)
      ..dispose();
  }

  static void _paintStamp(Canvas canvas) {
    final text = TextPainter(
      text: TextSpan(
        text: 'VÉRIFIÉ',
        style: TripsType.display(50, color: TripsColors.tomatoDark, height: 1),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final frame = Rect.fromCenter(
      center: Offset.zero,
      width: text.width + 44,
      height: 78,
    );
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..color = TripsColors.tomatoDark;
    canvas
      ..drawPath(
        cutPaperPath(frame, borderRadius: BorderRadius.circular(9)),
        ink..strokeWidth = 5,
      )
      ..drawPath(
        cutPaperPath(
          frame.deflate(8),
          borderRadius: BorderRadius.circular(4),
          seed: 4,
        ),
        ink..strokeWidth = 1.8,
      );
    text
      ..paint(canvas, Offset(-text.width / 2, -text.height / 2))
      ..dispose();
    // L'encre n'a pas pris partout.
    final speck = Paint()..color = TripsColors.card;
    for (var i = 0; i < 190; i++) {
      canvas.drawCircle(
        Offset(
          paperNoise(3, i) * frame.width / 2,
          paperNoise(9, i) * frame.height / 2,
        ),
        .5 + paperNoise(5, i).abs() * 1.1,
        speck,
      );
    }
  }

  void _paint(Canvas canvas, Size size, double s, _Cadre cadre, double ratio) {
    final k = cadre.echelle;
    final scale = k * ratio;
    // Le coup de tampon secoue la carte.
    final shock = interval(s, _tampon, _tampon + .16);
    final shake = shock > 0 && shock < 1
        ? math.sin(shock * math.pi * 5) * (1 - shock) * 7
        : 0.0;
    canvas
      ..save()
      ..translate(cadre.centre.dx, cadre.centre.dy + shake * k)
      ..rotate(-.035 + shake * .0012)
      ..scale(k)
      ..translate(-_carte.width / 2, -_carte.height / 2);
    for (final morceau in _morceaux) {
      final t = interval(s, morceau.start, morceau.start + .34);
      if (t <= 0) continue;
      final left = 1 - spring(t);
      final centre = morceau.bounds.center;
      canvas
        ..save()
        ..translate(
          centre.dx + morceau.from.dx * left,
          centre.dy + morceau.from.dy * left,
        )
        ..rotate(morceau.angle * left)
        ..scale(1 + .35 * left.clamp(0.0, 1.0))
        ..translate(-centre.dx, -centre.dy);
      _atelier[morceau.key].paint(
        canvas,
        scale: scale,
        opacity: interval(t, 0, .12),
      );
      canvas.restore();
    }
    final hit = interval(s, _tampon - .16, _tampon);
    if (hit > 0) {
      final fall = Curves.easeInCubic.transform(hit);
      canvas
        ..translate(408, 234)
        ..rotate(-.27)
        ..scale(ui.lerpDouble(2.6, .74, fall)!);
      _atelier['tampon'].paint(canvas, scale: scale, opacity: hit * .92);
    }
    canvas.restore();
  }

  @override
  Widget build(BuildContext context) {
    final ratio = spriteRatio(context);
    final header = EnteteVisiteur.heightOf(context);
    return PinnedScene(
      length: SceneConfiance.duree,
      still: SceneConfiance.duree,
      minHeight: MediaQuery.sizeOf(context).width < 820 ? 700 : 540,
      builder: (context, progress) => LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          final cadre = _Cadre(size, header);
          return CustomPaint(
            painter: PaperPainter(
              (canvas, size) =>
                  paintTornSheet(canvas, size, TripsColors.paper, seed: 12),
              signature: size,
            ),
            foregroundPainter: PaperPainter(
              repaint: progress,
              (canvas, size) =>
                  _paint(canvas, size, progress.value, cadre, ratio),
            ),
            child: Padding(
              padding: cadre.texte,
              child: Column(
                mainAxisAlignment: cadre.compact
                    ? MainAxisAlignment.start
                    : MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'On monte avec quelqu’un, pas avec un inconnu.',
                    style: TripsType.display(cadre.titre, height: .98),
                  ),
                  SizedBox(height: cadre.compact ? 14 : 32),
                  for (var i = 0; i < _faits.length; i++)
                    _Fait(
                      progress: progress,
                      start: .1 + i * .36,
                      titre: _faits[i].$1,
                      texte: _faits[i].$2,
                      compact: cadre.compact,
                    ),
                ],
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
      ? math.min(size.width * .84 / 480, size.height * .27 / 300)
      : math.min(size.width * .4 / 480, (size.height - header) * .62 / 300);

  Offset get centre => compact
      ? Offset(size.width / 2, header + 26 + 150 * echelle + 12)
      : Offset(size.width * .28, header + (size.height - header) * .5);

  EdgeInsets get texte => compact
      ? EdgeInsets.fromLTRB(20, header + 300 * echelle + 62, 20, 12)
      : EdgeInsets.fromLTRB(size.width * .535, header, size.width * .065, 0);

  double get titre => compact
      ? (size.width * .084).clamp(28, 44)
      : math.min(size.width * .045, size.height * .085).clamp(34, 74);
}

class _Fait extends StatelessWidget {
  const _Fait({
    required this.progress,
    required this.start,
    required this.titre,
    required this.texte,
    required this.compact,
  });

  final SceneProgress progress;
  final double start;
  final String titre;
  final String texte;
  final bool compact;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: progress,
    builder: (context, child) {
      final t = interval(progress.value, start, start + .3);
      return Opacity(
        opacity: .16 + .84 * smooth(t),
        child: Transform.translate(
          offset: Offset(26 * (1 - spring(t)), 0),
          child: child,
        ),
      );
    },
    child: Padding(
      padding: EdgeInsets.only(bottom: compact ? 12 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titre,
            style: TripsType.display(compact ? 19 : 25, height: 1.12),
          ),
          SizedBox(height: compact ? 3 : 7),
          Text(
            texte,
            style: TextStyle(
              color: TripsColors.inkSoft,
              fontSize: compact ? 14.5 : 17,
              height: 1.45,
            ),
          ),
        ],
      ),
    ),
  );
}
