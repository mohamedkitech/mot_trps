import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/dashboard/app_drawer.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/defilement.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/page.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/papier/villes.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/visiteur/entete_visiteur.dart';

/// L'en-tête des pages intérieures : un grand titre posé sur le tapis, et un
/// décor en papier debout au bord de la route. Chaque page est une étape de la
/// même route : la voiture arrive, se gare, et repart quand on défile.

// -----------------------------------------------------------------------------
// Décors
// -----------------------------------------------------------------------------

enum Decor {
  accueil,
  recherche,
  annonce,
  reservation,
  trajets,
  profil,
  contact,
  propos,
  regles,
  admin,
  adminTrajets,
  adminReservations,
  adminMembres,
  adminDossiers,
  adminVilles,
}

/// Une pièce du décor, dans un repère où le sol est à 0 et le centre de la
/// scène à 0.
class _Plan {
  const _Plan(
    this.at,
    this.bounds,
    this.draw, {
    this.depth = .5,
    this.scale = 1,
    this.hang = false,
    this.front = false,
  });

  final Offset at;
  final Rect bounds;
  final void Function(PaperPen pen) draw;

  /// 0 = au fond, 1 = tout près. Règle le décalage avec la souris.
  final double depth;
  final double scale;

  /// Pendue à un fil plutôt que debout sur la route.
  final bool hang;

  /// Devant la voiture.
  final bool front;
}

class _Scene {
  const _Scene(this.plans, {this.car = -230, this.passengers = 1});

  final List<_Plan> plans;

  /// Où la voiture se gare. `null` : pas de voiture.
  final double? car;
  final int passengers;
}

const _standing = Rect.fromLTRB(-70, -200, 80, 24);

List<_Plan> _city(
  PaperCity city, {
  double x = 40,
  double scale = .68,
  double depth = .25,
}) => [
  for (var i = 0; i < city.layers.length; i++)
    _Plan(
      Offset(x, 0),
      Rect.fromLTRB(
        -city.width / 2 - 60,
        -city.height - 60,
        city.width / 2 + 60,
        40,
      ),
      city.layers[i],
      scale: scale,
      depth: depth + .35 * i / city.layers.length,
    ),
];

_Plan _cloud(double x, double y, {double width = 110, int seed = 2}) => _Plan(
  Offset(x, y),
  Rect.fromLTRB(-width * .7, -width * .5, width * .75, 30),
  (pen) => paintCloud(pen.canvas, width: width, seed: seed, lift: 6),
  hang: true,
  depth: .15 + .1 * (seed % 3),
);

_Plan _tree(double x, {double scale = 1, int seed = 1, double depth = .4}) =>
    _Plan(
      Offset(x, 0),
      const Rect.fromLTRB(-70, -160, 80, 20),
      (pen) => paintTree(
        pen.canvas,
        seed: seed,
        color: seed.isEven ? TripsColors.moss : TripsColors.sageMid,
      ),
      scale: scale,
      depth: depth,
    );

_Plan _palm(double x, {double scale = 1, int seed = 1}) => _Plan(
  Offset(x, 0),
  const Rect.fromLTRB(-110, -220, 120, 20),
  (pen) => paintPalm(pen.canvas, seed: seed),
  scale: scale,
  depth: .45,
);

_Plan _baobab(double x, {double scale = 1, int seed = 1}) => _Plan(
  Offset(x, 0),
  const Rect.fromLTRB(-120, -190, 130, 20),
  (pen) => paintBaobab(pen.canvas, seed: seed),
  scale: scale,
  depth: .35,
);

_Plan _person(
  double x, {
  int style = 0,
  Color clothes = TripsColors.paper,
  Color accent = TripsColors.tomato,
  double raise = 0,
  double scale = 1,
  bool front = false,
}) => _Plan(
  Offset(x, 4),
  _standing,
  (pen) => paintPerson(
    pen.canvas,
    style: style,
    clothes: clothes,
    accent: accent,
    raise: raise,
  ),
  scale: scale,
  depth: .75,
  front: front,
);

