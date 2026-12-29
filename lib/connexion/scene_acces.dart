import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/defilement.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/page.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/papier/villes.dart';
import 'package:trips/theme/trips_theme.dart';

/// Le décor de la connexion et de l'inscription. Il suit le formulaire :
///
/// - à la connexion, la voiture attend devant une barrière. Le feu change avec
///   la saisie, et la barrière se lève quand la session s'ouvre ;
/// - à l'inscription, chaque réponse charge un bagage sur le toit.
///
/// Une fois la porte ouverte, la voiture part.
class SceneAcces extends StatefulWidget {
  const SceneAcces({
    super.key,
    required this.barriere,
    required this.etape,
    required this.ouvert,
    required this.refus,
    required this.largeurLibre,
    required this.hauteurRoute,
    required this.echelle,
  });

  /// Barrière et feu (connexion) ou bagages (inscription).
  final bool barriere;

  /// Connexion : 0 feu rouge, 1 orange, 2 vert. Inscription : bagages chargés,
  /// de 0 à 4.
  final int etape;

  /// La session est ouverte : la voiture s'en va.
  final bool ouvert;

  /// Augmente à chaque refus : la barrière tremble.
  final int refus;

  /// Largeur que le formulaire laisse au décor, depuis la gauche.
  final double largeurLibre;

  /// Distance entre la route et le bas.
  final double hauteurRoute;
  final double echelle;

  /// Durée entre l'ouverture et le départ complet de la voiture.
  static const depart = Duration(milliseconds: 1500);

  @override
  State<SceneAcces> createState() => _SceneAccesState();
}