/// Une valise posée au bord de la route.
_Plan _suitcase(
  double x, {
  Color color = TripsColors.kraft,
  double scale = 1,
}) => _Plan(
  Offset(x, 6),
  const Rect.fromLTRB(-40, -70, 50, 20),
  (pen) => pen
    ..piece(
      Path.combine(
        PathOperation.difference,
        cutPaperPath(
          const Rect.fromLTRB(-11, -58, 11, -40),
          borderRadius: BorderRadius.circular(5),
        ),
        Path()..addRect(const Rect.fromLTRB(-6, -53, 6, -36)),
      ),
      TripsColors.forest,
      lift: 1.5,
    )
    ..rect(const Rect.fromLTRB(-28, -46, 28, 0), color, radius: 6, lift: 4)
    ..rect(
      const Rect.fromLTRB(-18, -46.5, -11, .5),
      TripsColors.forest,
      lift: .8,
    )
    ..rect(
      const Rect.fromLTRB(11, -46.5, 18, .5),
      TripsColors.forest,
      lift: .8,
    ),
  scale: scale,
  depth: .8,
);

void _write(
  Canvas canvas,
  String text,
  Offset center,
  double size, {
  Color color = TripsColors.ink,
}) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: TripsType.display(size, color: color, width: 88, height: 1.05),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  painter
    ..paint(canvas, center - Offset(painter.width / 2, painter.height / 2))
    ..dispose();
}

/// Un poteau et ses flèches : on cherche sa route.
_Plan _signpost(double x, {double scale = 1}) => _Plan(
  Offset(x, 2),
  const Rect.fromLTRB(-130, -270, 140, 20),
  (pen) {
    pen.rect(
      const Rect.fromLTRB(-5, -250, 5, 2),
      TripsColors.kraftDark,
      lift: 3,
    );
    const planks = [
      ('Bouaké', -226.0, 1.0, TripsColors.card, TripsColors.ink, .03),
      ('Man', -178.0, -1.0, TripsColors.tomato, TripsColors.card, -.04),
      ('Korhogo', -130.0, 1.0, TripsColors.kraftSoft, TripsColors.ink, -.02),
    ];
    for (final (i, (name, y, side, color, ink, angle)) in planks.indexed) {
      pen.at(Offset(side * 16, y), () {
        pen.poly(
          [
            Offset(-side * 58, -19),
            Offset(side * 58, -19),
            Offset(side * 80, 0),
            Offset(side * 58, 19),
            Offset(-side * 58, 19),
          ],
          color,
          lift: 5,
          seed: i + 2,
          wobble: 1.4,
        );
        _write(pen.canvas, name, Offset(side * 4, 0), 24, color: ink);
        for (final end in const [-48.0, 50.0]) {
          pen.canvas.drawCircle(
            Offset(side * end, 0),
            2.6,
            Paint()..color = TripsColors.ink.withValues(alpha: .55),
          );
        }
      }, angle: angle);
    }
  },
  scale: scale,
  depth: .55,
);

/// Un billet géant, debout, avec son talon à détacher.
_Plan _ticket(double x, {double scale = 1, double angle = -.06}) => _Plan(
  Offset(x, 4),
  const Rect.fromLTRB(-150, -220, 170, 40),
  (pen) => pen.at(const Offset(0, -96), () {
    const size = Rect.fromLTRB(-128, -74, 128, 74);
    var path = cutPaperPath(
      size,
      borderRadius: BorderRadius.circular(8),
      seed: 4,
    );
    for (final notch in const [Offset(62, -74), Offset(62, 74)]) {
      path = Path.combine(
        PathOperation.difference,
        path,
        cutPaperCircle(notch, 12, seed: 3),
      );
    }
    pen
      ..piece(path, TripsColors.tomato, lift: 7)
      ..rect(
        const Rect.fromLTRB(-112, -58, 46, 58),
        TripsColors.card,
        radius: 4,
        lift: 1,
      );
    paintCutLine(
      pen.canvas,
      const [Offset(62, -58), Offset(62, 60)],
      color: TripsColors.card,
      width: 2.4,
      dash: 7,
      gap: 7,
      opacity: 1,
    );
    _write(pen.canvas, 'Abidjan', const Offset(-50, -32), 26);
    paintCutLine(
      pen.canvas,
      const [Offset(-96, -4), Offset(30, -4)],
      color: TripsColors.tomato,
      width: 2.4,
      opacity: 1,
    );
    _write(pen.canvas, 'Korhogo', const Offset(-46, 28), 26);
    pen.at(const Offset(95, 0), () {
      _write(pen.canvas, 'YAPLACE', Offset.zero, 25, color: TripsColors.card);
    }, angle: math.pi / 2);
  }, angle: angle),
  scale: scale,
  depth: .5,
);

/// Une bulle de conversation découpée. [side] : vers qui pointe la languette.
_Plan _bubble(
  double x,
  double y, {
  required double side,
  Color color = TripsColors.card,
  int lines = 2,
  double width = 112,
}) => _Plan(
  Offset(x, y),
  Rect.fromLTRB(-width, -80, width, 50),
  (pen) {
    final height = 22.0 + lines * 14;
    final box = Rect.fromLTRB(-width / 2, -height, width / 2, 0);
    pen.piece(
      Path.combine(
        PathOperation.union,
        cutPaperPath(box, borderRadius: BorderRadius.circular(9), seed: 5),
        cutPolygon([
          Offset(side * width * .18, -3),
          Offset(side * width * .42, -3),
          Offset(side * width * .46, 17),
        ], seed: 2),
      ),
      color,
      lift: 6,
    );
    final ink = Paint()
      ..color = TripsColors.ink.withValues(alpha: .72)
      ..strokeWidth = 4.5
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < lines; i++) {
      final y = -height + 16 + i * 14.0;
      pen.canvas.drawLine(
        Offset(-width / 2 + 16, y),
        Offset(width / 2 - (i == lines - 1 ? 46 : 18), y),
        ink,
      );
    }
  },
  depth: .9,
  hang: true,
);

/// Une carte de membre géante, debout.
_Plan _memberCard(double x, {double scale = 1, bool stamp = true}) => _Plan(
  Offset(x, 4),
  const Rect.fromLTRB(-170, -240, 190, 40),
  (pen) => pen.at(const Offset(0, -98), () {
    pen
      ..rect(
        const Rect.fromLTRB(-138, -90, 138, 90),
        TripsColors.card,
        radius: 9,
        lift: 7,
        seed: 4,
      )
      ..rect(
        const Rect.fromLTRB(-138, -90, 138, -56),
        TripsColors.tomato,
        radius: 7,
        lift: .6,
        seed: 4,
      );
    _write(
      pen.canvas,
      'Carte de membre',
      const Offset(-40, -73),
      19,
      color: TripsColors.card,
    );
    const photo = Rect.fromLTRB(-122, -42, -42, 74);
    pen.rect(photo, TripsColors.sageLight, radius: 4, lift: 1.6);
    pen.canvas
      ..save()
      ..clipRect(photo.deflate(1))
      ..translate(-82, 186)
      ..scale(1.16);
    paintPerson(
      pen.canvas,
      style: 3,
      clothes: TripsColors.tomato,
      accent: TripsColors.card,
    );
    pen.canvas.restore();
    final line = Paint()
      ..color = TripsColors.ink
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round;
    pen.canvas
      ..drawLine(const Offset(-20, -28), const Offset(72, -28), line)
      ..drawLine(
        const Offset(-20, -4),
        const Offset(54, -4),
        line
          ..strokeWidth = 5
          ..color = TripsColors.sage,
      )
      ..drawLine(const Offset(-20, 14), const Offset(42, 14), line);
    for (var i = 0; i < 5; i++) {
      pen.piece(
        starPath(Offset(-12 + i * 23.0, 52), 10, seed: i + 1),
        TripsColors.tomato,
        lift: 1.2,
      );
    }
    if (stamp) {
      pen.at(const Offset(99, 16), () {
        final ink = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..color = TripsColors.moss;
        pen.canvas
          ..drawPath(cutPaperCircle(Offset.zero, 33, seed: 3), ink)
          ..drawPath(
            cutPaperCircle(Offset.zero, 26, seed: 6),
            ink..strokeWidth = 1.6,
          )
          ..drawPath(
            Path()
              ..moveTo(-11, 0)
              ..lineTo(-3, 9)
              ..lineTo(13, -10),
            ink
              ..strokeWidth = 6
              ..strokeCap = StrokeCap.round,
          );
      }, angle: -.2);
    }
  }, angle: .035),
  scale: scale,
  depth: .55,
);

/// Une pile de feuilles écrites et une paire de ciseaux plantée à côté.
List<_Plan> _papers(double x) => [
  _Plan(Offset(x, 4), const Rect.fromLTRB(-150, -250, 170, 40), (pen) {
    for (final (i, (dx, angle, color)) in const [
      (46.0, .13, TripsColors.kraftSoft),
      (-34.0, -.1, TripsColors.sageLight),
      (4.0, .015, TripsColors.card),
    ].indexed) {
      pen.at(Offset(dx, -108), () {
        pen.rect(
          const Rect.fromLTRB(-74, -102, 74, 108),
          color,
          radius: 3,
          lift: 6,
          seed: i + 3,
        );
        if (i < 2) return;
        final ink = Paint()
          ..color = TripsColors.ink
          ..strokeWidth = 8
          ..strokeCap = StrokeCap.round;
        pen.canvas.drawLine(const Offset(-50, -72), const Offset(22, -72), ink);
        ink
          ..strokeWidth = 4
          ..color = TripsColors.sageMid;
        for (var l = 0; l < 8; l++) {
          pen.canvas.drawLine(
            Offset(-50, -46 + l * 16.0),
            Offset(l % 3 == 2 ? 18 : 50, -46 + l * 16.0),
            ink,
          );
        }
        paintCutLine(pen.canvas, const [Offset(-74, 88), Offset(74, 88)]);
      }, angle: angle);
    }
  }, depth: .45),
  _Plan(
    Offset(x + 168, 2),
    const Rect.fromLTRB(-70, -230, 80, 40),
    (pen) => pen.at(
      const Offset(0, -84),
      () {
        paintScissors(pen.canvas, open: .34, lift: 6);
      },
      angle: math.pi / 2,
      s: .95,
    ),
    depth: .8,
  ),
];