class _SceneAccesState extends State<SceneAcces> with TickerProviderStateMixin {
  late final _entree = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  );
  late final _etape = AnimationController.unbounded(
    vsync: this,
    value: widget.etape.toDouble(),
  );
  late final _sortie = AnimationController(
    vsync: this,
    duration: SceneAcces.depart,
  );
  late final _refus = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 620),
  );
  // Le moteur tourne : la voiture vibre, la fumée monte, les nuages glissent.
  late final _ralenti = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  );

  final _voiture = CarSprites(luggage: false);
  final _atelier = SpriteAtelier();
  late final PaperCity _ville = widget.barriere ? bouake : abidjan;

  @override
  void initState() {
    super.initState();
    for (final (i, layer) in _ville.layers.indexed) {
      _atelier.add(
        i,
        Rect.fromLTRB(
          -_ville.width / 2 - 60,
          -_ville.height - 60,
          _ville.width / 2 + 60,
          40,
        ),
        (canvas) => layer(PaperPen(canvas)),
      );
    }
    _atelier
      ..add(
        'nuage',
        const Rect.fromLTRB(-100, -80, 110, 30),
        (canvas) => paintCloud(canvas, width: 138, seed: 3, lift: 7),
      )
      ..add(
        'petit nuage',
        const Rect.fromLTRB(-80, -60, 80, 30),
        (canvas) => paintCloud(canvas, width: 92, seed: 2),
      )
      ..add(
        'arbre',
        const Rect.fromLTRB(-70, -160, 80, 20),
        (canvas) => paintTree(canvas, seed: 4),
      )
      ..add(
        'palmier',
        const Rect.fromLTRB(-110, -220, 120, 20),
        (canvas) => paintPalm(canvas, seed: 2),
      )
      ..add('guérite', const Rect.fromLTRB(-70, -220, 110, 30), _paintBooth);
    for (final (i, bag) in _bagages.indexed) {
      _atelier.add(
        'bagage $i',
        const Rect.fromLTRB(-40, -40, 44, 30),
        (canvas) => bag.draw(PaperPen(canvas)),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _entree.value = 1;
      _ralenti.stop();
    } else {
      if (_entree.isDismissed) unawaited(_entree.forward());
      if (!_ralenti.isAnimating) unawaited(_ralenti.repeat());
    }
  }

  @override
  void didUpdateWidget(SceneAcces oldWidget) {
    super.didUpdateWidget(oldWidget);
    final still = reduceMotion(context);
    if (oldWidget.etape != widget.etape) {
      if (still) {
        _etape.value = widget.etape.toDouble();
      } else {
        unawaited(
          _etape.animateTo(
            widget.etape.toDouble(),
            duration: const Duration(milliseconds: 760),
          ),
        );
      }
    }
    if (oldWidget.refus != widget.refus && !still) {
      unawaited(_refus.forward(from: 0));
    }
    if (!oldWidget.ouvert && widget.ouvert) {
      still ? _sortie.value = 1 : unawaited(_sortie.forward());
    }
  }

  @override
  void dispose() {
    _entree.dispose();
    _etape.dispose();
    _sortie.dispose();
    _refus.dispose();
    _ralenti.dispose();
    _voiture.dispose();
    _atelier.dispose();
    super.dispose();
  }

  /// La cabine du garde, vitre ouverte.
  void _paintBooth(Canvas canvas) {
    final pen = PaperPen(canvas)
      ..rect(
        const Rect.fromLTRB(-46, -150, 46, 4),
        TripsColors.card,
        lift: 5,
        radius: 3,
        seed: 3,
      )
      ..rect(
        const Rect.fromLTRB(-46, -52, 46, -42),
        TripsColors.tomato,
        lift: 1,
      );
    final window = cutPaperPath(
      const Rect.fromLTRB(-32, -126, 32, -60),
      borderRadius: BorderRadius.circular(4),
      seed: 2,
    );
    pen.hole(window, TripsColors.forest);
    canvas
      ..save()
      ..clipPath(window)
      ..translate(2, 8)
      ..scale(.72);
    paintPerson(
      canvas,
      style: 2,
      clothes: TripsColors.sageMid,
      accent: TripsColors.tomato,
      lift: 2,
    );
    canvas.restore();
    // L'auvent, à bandes découpées en feston.
    for (var i = 0; i < 6; i++) {
      final x = -60.0 + i * 20;
      pen.piece(
        Path()
          ..moveTo(x, -168)
          ..lineTo(x + 20, -168)
          ..lineTo(x + 20, -142)
          ..quadraticBezierTo(x + 10, -126, x, -142)
          ..close(),
        i.isEven ? TripsColors.tomato : TripsColors.card,
        lift: 2.4,
      );
    }
    pen.rect(
      const Rect.fromLTRB(-62, -176, 62, -164),
      TripsColors.forest,
      lift: 2,
      radius: 2,
    );
  }

  void _paintSignal(Canvas canvas, double step, double go) {
    final pen = PaperPen(canvas)
      ..rect(const Rect.fromLTRB(-4, -120, 4, 3), TripsColors.forest, lift: 2)
      ..rect(
        const Rect.fromLTRB(-19, -212, 19, -116),
        TripsColors.forest,
        radius: 7,
        lift: 4,
        seed: 5,
      );
    final green = math.max(interval(step, 1.4, 2), go);
    final amber = interval(step, .4, 1) * (1 - green);
    final red = (1 - interval(step, .4, 1)) * (1 - go);
    for (final (y, color, level) in [
      (-195.0, TripsColors.tomato, red),
      (-164.0, TripsColors.kraft, amber),
      (-133.0, TripsColors.sageLight, green),
    ]) {
      pen.circle(
        Offset(0, y),
        11.5,
        Color.lerp(const Color(0xFF465336), color, level)!,
        lift: 1 + level * 1.6,
      );
    }
  }

  void _paintBarrier(Canvas canvas, double lift, double shake) {
    final pen = PaperPen(canvas);
    final angle =
        lift * 1.36 + shake * math.sin(_refus.value * math.pi * 9) * .07;
    canvas
      ..save()
      ..translate(0, -58)
      ..rotate(angle);
    // Le contrepoids, puis le bras rayé.
    pen
      ..rect(
        const Rect.fromLTRB(4, -11, 34, 11),
        TripsColors.forest,
        radius: 3,
        lift: 4,
      )
      ..rect(
        const Rect.fromLTRB(-196, -7, 10, 7),
        TripsColors.card,
        radius: 3,
        lift: 5,
        seed: 4,
      );
    for (var i = 0; i < 5; i++) {
      final x = -190.0 + i * 40;
      pen.poly(
        [
          Offset(x + 6, -7),
          Offset(x + 25, -7),
          Offset(x + 19, 7),
          Offset(x, 7),
        ],
        TripsColors.tomato,
        lift: .7,
        seed: i + 1,
        wobble: .5,
      );
    }
    canvas.restore();
    pen
      ..rect(
        const Rect.fromLTRB(-11, -70, 11, 5),
        TripsColors.forest,
        radius: 3,
        lift: 4,
        seed: 7,
      )
      ..circle(const Offset(0, -58), 6, TripsColors.kraft, lift: 1.4);
  }

  void _paint(Canvas canvas, Size size) {
    paintMat(canvas, size);
    final s = widget.echelle;
    final ratio = spriteRatio(context);
    final t = _entree.value;
    final ground = size.height - widget.hauteurRoute;
    final free = widget.largeurLibre;
    final idle = _ralenti.value * 2 * math.pi;
    final exit = _sortie.value;

    // Les nuages pendent à leur fil.
    for (final (i, (key, x, y)) in [
      ('nuage', free * .22, ground - 360 * s),
      ('petit nuage', free * .62, ground - 430 * s),
      if (size.width > 1000) ('nuage', size.width * .9, ground - 470 * s),
    ].indexed) {
      final drop = spring(interval(t, .1 + i * .08, .62 + i * .08));
      final sway = math.sin(idle + i * 2) * 7;
      final at = Offset(x + sway, math.max(70, y) * drop - 60 * (1 - drop));
      canvas
        ..drawLine(
          Offset(at.dx - sway * .6, -4),
          Offset(at.dx, at.dy - 18 * s),
          Paint()
            ..color = TripsColors.ink.withValues(alpha: .24)
            ..strokeWidth = 1,
        )
        ..save()
        ..translate(at.dx, at.dy)
        ..rotate(sway * .004)
        ..scale(s);
      _atelier[key].paint(canvas, scale: s * ratio);
      canvas.restore();
    }

    for (final (i, (color, height, seed)) in const [
      (Color(0xFF93A77E), 74.0, 5),
      (Color(0xFF879C71), 42.0, 9),
    ].indexed) {
      final rise = Curves.easeOutCubic.transform(
        interval(t, i * .08, .5 + i * .08),
      );
      final path = Path()..moveTo(-40, ground + 8);
      for (var x = -40.0; x <= size.width + 40; x += 22) {
        path.lineTo(
          x,
          ground + 8 - (height * s + hillHeight(x, seed, 24 * s, 680)) * rise,
        );
      }
      path
        ..lineTo(size.width + 40, ground + 8)
        ..close();
      paintPaper(canvas, path, color, lift: 2.5, grain: .5);
    }

    void stand(String key, double x, double start, {double scale = 1}) {
      final up = interval(t, start, start + .4);
      if (up <= 0) return;
      final k = s * scale;
      canvas
        ..save()
        ..translate(x, ground + 3)
        ..scale(k);
      popUp(
        canvas,
        spring(up),
        () => _atelier[key].paint(canvas, scale: k * ratio),
      );
      canvas.restore();
    }

    // La ville, au fond.
    final cityScale = math.min(s * .74, free / (_ville.width * 1.16));
    for (var i = 0; i < _ville.layers.length; i++) {
      final up = interval(t, .14 + i * .05, .56 + i * .05);
      if (up <= 0) continue;
      canvas
        ..save()
        ..translate(free * .5, ground + 2)
        ..scale(cityScale);
      popUp(
        canvas,
        spring(up),
        () => _atelier[i].paint(canvas, scale: cityScale * ratio),
      );
      canvas.restore();
    }
    stand('arbre', free * .05, .2, scale: 1.1);
    stand('palmier', free * .93, .28, scale: .9);

    // La route.
    paintPaper(
      canvas,
      cutPaperPath(
        Rect.fromLTRB(-14, ground, size.width + 14, size.height + 20),
        wobble: 2,
        step: 160,
        seed: 9,
      ),
      TripsColors.forest,
      shadows: TripsShadows.card,
    );
    final lane = ground + math.min(58 * s, widget.hauteurRoute * .56);
    final dash = Paint()
      ..color = TripsColors.paper
      ..strokeWidth = 4 * s;
    for (var x = 8.0; x < size.width; x += 66 * s) {
      canvas.drawLine(Offset(x, lane), Offset(x + 34 * s, lane), dash);
    }

    final gate = free * (widget.barriere ? .8 : .86);
    if (widget.barriere) {
      stand('guérite', gate + 64 * s, .34);
      final up = spring(interval(t, .4, .78));
      canvas
        ..save()
        ..translate(gate + 2 * s, ground + 4)
        ..scale(s);
      popUp(canvas, up, () {
        _paintSignal(canvas, _etape.value, interval(exit, 0, .12));
      });
      canvas.restore();
    }

    // La voiture arrive, attend, puis s'en va.
    final rest = widget.barriere ? gate - 352 * s : free * .46;
    final arrive = Curves.easeOutCubic.transform(interval(t, .1, .86));
    final leave = Curves.easeInCubic.transform(
      interval(exit, widget.barriere ? .26 : .12, 1),
    );
    final x =
        -190 * s +
        (math.max(128 * s, rest) + 190 * s) * arrive +
        (size.width + 320 * s) * leave;
    final waiting = (1 - leave) * arrive;
    final hum = reduceMotion(context)
        ? 0.0
        : math.sin(_ralenti.value * math.pi * 2 * 70) * .7 * waiting;
    canvas
      ..save()
      ..translate(x, ground + widget.hauteurRoute.clamp(0, 70) * .2)
      ..scale(s);
    // La fumée du pot, trois ronds de papier.
    if (arrive > .9 && leave < .4 && !reduceMotion(context)) {
      for (var i = 0; i < 3; i++) {
        final p = (_ralenti.value * 9 + i / 3) % 1;
        canvas.drawPath(
          cutPaperCircle(
            Offset(-132 - p * 46, -22 - p * 26),
            4 + p * 8,
            seed: i + 2,
          ),
          Paint()
            ..color = TripsColors.card.withValues(
              alpha: .6 * (1 - p) * (1 - leave * 2.5).clamp(0, 1),
            ),
        );
      }
    }
    final tilt = -.05 * math.sin(math.pi * interval(exit, .2, .5));
    if (!widget.barriere) _paintLuggage(canvas, s * ratio, hum);
    _voiture.paint(
      canvas,
      scale: s * ratio,
      roll: x / s,
      bounce: hum,
      pitch: tilt,
      passengers: widget.barriere ? 1 : 2,
    );
    canvas.restore();

    if (widget.barriere) {
      final up = spring(interval(t, .46, .84));
      canvas
        ..save()
        ..translate(gate - 40 * s, ground + 12 * s)
        ..scale(s);
      popUp(canvas, up, () {
        _paintBarrier(
          canvas,
          spring(interval(exit, .04, .4)),
          _refus.isAnimating ? 1 - _refus.value : 0,
        );
      });
      canvas.restore();
    }
  }

  void _paintLuggage(Canvas canvas, double scale, double hum) {
    canvas.drawLine(
      Offset(-62, -113 + hum),
      Offset(34, -113 + hum),
      Paint()
        ..color = TripsColors.forest
        ..strokeWidth = 3,
    );
    for (var i = 0; i < _bagages.length; i++) {
      final drop = interval(_etape.value, i.toDouble(), i + 1.0);
      if (drop <= 0) continue;
      final settled = drop >= 1 ? 1.0 : spring(drop);
      final bag = _bagages[i];
      canvas
        ..save()
        ..translate(
          bag.at.dx + 60 * (1 - settled),
          bag.at.dy + hum - 230 * (1 - settled),
        )
        ..rotate(.7 * (1 - settled));
      _atelier['bagage $i'].paint(
        canvas,
        scale: scale,
        opacity: interval(drop, 0, .14),
      );
      canvas.restore();
    }
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: CustomPaint(
        painter: PaperPainter(
          repaint: Listenable.merge([
            _entree,
            _etape,
            _sortie,
            _refus,
            _ralenti,
          ]),
          _paint,
          signature: (widget.largeurLibre, widget.hauteurRoute, widget.echelle),
        ),
        size: Size.infinite,
      ),
    ),
  );
}