/// Des punaises reliées par un fil, au-dessus de la route.
_Plan _thread(double x) => _Plan(
  Offset(x, 0),
  const Rect.fromLTRB(-300, -270, 300, 20),
  (pen) {
    const points = [
      Offset(-232, -92),
      Offset(-96, -196),
      Offset(58, -158),
      Offset(206, -226),
    ];
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      final from = points[i - 1];
      final to = points[i];
      path.quadraticBezierTo(
        (from.dx + to.dx) / 2,
        math.max(from.dy, to.dy) + 22,
        to.dx,
        to.dy,
      );
    }
    pen.canvas
      ..drawPath(
        path.shift(const Offset(3, 6)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = const Color(0x261C2216),
      )
      ..drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = TripsColors.tomato,
      );
    for (final (i, point) in points.indexed) {
      pen.at(point, () {
        pen.rect(
          Rect.fromCenter(
            center: const Offset(0, 26),
            width: i == 3 ? 62 : 46,
            height: i == 3 ? 46 : 34,
          ),
          i.isEven ? TripsColors.card : TripsColors.kraftSoft,
          radius: 3,
          lift: 4,
          seed: i + 2,
        );
        paintPin(pen.canvas, Offset.zero, radius: 7.5);
      }, angle: paperNoise(4, i) * .12);
    }
  },
  depth: .6,
  hang: true,
);

_Scene _sceneOf(Decor decor) => switch (decor) {
  Decor.accueil => _Scene(
    [
      _cloud(-150, -226, seed: 2),
      _cloud(196, -262, width: 88, seed: 4),
      _baobab(-214, scale: .74),
      ..._city(abidjan, x: 78, scale: .7),
    ],
    car: -206,
    passengers: 3,
  ),
  Decor.recherche => _Scene([
    _cloud(-128, -232, seed: 4),
    _cloud(210, -244, width: 92, seed: 1),
    _tree(236, scale: 1.2, seed: 4),
    _tree(-8, scale: .86, seed: 2, depth: .3),
    _signpost(146),
    _person(36, style: 1, raise: 1),
    _suitcase(78, scale: .84),
  ], car: -178),
  Decor.annonce => _Scene([
    _cloud(-176, -236, width: 96, seed: 1),
    _cloud(70, -258, seed: 2),
    _palm(-30, scale: 1.12, seed: 2),
    _palm(50, scale: .84),
    _baobab(206, scale: 1.16),
    _person(
      116,
      style: 2,
      clothes: TripsColors.kraft,
      accent: TripsColors.card,
    ),
    _suitcase(160, color: TripsColors.card),
  ], car: -116),
  Decor.reservation => _Scene(
    [
      _cloud(-166, -238, seed: 2),
      _cloud(232, -226, width: 84, seed: 3),
      _tree(250, seed: 2),
      _ticket(-18),
      _person(
        132,
        style: 3,
        clothes: TripsColors.forest,
        accent: TripsColors.card,
      ),
      _suitcase(170, color: TripsColors.card, scale: .9),
      _person(214, clothes: TripsColors.paper),
    ],
    car: -226,
    passengers: 2,
  ),
  Decor.trajets => _Scene(
    [
      _cloud(-40, -262, width: 84, seed: 1),
      ..._city(yamoussoukro, x: 120, scale: .5),
      _tree(-92, scale: .9, seed: 4),
      _tree(-26, scale: .7, seed: 1),
      _thread(6),
    ],
    car: -206,
    passengers: 4,
  ),
  Decor.profil => _Scene([
    _cloud(-196, -232, width: 92, seed: 3),
    _cloud(206, -252, seed: 4),
    _tree(-226, seed: 2),
    _memberCard(12, scale: 1.04),
    _person(208, style: 2, clothes: TripsColors.paper, raise: 1),
  ], car: null),
  Decor.contact => _Scene([
    _cloud(14, -262, width: 88, seed: 1),
    _baobab(230, scale: .92),
    _tree(-236, scale: 1.1, seed: 2),
    _person(-104, style: 1, raise: .55),
    _person(
      96,
      style: 2,
      clothes: TripsColors.kraft,
      accent: TripsColors.forest,
    ),
    _bubble(-34, -196, side: -1, lines: 3, width: 124),
    _bubble(158, -204, side: -1, color: TripsColors.tomatoSoft, width: 92),
  ], car: null),
  Decor.propos => _Scene(
    [
      _cloud(-150, -232, seed: 2),
      _cloud(126, -258, width: 92, seed: 1),
      ..._city(grandBassam, x: 52, scale: .84),
    ],
    car: -224,
    passengers: 4,
  ),
  Decor.regles => _Scene([
    _cloud(-190, -238, width: 96, seed: 4),
    _tree(-210, seed: 2, scale: 1.1),
    ..._papers(-26),
  ], car: null),
  Decor.admin => _Scene(
    [
      _cloud(-176, -240, seed: 3),
      _cloud(212, -258, width: 88, seed: 2),
      ..._city(bouake, x: 64, scale: .74),
    ],
    car: -226,
    passengers: 4,
  ),
  Decor.adminTrajets => _Scene(
    [
      _cloud(-156, -230, seed: 1),
      _cloud(96, -252, width: 96, seed: 4),
      ..._city(sanPedro, x: 60, scale: .84),
    ],
    car: -206,
    passengers: 2,
  ),
  Decor.adminReservations => _Scene(
    [
      _cloud(-166, -238, seed: 2),
      _baobab(224, scale: 1.1),
      _ticket(-4, angle: .05),
      _person(146, style: 1, clothes: TripsColors.card),
      _suitcase(188, scale: .9),
    ],
    car: -226,
    passengers: 3,
  ),
  Decor.adminMembres => _Scene([
    _cloud(-96, -252, seed: 2),
    _cloud(176, -236, width: 92, seed: 1),
    _tree(-246, seed: 2, scale: 1.1),
    _tree(262, seed: 4, scale: 1.2),
    _person(-172, style: 1, clothes: TripsColors.card, scale: .94),
    _person(-90, style: 2, clothes: TripsColors.kraft, scale: 1.04),
    _person(
      -6,
      style: 3,
      clothes: TripsColors.forest,
      accent: TripsColors.card,
      raise: 1,
    ),
    _person(84, clothes: TripsColors.paper, scale: 1.06),
    _person(
      172,
      style: 1,
      clothes: TripsColors.tomato,
      accent: TripsColors.card,
      scale: .96,
    ),
  ], car: null),
  Decor.adminDossiers => _Scene([
    _cloud(-206, -240, width: 96, seed: 1),
    _tree(-232, seed: 4, scale: 1.1),
    _memberCard(-38, scale: 1.06),
    _Plan(
      const Offset(184, 2),
      const Rect.fromLTRB(-90, -190, 100, 30),
      (pen) => pen
        // Le tampon du bureau.
        ..rect(
          const Rect.fromLTRB(-52, -34, 52, 0),
          TripsColors.kraftDark,
          radius: 7,
          lift: 5,
        )
        ..rect(
          const Rect.fromLTRB(-58, -10, 58, 2),
          TripsColors.tomato,
          radius: 3,
          lift: 2,
        )
        ..poly(
          const [
            Offset(-15, -34),
            Offset(-11, -92),
            Offset(11, -92),
            Offset(15, -34),
          ],
          TripsColors.kraft,
          lift: 3,
        )
        ..circle(const Offset(0, -108), 24, TripsColors.kraftDark, lift: 5),
      scale: 1.1,
      depth: .8,
    ),
  ], car: null),
  Decor.adminVilles => _Scene(
    [
      _cloud(-150, -240, seed: 4),
      _cloud(186, -258, width: 92, seed: 2),
      ..._city(korhogo, x: 66, scale: .74),
    ],
    car: -228,
    passengers: 2,
  ),
};

// -----------------------------------------------------------------------------
// En-tête
// -----------------------------------------------------------------------------

class EnTetePage extends StatefulWidget {
  const EnTetePage({
    super.key,
    required this.titre,
    required this.decor,
    this.texte,
    this.action,
    this.avant,
    this.marge,
    this.compactSous = 760,
  });

  final String titre;
  final String? texte;
  final Decor decor;