class _Bagage {
  const _Bagage(this.at, this.draw);

  /// Centre du bagage, dans le repère de la voiture.
  final Offset at;
  final void Function(PaperPen pen) draw;
}

/// Un bagage par réponse : une valise, un sac, un colis, une malle, un carton
/// à chapeau.
final _bagages = [
  _Bagage(const Offset(-33, -127), (pen) {
    pen
      ..rect(
        const Rect.fromLTWH(-22, -14, 44, 28),
        TripsColors.kraft,
        radius: 4,
        lift: 4,
      )
      ..rect(
        const Rect.fromLTWH(-10, -14, 5, 28),
        TripsColors.kraftDark,
        lift: .6,
      )
      ..rect(
        const Rect.fromLTWH(6, -14, 5, 28),
        TripsColors.kraftDark,
        lift: .6,
      );
  }),
  _Bagage(const Offset(12, -124), (pen) {
    pen
      ..rect(
        const Rect.fromLTWH(-19, -10, 38, 21),
        TripsColors.moss,
        radius: 9,
        lift: 4,
      )
      ..rect(
        const Rect.fromLTWH(-4, -10.5, 8, 22),
        TripsColors.sageLight,
        lift: .6,
      );
  }),
  _Bagage(const Offset(-35, -153), (pen) {
    pen
      ..rect(
        const Rect.fromLTWH(-17, -12, 34, 24),
        TripsColors.card,
        radius: 2,
        lift: 4,
        seed: 3,
      )
      ..rect(
        const Rect.fromLTWH(-3, -12.5, 6, 25),
        TripsColors.tomato,
        lift: .6,
      )
      ..rect(
        const Rect.fromLTWH(-17.5, -3, 35, 6),
        TripsColors.tomato,
        lift: .6,
      );
  }),
  _Bagage(const Offset(8, -145), (pen) {
    pen
      ..rect(
        const Rect.fromLTWH(-16, -11, 32, 21),
        TripsColors.forest,
        radius: 3,
        lift: 4,
        seed: 6,
      )
      ..circle(const Offset(0, 0), 4.2, TripsColors.kraft, lift: 1);
  }),
  _Bagage(const Offset(-14, -170), (pen) {
    pen
      ..rect(
        const Rect.fromLTWH(-13, -8, 26, 17),
        TripsColors.sageLight,
        radius: 3,
        lift: 4,
        seed: 8,
      )
      ..rect(
        const Rect.fromLTWH(-15, -10, 30, 6),
        TripsColors.tomato,
        radius: 2,
        lift: 1,
      );
  }),
];