  /// Bouton ou lien sous le texte.
  final Widget? action;

  /// Petite ligne au-dessus du titre : une date, un fil d'Ariane.
  final Widget? avant;

  /// Marge latérale. Par défaut, celle de la page.
  final double? marge;

  /// En dessous de cette largeur, le décor passe sous le titre.
  final double compactSous;

  @override
  State<EnTetePage> createState() => _EnTetePageState();
}

class _EnTetePageState extends State<EnTetePage> with TickerProviderStateMixin {
  late final _entry = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1900),
  );
  late final Ticker _follow = createTicker(_onFollow);
  final _pointer = ValueNotifier<double>(0);
  double _target = 0;

  late _Scene _scene;
  var _atelier = SpriteAtelier();
  final _car = CarSprites();
  ScrollPosition? _position;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _scene = _sceneOf(widget.decor);
    for (final (i, plan) in _scene.plans.indexed) {
      _atelier.add(i, plan.bounds, (canvas) => plan.draw(PaperPen(canvas)));
    }
  }

  @override
  void didUpdateWidget(EnTetePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.decor == widget.decor) return;
    _atelier.dispose();
    _atelier = SpriteAtelier();
    _load();
    _entry.forward(from: 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _position = Scrollable.maybeOf(context)?.position;
    if (reduceMotion(context)) {
      _entry.value = 1;
    } else if (_entry.isDismissed) {
      _entry.forward();
    }
  }

  @override
  void dispose() {
    _entry.dispose();
    _follow.dispose();
    _pointer.dispose();
    _atelier.dispose();
    _car.dispose();
    super.dispose();
  }

  void _onFollow(Duration _) {
    final left = _target - _pointer.value;
    if (left.abs() < .004) {
      _pointer.value = _target;
      _follow.stop();
      return;
    }
    _pointer.value += left * .09;
  }

  void _aim(double value) {
    if (reduceMotion(context)) return;
    _target = value;
    if (!_follow.isActive) _follow.start();
  }

  void _paint(Canvas canvas, Size size, _Mesures m) {
    final ratio = m.ratio;
    final entry = _entry.value;
    final scrolled = _position != null && _position!.hasPixels
        ? math.max(0.0, _position!.pixels)
        : 0.0;
    // En partant sous l'en-tête, le décor se replie comme un livre animé.
    final fold = 1 - interval(scrolled, size.height * .3, size.height * .98);
    final ground = size.height - m.route;
    final look = _pointer.value;

    // Deux rangs de collines.
    for (final (i, (color, height, seed)) in const [
      (Color(0xFF93A77E), 62.0, 3),
      (Color(0xFF879C71), 36.0, 8),
    ].indexed) {
      final rise = Curves.easeOutCubic.transform(
        interval(entry, i * .08, .5 + i * .08),
      );
      final shift = look * (5 + i * 6);
      final path = Path()..moveTo(-40, ground + 8);
      for (var x = -40.0; x <= size.width + 40; x += 22) {
        path.lineTo(
          x + shift,
          ground +
              8 -
              (height * m.echelle * (.72 + .28 * fold) +
                      hillHeight(x, seed, 20 * m.echelle, 620)) *
                  rise,
        );
      }
      path
        ..lineTo(size.width + 40, ground + 8)
        ..close();
      paintPaper(canvas, path, color, lift: 2.5, grain: .5);
    }

    void plan(int i) {
      final p = _scene.plans[i];
      final start = .1 + .42 * i / _scene.plans.length;
      final t = interval(entry, start, start + .4);
      if (t <= 0) return;
      final x = m.centre + (p.at.dx + look * (4 + 20 * p.depth)) * m.echelle;
      final size = m.echelle * p.scale;
      canvas.save();
      if (p.hang) {
        final y =
            ground +
            p.at.dy * m.echelle -
            (1 - spring(t)) * 130 * m.echelle -
            (1 - fold) * 60;
        if (p.depth < .5) {
          canvas.drawLine(
            Offset(x, -20),
            Offset(x, y - 14 * m.echelle),
            Paint()
              ..color = TripsColors.ink.withValues(alpha: .24)
              ..strokeWidth = 1,
          );
        }
        canvas
          ..translate(x, y)
          ..scale(size);
        _atelier[i].paint(
          canvas,
          scale: size * ratio,
          opacity: interval(t, 0, .2),
        );
      } else {
        canvas
          ..translate(x, ground + p.at.dy * m.echelle + 2)
          ..scale(size);
        popUp(
          canvas,
          spring(t) * (.12 + .88 * fold),
          () => _atelier[i].paint(canvas, scale: size * ratio),
        );
      }
      canvas.restore();
    }

    for (var i = 0; i < _scene.plans.length; i++) {
      if (!_scene.plans[i].front) plan(i);
    }

    // La route, une bande de papier sombre.
    paintPaper(
      canvas,
      cutPaperPath(
        Rect.fromLTRB(-14, ground, size.width + 14, size.height),
        wobble: 2,
        step: 160,
        seed: 9,
      ),
      TripsColors.forest,
      shadows: TripsShadows.card,
    );
    final dash = Paint()
      ..color = TripsColors.paper
      ..strokeWidth = m.route * .085;
    final y = ground + m.route * .58;
    final step = 64 * m.echelle;
    for (var x = 10 * m.echelle; x < size.width; x += step) {
      canvas.drawLine(Offset(x, y), Offset(x + step * .5, y), dash);
    }

    // La voiture roule jusqu'à sa place, puis repart avec le défilement.
    final stop = _scene.car;
    if (stop != null) {
      final drive = Curves.easeOutCubic.transform(interval(entry, .12, .92));
      final to = m.centre + stop * m.echelle;
      final from = -190 * m.echelle;
      final x = from + (to - from) * drive + scrolled * 1.15;
      if (x < size.width + 200 * m.echelle) {
        final s = m.echelle * .86;
        canvas
          ..save()
          ..translate(x, ground + m.route * .42)
          ..scale(s);
        _car.paint(
          canvas,
          scale: s * ratio,
          roll: x / s,
          bounce: math.sin(x / 34) * 1.3 * (1 - drive),
          pitch: .035 * math.sin(math.pi * interval(entry, .7, .95)),
          passengers: _scene.passengers,
        );
        canvas.restore();
      }
    }
    for (var i = 0; i < _scene.plans.length; i++) {
      if (_scene.plans[i].front) plan(i);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final compact = width < widget.compactSous;
      final margin = widget.marge ?? pageMargin(context);
      final scale = compact
          ? math.min(width / 620, .74)
          : ((width - margin * 2) / 1180).clamp(.64, 1.06);
      final m = _Mesures(
        echelle: scale,
        centre: compact ? width / 2 : width - margin - 292 * scale,
        route: compact ? 34 : 46,
        ratio: spriteRatio(context),
      );
      final title = compact
          ? (width * .128).clamp(38.0, 64.0)
          : (width * .064).clamp(48.0, 92.0);
      return MouseRegion(
        onHover: (event) =>
            _aim(1 - 2 * event.localPosition.dx / math.max(1, width)),
        onExit: (_) => _aim(0),
        child: CustomPaint(
          painter: PaperPainter(
            repaint: Listenable.merge([_entry, _pointer, ?_position]),
            (canvas, size) {
              canvas
                ..save()
                ..clipRect(Rect.fromLTRB(0, -2, size.width, size.height + 22));
              _paint(canvas, size, m);
              canvas.restore();
            },
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: compact ? 0 : 318 * scale + m.route + 26,
              minWidth: double.infinity,
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                margin,
                compact ? 26 : 46,
                compact ? margin : width - margin - (width - margin * 2) * .54,
                m.route + (compact ? 300 * scale : 40),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.avant case final avant?) ...[
                    avant,
                    const SizedBox(height: 10),
                  ],
                  _Poser(
                    entry: _entry,
                    from: 0,
                    child: Semantics(
                      header: true,
                      child: Text(
                        insecable(widget.titre),
                        style: TripsType.display(title, height: .94).copyWith(
                          shadows: const [
                            Shadow(
                              color: Color(0x2E1C2216),
                              offset: Offset(1.5, 3),
                              blurRadius: 3,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (widget.texte case final texte?) ...[
                    SizedBox(height: compact ? 12 : 16),
                    _Poser(
                      entry: _entry,
                      from: .08,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 480),
                        child: Text(
                          insecable(texte),
                          style: TextStyle(
                            color: TripsColors.ink,
                            fontSize: compact ? 16 : 18,
                            height: 1.45,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (widget.action case final action?) ...[
                    SizedBox(height: compact ? 18 : 24),
                    _Poser(entry: _entry, from: .16, child: action),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _Mesures {
  const _Mesures({
    required this.echelle,
    required this.centre,
    required this.route,
    required this.ratio,
  });

  final double echelle;

  /// Abscisse du centre de la scène.
  final double centre;

  /// Épaisseur de la route.
  final double route;
  final double ratio;
}

/// Un texte posé d'un geste sur le tapis.
class _Poser extends StatelessWidget {
  const _Poser({required this.entry, required this.from, required this.child});

  final Animation<double> entry;
  final double from;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: entry,
    builder: (context, child) {
      final t = interval(entry.value, from, from + .34);
      if (t >= 1) return child!;
      final left = 1 - spring(t);
      return Opacity(
        opacity: interval(t, 0, .25),
        child: Transform.translate(
          offset: Offset(0, -34 * left),
          child: Transform.rotate(
            alignment: Alignment.bottomLeft,
            angle: -.05 * left,
            child: child,
          ),
        ),
      );
    },
    child: child,
  );
}

// -----------------------------------------------------------------------------
// Page
// -----------------------------------------------------------------------------

/// Gabarit des pages intérieures : en-tête, décor, contenu, pied de page.
class PagePapier extends StatelessWidget {
  const PagePapier({
    super.key,
    required this.route,
    required this.nom,
    required this.entete,
    required this.children,
    this.largeur = pageMaxWidth,
    this.espace = 30,
    this.controller,
    this.bouton,
    this.publique = false,
  });

  /// Route de la page, pour l'onglet actif du menu.
  final String route;

  /// Nom court, affiché dans la barre sur petit écran.
  final String nom;
  final Widget entete;
  final List<Widget> children;
  final double largeur;

  /// Espace entre deux blocs.
  final double espace;
  final ScrollController? controller;
  final Widget? bouton;

  /// Une page que les visiteurs peuvent lire sans compte : l'en-tête s'adapte.
  final bool publique;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: TripsSession.instance,
    builder: (context, _) {
      final session = TripsSession.instance;
      final visitor = publique && !session.signedIn;
      final margin = pageMargin(context);
      if (!publique && !session.signedIn) return const PageFermee();
      return Scaffold(
        backgroundColor: TripsColors.sage,
        appBar: visitor
            ? EnteteVisiteur(
                currentRoute: route,
                compact: EnteteVisiteur.isCompact(context),
              )
            : buildTripsAppBar(context, currentRoute: route, titre: nom),
        drawer: visitor ? null : buildTripsDrawer(context, currentRoute: route),
        floatingActionButton: bouton,
        body: PaperScroll(
          controller: controller,
          slivers: [
            SliverToBoxAdapter(child: entete),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(margin, 38, margin, 96),
              sliver: SliverToBoxAdapter(
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: largeur),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, child) in children.indexed) ...[
                          if (i > 0) SizedBox(height: espace),
                          // Un bloc qui bouge ne repeint pas les autres.
                          RepaintBoundary(child: child),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// Une page du compte, ouverte sans être connecté : après une déconnexion, ou
/// par un lien direct.
class PageFermee extends StatelessWidget {
  const PageFermee({
    super.key,
    this.titre = 'Cette page est dans votre espace',
    this.texte =
        'Connectez-vous pour retrouver vos trajets, vos réservations et vos '
        'messages.',
    this.bouton = 'Se connecter',
    this.onTap,
  }) : _attente = false;

  /// Le compte est en cours de lecture.
  const PageFermee.attente({super.key})
    : titre = '',
      texte = '',
      bouton = '',
      onTap = null,
      _attente = true;

  final String titre;
  final String texte;
  final String bouton;

  /// Par défaut, la page de connexion.
  final VoidCallback? onTap;
  final bool _attente;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: TripsColors.sage,
    body: CustomPaint(
      painter: PaperPainter(paintMat, signature: 'tapis'),
      child: Center(
        child: _attente || !TripsSession.instance.restauree
            ? const PaperLoader(label: 'Ouverture de votre espace')
            : SingleChildScrollView(
                padding: const EdgeInsets.all(22),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: PaperSheet(
                    tape: true,
                    padding: const EdgeInsets.fromLTRB(28, 34, 28, 30),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const TripsLogo(size: 40),
                        const SizedBox(height: 22),
                        Text(
                          titre,
                          textAlign: TextAlign.center,
                          style: TripsType.display(30, height: 1.05),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          texte,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 16.5, height: 1.5),
                        ),
                        const SizedBox(height: 24),
                        PaperButton(
                          label: bouton,
                          large: true,
                          onPressed:
                              onTap ??
                              () =>
                                  Navigator.of(context)
                                      .pushReplacementNamed('/connexion'),
                        ),
                        const SizedBox(height: 14),
                        CutLink(
                          label: 'Revenir à l’accueil',
                          onTap: () =>
                              Navigator.of(context)
                                  .pushReplacementNamed('/visiteur'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    ),
  );
}
