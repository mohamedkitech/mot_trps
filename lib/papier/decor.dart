import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/theme/trips_theme.dart';

/// Les pièces de papier du décor : ciseaux, voiture, soleil, arbres, gens.
///
/// Convention : l'origine est au sol, au centre de la pièce. `y` est négatif
/// vers le haut. Chaque fonction dessine avec [PaperPen], qui applique à tout
/// la même lumière.
class PaperPen {
  const PaperPen(this.canvas, {this.grain = 1});

  final Canvas canvas;
  final double grain;

  void piece(Path path, Color color, {double lift = 3, double thickness = 1}) =>
      paintPaper(
        canvas,
        path,
        color,
        lift: lift,
        thickness: thickness,
        grain: grain,
      );

  void poly(
    List<Offset> points,
    Color color, {
    double lift = 3,
    double wobble = .8,
    int seed = 1,
  }) => piece(
    cutPolygon(points, wobble: wobble, seed: seed),
    color,
    lift: lift,
  );

  void rect(
    Rect rect,
    Color color, {
    double lift = 3,
    double radius = 1,
    int seed = 1,
  }) => piece(
    cutPaperPath(
      rect,
      borderRadius: BorderRadius.circular(radius),
      wobble: 1,
      seed: seed,
    ),
    color,
    lift: lift,
  );

  void circle(
    Offset center,
    double radius,
    Color color, {
    double lift = 3,
    int seed = 1,
  }) => piece(cutPaperCircle(center, radius, seed: seed), color, lift: lift);

  /// Une fente ou un trou : on voit la couche du dessous, dans l'ombre.
  void hole(Path path, Color color) {
    canvas.drawPath(path, Paint()..color = color);
    paintInnerShadow(canvas, path, path.getBounds(), depth: .7);
  }

  /// Un fil tendu, avec sa petite ombre.
  /// Une languette arrondie, pour un bras ou une branche.
  void strip(Offset from, Offset to, Color color, {double width = 8}) {
    canvas.drawLine(
      from,
      to,
      Paint()
        ..color = color
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round,
    );
  }

  void thread(Offset from, Offset to, Color color, {double width = 1.6}) {
    canvas
      ..drawLine(
        from.translate(1.2, 2),
        to.translate(1.2, 2),
        Paint()
          ..color = const Color(0x2E1C2216)
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round,
      )
      ..drawLine(
        from,
        to,
        Paint()
          ..color = color
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round,
      );
  }

  void at(Offset offset, VoidCallback draw, {double angle = 0, double s = 1}) {
    canvas
      ..save()
      ..translate(offset.dx, offset.dy)
      ..rotate(angle)
      ..scale(s);
    draw();
    canvas.restore();
  }
}

double smooth(double t) {
  final x = t.clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}

/// Part de [t] entre [from] et [to], ramenée dans [0, 1].
double interval(double t, double from, double to) =>
    ((t - from) / (to - from)).clamp(0.0, 1.0);

// -----------------------------------------------------------------------------
// Ciseaux
// -----------------------------------------------------------------------------

/// Ciseaux pointés vers la droite, vis à l'origine, environ 210 px de long.
/// [open] va de 0 (fermés) à 1 (grands ouverts).
void paintScissors(
  Canvas canvas, {
  double open = .5,
  double lift = 7,
  Color handle = TripsColors.tomato,
}) {
  final pen = PaperPen(canvas);
  final half = open.clamp(0.0, 1.0) * .4;

  void arm(double side) {
    canvas
      ..save()
      ..rotate(half * side);
    // La lame et son biseau.
    final blade = Path()
      ..moveTo(-16, side * 7)
      ..lineTo(-10, side * -7)
      ..quadraticBezierTo(44, side * 15 * -1, 112, side * 1.5)
      ..quadraticBezierTo(60, side * 3, -16, side * 7)
      ..close();
    pen.piece(blade, const Color(0xFFD6DACB), lift: lift);
    canvas.drawPath(
      Path()
        ..moveTo(2, side * .5)
        ..quadraticBezierTo(50, side * -3.5, 104, side * .8)
        ..quadraticBezierTo(60, side * 2.6, 2, side * 4)
        ..close(),
      Paint()..color = const Color(0xFFA9B29A),
    );
    // La branche et l'anneau, sur le côté opposé à la lame.
    final ringCenter = Offset(-76, side * 19);
    final ring = Path()
      ..fillType = PathFillType.evenOdd
      ..addPath(
        smoothClosedPath([
          const Offset(-12, -9) + Offset(0, side * 0),
          const Offset(4, -8),
          const Offset(9, 1),
          const Offset(2, 9),
          const Offset(-16, 10),
          Offset(-38, 10 + side * 8),
          Offset(-52, side * 40),
          Offset(-84, side * 46),
          Offset(-110, side * 34),
          Offset(-114, side * 13),
          Offset(-98, side * -3),
          Offset(-70, side * -5),
          Offset(-40, side * 1),
        ]),
        Offset.zero,
      )
      ..addPath(
        smoothClosedPath([
          for (var i = 0; i < 12; i++)
            ringCenter +
                Offset(
                  math.cos(i * math.pi / 6) * 25,
                  math.sin(i * math.pi / 6) * 14.5 + side * 1.5,
                ),
        ]),
        Offset.zero,
      );
    pen.piece(ring, handle, lift: lift * .8);
    canvas.restore();
  }

  arm(1);
  arm(-1);
  pen.circle(Offset.zero, 6.2, TripsColors.paper, lift: 1.5);
  canvas.drawLine(
    const Offset(-3, -2),
    const Offset(3, 2),
    Paint()
      ..color = TripsColors.moss
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round,
  );
}

/// Ouverture des lames pour une distance coupée donnée : un coup de ciseaux
/// tous les [bite] pixels.
double snip(double distance, {double bite = 120}) {
  final phase = (distance / bite) % 1;
  return phase < .68 ? 1 - smooth(phase / .68) : smooth((phase - .68) / .32);
}

// -----------------------------------------------------------------------------
// Voiture
// -----------------------------------------------------------------------------

/// La voiture YaPlace, de profil, tournée vers la droite (environ 250 × 150).
/// [roll] est la distance parcourue : elle fait tourner les roues.
void paintCar(
  Canvas canvas, {
  double roll = 0,
  double bounce = 0,
  Color body = TripsColors.tomato,
  int passengers = 3,
  bool luggage = true,
  bool wheels = true,
  double lift = 5,
}) {
  final pen = PaperPen(canvas);
  final dark = Color.lerp(body, TripsColors.ink, .28)!;

  canvas
    ..save()
    ..translate(0, bounce);

  if (luggage) {
    pen
      ..rect(
        const Rect.fromLTWH(-52, -139, 42, 27),
        TripsColors.kraft,
        radius: 4,
      )
      ..rect(
        const Rect.fromLTWH(-39, -139, 5, 27),
        TripsColors.kraftDark,
        lift: .6,
      )
      ..rect(
        const Rect.fromLTWH(-25, -139, 5, 27),
        TripsColors.kraftDark,
        lift: .6,
      )
      ..rect(
        const Rect.fromLTWH(-6, -131, 30, 19),
        TripsColors.sageMid,
        radius: 8,
      );
    canvas.drawLine(
      const Offset(-62, -113),
      const Offset(34, -113),
      Paint()
        ..color = TripsColors.forest
        ..strokeWidth = 3,
    );
  }

  // L'habitacle : le fond sombre, les voyageurs, puis la tôle percée.
  canvas.drawPath(
    cutPolygon(const [
      Offset(-84, -58),
      Offset(-60, -104),
      Offset(26, -106),
      Offset(66, -58),
    ]),
    Paint()..color = TripsColors.forest,
  );
  // Le conducteur, les deux places arrière, puis la place avant (derrière lui).
  const seats = [
    Offset(17, -68),
    Offset(-27, -68),
    Offset(-53, -67),
    Offset(2, -69),
  ];
  const clothes = [
    TripsColors.sageLight,
    TripsColors.paper,
    TripsColors.kraft,
    TripsColors.tomatoSoft,
  ];
  for (final i in [if (passengers > 3) 3, 0, 1, 2]) {
    if (i >= passengers) continue;
    final seat = seats[i];
    pen
      ..circle(
        seat.translate(0, -12),
        8.4,
        const Color(0xFF57432C),
        lift: 1.5,
        seed: i + 3,
      )
      ..piece(
        Path()
          ..moveTo(seat.dx - 14, seat.dy + 12)
          ..quadraticBezierTo(seat.dx - 12, seat.dy - 4, seat.dx, seat.dy - 4)
          ..quadraticBezierTo(
            seat.dx + 12,
            seat.dy - 4,
            seat.dx + 14,
            seat.dy + 12,
          )
          ..close(),
        clothes[i],
        lift: 1.5,
      );
  }

  final cabin = Path()
    ..fillType = PathFillType.evenOdd
    ..moveTo(-90, -56)
    ..quadraticBezierTo(-80, -84, -64, -105)
    ..quadraticBezierTo(-58, -112, -46, -112)
    ..lineTo(16, -113)
    ..quadraticBezierTo(30, -113, 38, -104)
    ..lineTo(74, -56)
    ..close()
    ..addPath(
      cutPolygon(const [
        Offset(-74, -65),
        Offset(-55, -101),
        Offset(-18, -102),
        Offset(-18, -65),
      ], wobble: 1),
      Offset.zero,
    )
    ..addPath(
      cutPolygon(
        const [
          Offset(-9, -65),
          Offset(-9, -102),
          Offset(22, -102),
          Offset(52, -65),
        ],
        wobble: 1,
        seed: 4,
      ),
      Offset.zero,
    );
  pen.piece(cabin, body, lift: 2.4);

  // La caisse, évidée autour des roues.
  final shell = Path()
    ..moveTo(-122, -27)
    ..quadraticBezierTo(-125, -56, -108, -61)
    ..lineTo(-86, -64)
    ..lineTo(72, -64)
    ..quadraticBezierTo(112, -58, 121, -44)
    ..quadraticBezierTo(126, -34, 122, -22)
    ..lineTo(93, -20)
    ..arcToPoint(
      const Offset(35, -20),
      radius: const Radius.circular(29),
      clockwise: false,
    )
    ..lineTo(-39, -20)
    ..arcToPoint(
      const Offset(-97, -20),
      radius: const Radius.circular(29),
      clockwise: false,
    )
    ..lineTo(-119, -20)
    ..close();
  pen.piece(shell, body, lift: lift);

  // Bande claire, portière, poignée, phares.
  pen
    ..poly(
      const [
        Offset(-118, -44),
        Offset(112, -44),
        Offset(119, -38),
        Offset(-119, -37),
      ],
      TripsColors.paper,
      lift: .8,
    )
    ..circle(const Offset(112, -49), 6.5, TripsColors.card, lift: 1)
    ..rect(
      const Rect.fromLTWH(-122, -57, 7, 11),
      TripsColors.tomatoDeep,
      lift: .8,
      radius: 2,
    );
  final groove = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.3
    ..color = dark;
  canvas
    ..drawLine(const Offset(-13, -63), const Offset(-13, -21), groove)
    ..drawLine(const Offset(54, -63), const Offset(40, -44), groove);
  pen.rect(
    const Rect.fromLTWH(-8, -57, 12, 4),
    TripsColors.paper,
    lift: .6,
    radius: 2,
  );
  canvas.restore();

  if (!wheels) return;
  for (final x in carWheels) {
    paintWheel(canvas, Offset(x, -22), 22, roll);
  }
}

/// Position des essieux de [paintCar].
const carWheels = [-68.0, 64.0];

void paintWheel(Canvas canvas, Offset center, double radius, double roll) {
  final pen = PaperPen(canvas)
    ..circle(center, radius, TripsColors.ink, lift: 2);
  canvas
    ..save()
    ..translate(center.dx, center.dy)
    ..rotate(roll / radius);
  pen.circle(Offset.zero, radius * .58, TripsColors.paper, lift: 1, seed: 5);
  for (var i = 0; i < 5; i++) {
    canvas.drawCircle(
      Offset.fromDirection(i * 2 * math.pi / 5, radius * .34),
      radius * .1,
      Paint()..color = TripsColors.moss,
    );
  }
  canvas
    ..drawCircle(Offset.zero, radius * .12, Paint()..color = TripsColors.tomato)
    ..restore();
}

/// Un avion plié dans une feuille, le nez vers la droite (64 × 40).
void paintPaperPlane(Canvas canvas, {double lift = 6}) {
  PaperPen(canvas)
    ..poly(
      const [Offset(34, 0), Offset(-30, -20), Offset(-14, -1)],
      TripsColors.card,
      lift: lift,
      wobble: .3,
    )
    ..poly(
      const [Offset(34, 0), Offset(-14, -1), Offset(-20, 13)],
      TripsColors.sageLight,
      lift: 1,
      wobble: .3,
    )
    ..poly(
      const [Offset(34, 0), Offset(-9, 5), Offset(-27, 19)],
      TripsColors.paper,
      lift: lift * .7,
      wobble: .3,
    );
}

/// La voiture vue de dessus, pour la scène des places libres (150 × 290).
/// [filled] places sont occupées ; la valeur peut être fractionnaire.
void paintCarFromAbove(Canvas canvas, {double filled = 0}) {
  final pen = PaperPen(canvas);
  for (final wheel in const [
    Rect.fromLTWH(-80, -98, 16, 44),
    Rect.fromLTWH(64, -98, 16, 44),
    Rect.fromLTWH(-80, 62, 16, 44),
    Rect.fromLTWH(64, 62, 16, 44),
  ]) {
    pen.rect(wheel, TripsColors.ink, radius: 5, lift: 2);
  }
  pen.piece(
    smoothClosedPath(const [
      Offset(-44, -150),
      Offset(0, -156),
      Offset(44, -150),
      Offset(68, -122),
      Offset(72, -40),
      Offset(72, 60),
      Offset(68, 122),
      Offset(42, 148),
      Offset(0, 152),
      Offset(-42, 148),
      Offset(-68, 122),
      Offset(-72, 60),
      Offset(-72, -40),
      Offset(-68, -122),
    ]),
    TripsColors.tomato,
    lift: 10,
  );
  // Phares.
  pen
    ..circle(const Offset(-44, -140), 9, TripsColors.card, lift: 1)
    ..circle(const Offset(44, -140), 9, TripsColors.card, lift: 1);
  // Le toit est ouvert : on voit les sièges.
  final opening = cutPaperPath(
    const Rect.fromLTRB(-55, -70, 55, 108),
    borderRadius: BorderRadius.circular(20),
    wobble: 1.6,
    seed: 6,
  );
  pen.hole(opening, TripsColors.forest);
  canvas
    ..save()
    ..clipPath(opening);
  const seats = [
    Offset(-27, -18),
    Offset(27, -18),
    Offset(-27, 56),
    Offset(27, 56),
  ];
  const people = [
    TripsColors.paper,
    TripsColors.sageLight,
    TripsColors.kraft,
    TripsColors.tomato,
  ];
  const skin = Color(0xFF57432C);
  // Le volant, devant le conducteur.
  canvas.drawCircle(
    const Offset(-27, -50),
    13,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..color = TripsColors.ink,
  );
  for (var i = 0; i < seats.length; i++) {
    pen
      ..rect(
        Rect.fromCenter(center: seats[i], width: 44, height: 52),
        TripsColors.moss,
        radius: 9,
        lift: 2,
        seed: i + 2,
      )
      ..rect(
        Rect.fromCenter(
          center: seats[i].translate(0, 20),
          width: 44,
          height: 13,
        ),
        TripsColors.sageMid,
        radius: 5,
        lift: 1,
        seed: i + 7,
      );
    final presence = smooth(i == 0 ? 1 : (filled - i + 1));
    if (presence <= 0) continue;
    pen.at(seats[i].translate(0, (1 - presence) * -90), () {
      pen
        // Les bras : le conducteur tient le volant.
        ..strip(
          const Offset(-15, 4),
          Offset(i == 0 ? -9 : -13, i == 0 ? -26 : -14),
          people[i],
          width: 8,
        )
        ..strip(
          const Offset(15, 4),
          Offset(i == 0 ? 9 : 13, i == 0 ? -26 : -14),
          people[i],
          width: 8,
        )
        ..piece(
          cutPaperPath(
            const Rect.fromLTRB(-20, -4, 20, 15),
            borderRadius: BorderRadius.circular(9),
            seed: i + 3,
          ),
          people[i],
          lift: 2 + (1 - presence) * 22,
        );
      // Vue du ciel, une tête est une coiffure.
      switch (i) {
        case 0:
          pen
            ..rect(
              const Rect.fromLTRB(-8.5, -17, 8.5, -4),
              TripsColors.tomatoDark,
              radius: 5,
              lift: 1.5,
            )
            ..circle(const Offset(0, -1), 11, TripsColors.tomato, lift: 2.4);
        case 1:
          pen
            ..circle(const Offset(0, 11), 6.5, TripsColors.ink, lift: 2)
            ..circle(const Offset(0, -2), 11, TripsColors.ink, lift: 2.4);
        case 2:
          pen
            ..circle(const Offset(0, -3), 11, skin, lift: 2)
            ..piece(
              smoothClosedPath(const [
                Offset(-11, -2),
                Offset(0, -10),
                Offset(11, -2),
                Offset(7, 9),
                Offset(-7, 9),
              ]),
              TripsColors.ink,
              lift: 1,
            );
        case _:
          pen
            ..poly(
              const [Offset(-3, 6), Offset(9, 13), Offset(12, 4), Offset(3, 1)],
              TripsColors.sage,
              lift: 1.5,
            )
            ..circle(const Offset(0, -2), 11.5, TripsColors.sage, lift: 2.4);
      }
    }, s: .7 + presence * .3);
  }
  canvas.restore();
  // Pare-brise et lunette.
  pen
    ..poly(
      const [
        Offset(-50, -80),
        Offset(-42, -104),
        Offset(42, -104),
        Offset(50, -80),
      ],
      TripsColors.sageMist,
      lift: 1.5,
    )
    ..poly(
      const [
        Offset(-48, 114),
        Offset(48, 114),
        Offset(40, 128),
        Offset(-40, 128),
      ],
      TripsColors.sageMist,
      lift: 1.5,
    );
}

// -----------------------------------------------------------------------------
// Ciel
// -----------------------------------------------------------------------------

/// Soleil : un disque et sa couronne de languettes. [spin] la fait tourner.
void paintSun(
  Canvas canvas, {
  double radius = 60,
  double spin = 0,
  Color color = TripsColors.tomato,
  double rays = 1,
  double lift = 6,
}) {
  final pen = PaperPen(canvas);
  if (rays > 0) {
    canvas
      ..save()
      ..rotate(spin);
    const count = 18;
    for (var i = 0; i < count; i++) {
      canvas
        ..save()
        ..rotate(i * 2 * math.pi / count);
      final length = radius * (i.isEven ? .46 : .28) * rays;
      pen.poly(
        [
          Offset(radius * 1.16, -radius * .06),
          Offset(radius * 1.16 + length, -radius * .015),
          Offset(radius * 1.16 + length * .96, radius * .03),
          Offset(radius * 1.16, radius * .07),
        ],
        color,
        lift: lift * .5,
        seed: i + 1,
      );
      canvas.restore();
    }
    canvas.restore();
  }
  pen.circle(Offset.zero, radius, color, lift: lift, seed: 9);
}

/// Nuage : des disques réunis, la base coupée droit.
void paintCloud(
  Canvas canvas, {
  double width = 180,
  int seed = 1,
  Color color = TripsColors.card,
  double lift = 8,
}) {
  final count = 4 + (seed % 2);
  var path = Path()
    ..addPath(
      cutPaperPath(
        Rect.fromLTRB(-width * .48, -width * .13, width * .48, 0),
        borderRadius: BorderRadius.circular(width * .065),
        seed: seed,
      ),
      Offset.zero,
    );
  for (var i = 0; i < count; i++) {
    final t = (i + .5) / count;
    final height = math.sin(t * math.pi);
    final radius =
        width * (.1 + .1 * height) * (1 + .2 * paperNoise(seed, i + 5));
    path = Path.combine(
      PathOperation.union,
      path,
      cutPaperCircle(
        Offset(width * (t - .5) * .78, -width * (.09 + .07 * height)),
        radius,
        seed: seed + i,
      ),
    );
  }
  PaperPen(canvas).piece(path, color, lift: lift);
}

/// Étoile à cinq branches, légèrement maladroite.
Path starPath(Offset center, double radius, {double angle = 0, int seed = 1}) =>
    cutPolygon([
      for (var i = 0; i < 10; i++)
        center +
            Offset.fromDirection(
              angle - math.pi / 2 + i * math.pi / 5,
              (i.isEven ? radius : radius * .48) *
                  (1 + .05 * paperNoise(seed, i)),
            ),
    ]);

// -----------------------------------------------------------------------------
// Végétation
// -----------------------------------------------------------------------------

/// Cocotier, environ 190 px de haut.
void paintPalm(
  Canvas canvas, {
  int seed = 1,
  Color leaf = TripsColors.moss,
  Color leafLight = TripsColors.sageMid,
  double sway = 0,
  double lift = 4,
}) {
  final pen = PaperPen(canvas);
  final lean = 16.0 * (seed.isEven ? 1 : -1);
  final top = Offset(lean + sway * 8, -138);
  pen.piece(
    Path()
      ..moveTo(-7, 2)
      ..quadraticBezierTo(-6 - lean * .3, -70, top.dx - 4, top.dy)
      ..lineTo(top.dx + 4, top.dy)
      ..quadraticBezierTo(8 - lean * .3, -70, 8, 2)
      ..close(),
    TripsColors.kraftDark,
    lift: lift * .7,
  );
  // Une palme : une nervure qui monte puis retombe, des folioles en dessous.
  void frond(double side, double reach, double rise, double drop, Color color) {
    Offset at(double t) => Offset(
      (2 * t * (1 - t) * .55 + t * t) * reach,
      -2 * t * (1 - t) * rise + t * t * drop,
    );
    final upper = <Offset>[const Offset(0, -2.5)];
    final lower = <Offset>[const Offset(0, 3)];
    const teeth = 8;
    for (var i = 1; i <= teeth; i++) {
      final t = i / teeth;
      final slope = at(math.min(1, t + .03)) - at(t - .03);
      final along = slope / slope.distance;
      final up = Offset(along.dy, -along.dx);
      final half = math.sin(math.pi * (.16 + .8 * t)) * reach * .2;
      final spine = at(t);
      upper.add(spine + up * half * .34);
      lower
        ..add(spine - along * reach * .05 - up * half * .42)
        ..add(spine + along * reach * .015 - up * half);
    }
    canvas
      ..save()
      ..translate(top.dx, top.dy)
      ..scale(side, 1)
      ..rotate(sway * .05);
    pen.piece(
      Path()..addPolygon([...upper, at(1.04), ...lower.reversed], true),
      color,
      lift: lift,
    );
    canvas.restore();
  }

  final wild = paperNoise(seed, 3) * 5;
  frond(-1, 66 + wild, 34, 46, leafLight);
  frond(1, 68 - wild, 30, 50, leafLight);
  frond(-1, 82 - wild, 66, 14, leaf);
  frond(1, 80 + wild, 70, 10, leaf);
  frond(-1, 46 + wild, 92, -26, leafLight);
  frond(1, 42, 88, -30, leaf);
  pen
    ..circle(top.translate(-5, 6), 5.5, TripsColors.tomatoDeep, lift: 1.5)
    ..circle(top.translate(6, 7), 5, TripsColors.kraftDark, lift: 1.5);
}

/// Baobab, environ 200 px de haut.
void paintBaobab(
  Canvas canvas, {
  int seed = 1,
  Color trunk = TripsColors.kraftDark,
  Color leaf = TripsColors.moss,
  double lift = 4,
}) {
  final pen = PaperPen(canvas);
  pen.piece(
    Path()
      ..moveTo(-34, 2)
      ..quadraticBezierTo(-22, -50, -26, -86)
      ..quadraticBezierTo(-50, -112, -82, -124)
      ..lineTo(-79, -130)
      ..quadraticBezierTo(-46, -124, -22, -112)
      ..quadraticBezierTo(-26, -140, -40, -164)
      ..lineTo(-34, -167)
      ..quadraticBezierTo(-14, -140, -7, -116)
      ..quadraticBezierTo(0, -142, 16, -170)
      ..lineTo(22, -167)
      ..quadraticBezierTo(14, -138, 16, -112)
      ..quadraticBezierTo(42, -122, 74, -134)
      ..lineTo(77, -128)
      ..quadraticBezierTo(44, -106, 26, -84)
      ..quadraticBezierTo(22, -48, 36, 2)
      ..close(),
    trunk,
    lift: lift,
  );
  const tufts = [
    (Offset(-82, -132), 24.0),
    (Offset(-38, -170), 28.0),
    (Offset(20, -176), 27.0),
    (Offset(76, -138), 25.0),
    (Offset(-8, -146), 19.0),
  ];
  for (var i = 0; i < tufts.length; i++) {
    final (center, radius) = tufts[i];
    pen.piece(
      smoothClosedPath([
        for (var k = 0; k < 11; k++)
          center +
              Offset(
                math.cos(k * 2 * math.pi / 11) *
                    radius *
                    (1.3 + .2 * paperNoise(seed + i, k)),
                math.sin(k * 2 * math.pi / 11) *
                    radius *
                    (.66 + .16 * paperNoise(seed + i, k + 20)),
              ),
      ]),
      i.isEven ? leaf : TripsColors.sageMid,
      lift: lift,
    );
  }
}

/// Arbre à couronne ronde, en trois couches, environ 150 px de haut.
void paintTree(
  Canvas canvas, {
  int seed = 1,
  Color color = TripsColors.moss,
  double lift = 4,
}) {
  final pen = PaperPen(canvas)
    ..poly(
      const [Offset(-6, 2), Offset(-3, -60), Offset(3, -60), Offset(7, 2)],
      TripsColors.kraftDark,
      lift: lift * .6,
    );
  for (var i = 0; i < 3; i++) {
    final scale = 1 - i * .27;
    final center = Offset(-i * 5.0, -90 - i * 13.0);
    pen.piece(
      smoothClosedPath([
        for (var k = 0; k < 13; k++)
          center +
              Offset(
                math.cos(k * 2 * math.pi / 13) *
                    44 *
                    scale *
                    (1 + .13 * paperNoise(seed + i * 3, k)),
                math.sin(k * 2 * math.pi / 13) *
                    50 *
                    scale *
                    (1 + .13 * paperNoise(seed + i * 5, k)),
              ),
      ]),
      Color.lerp(color, TripsColors.sageLight, i * .28)!,
      lift: lift,
    );
  }
}

/// Feuille à la Matisse : une algue découpée d'un seul trait.
Path leafPath({double length = 120, int lobes = 5, int seed = 1}) {
  final right = <Offset>[];
  final left = <Offset>[];
  for (var i = 0; i < lobes; i++) {
    final t = (i + .5) / lobes;
    final width =
        length *
        .3 *
        math.sin(math.pi * (.16 + t * .8)) *
        (1 + .15 * paperNoise(seed, i));
    final y = -length * t;
    right
      ..add(Offset(width * .3, y + length / lobes * .34))
      ..add(Offset(width, y - length / lobes * .1))
      ..add(Offset(width * .96, y - length / lobes * .42));
    left
      ..add(Offset(-width * .3, y + length / lobes * .3))
      ..add(Offset(-width * .95, y - length / lobes * .06))
      ..add(Offset(-width, y - length / lobes * .4));
  }
  return smoothClosedPath([
    const Offset(5, 4),
    ...right,
    Offset(0, -length * 1.06),
    ...left.reversed,
    const Offset(-5, 4),
  ]);
}

/// Touffe d'herbe découpée en pointes.
Path grassPath({double width = 70, double height = 34, int seed = 1}) {
  final path = Path()..moveTo(-width / 2, 3);
  const blades = 7;
  for (var i = 0; i < blades; i++) {
    final x = -width / 2 + width * (i + .5) / blades;
    final h = height * (.62 + .38 * paperNoise(seed, i).abs());
    final lean = paperNoise(seed, i + 12) * 9;
    path
      ..quadraticBezierTo(x - 3, -h * .4, x + lean, -h)
      ..quadraticBezierTo(x + 3, -h * .35, x + width / blades / 2, 0);
  }
  return path
    ..lineTo(width / 2, 3)
    ..close();
}

/// Crête de colline, de gauche à droite : une somme de vagues calmes.
double hillHeight(double x, int seed, double amplitude, double wavelength) =>
    amplitude *
    (.62 * math.sin(x / wavelength * 2 * math.pi + seed * 1.3) +
        .28 * math.sin(x / wavelength * 4 * math.pi + seed * 2.9) +
        .1 * math.sin(x / wavelength * 10 * math.pi + seed * .7));

// -----------------------------------------------------------------------------
// Personnages
// -----------------------------------------------------------------------------

/// Un voyageur en papier, debout, environ 170 px de haut.
void paintPerson(
  Canvas canvas, {
  Color clothes = TripsColors.sage,
  Color accent = TripsColors.paper,
  int style = 0,
  double raise = 0,
  double lift = 4,
}) {
  final pen = PaperPen(canvas);
  const skin = Color(0xFF57432C);
  final dress = style.isOdd;

  // Jambes.
  if (!dress) {
    pen
      ..poly(
        const [
          Offset(-17, -66),
          Offset(-1, -66),
          Offset(-4, 0),
          Offset(-17, 0),
        ],
        TripsColors.forest,
        lift: lift * .6,
      )
      ..poly(
        const [Offset(1, -66), Offset(17, -66), Offset(17, 0), Offset(4, 0)],
        TripsColors.forest,
        lift: lift * .6,
        seed: 3,
      );
  } else {
    pen
      ..rect(const Rect.fromLTWH(-11, -20, 7, 20), skin, lift: lift * .5)
      ..rect(const Rect.fromLTWH(4, -20, 7, 20), skin, lift: lift * .5);
  }

  // Bras : l'un le long du corps, l'autre qui se lève.
  void arm(double side, double angle) {
    canvas
      ..save()
      ..translate(side * 19, -118)
      ..rotate(side * -angle);
    pen
      ..circle(Offset(side * 2, 52), 6, skin, lift: lift * .5)
      ..piece(
        cutPaperPath(
          const Rect.fromLTWH(-6, -4, 12, 52),
          borderRadius: BorderRadius.circular(6),
        ),
        clothes,
        lift: lift * .7,
      );
    canvas.restore();
  }

  arm(-1, .16);
  arm(1, .16 + raise * 2.3);

  // Buste ou robe.
  if (dress) {
    pen.piece(
      Path()
        ..moveTo(-18, -124)
        ..quadraticBezierTo(0, -131, 18, -124)
        ..quadraticBezierTo(17, -92, 17, -84)
        ..lineTo(33, -16)
        ..quadraticBezierTo(0, -9, -33, -16)
        ..lineTo(-17, -84)
        ..close(),
      clothes,
      lift: lift,
    );
    for (var i = 0; i < 3; i++) {
      final y = -30.0 - i * 14;
      final half = 27.0 - i * 4.2;
      for (var k = -2; k <= 2; k++) {
        pen.poly(
          [
            Offset(k * half / 2.6 - 4, y),
            Offset(k * half / 2.6, y - 6),
            Offset(k * half / 2.6 + 4, y),
            Offset(k * half / 2.6, y + 6),
          ],
          accent,
          lift: .5,
        );
      }
    }
  } else {
    pen
      ..piece(
        Path()
          ..moveTo(-21, -122)
          ..quadraticBezierTo(0, -131, 21, -122)
          ..lineTo(19, -62)
          ..lineTo(-19, -62)
          ..close(),
        clothes,
        lift: lift,
      )
      ..rect(const Rect.fromLTWH(-19.5, -96, 39, 8), accent, lift: .6);
  }

  // Tête et coiffure.
  pen
    ..rect(const Rect.fromLTWH(-5, -138, 10, 13), skin, lift: 1)
    ..circle(const Offset(0, -150), 17, skin, lift: lift * .7, seed: style + 2);
  switch (style % 4) {
    case 1:
      pen.piece(
        smoothClosedPath(const [
          Offset(-19, -150),
          Offset(-20, -168),
          Offset(-8, -182),
          Offset(12, -184),
          Offset(23, -172),
          Offset(19, -154),
          Offset(0, -162),
        ]),
        accent,
        lift: 2,
      );
    case 2:
      pen.piece(
        smoothClosedPath(const [
          Offset(-18, -153),
          Offset(-15, -170),
          Offset(2, -175),
          Offset(17, -168),
          Offset(18, -153),
          Offset(6, -161),
          Offset(-8, -161),
        ]),
        TripsColors.ink,
        lift: 1.5,
      );
    case 3:
      pen
        ..circle(const Offset(0, -174), 10, TripsColors.ink, lift: 1.5)
        ..piece(
          smoothClosedPath(const [
            Offset(-18, -150),
            Offset(-16, -168),
            Offset(0, -171),
            Offset(16, -168),
            Offset(18, -150),
            Offset(8, -160),
            Offset(-8, -160),
          ]),
          TripsColors.ink,
          lift: 1.5,
        );
    default:
      pen
        ..poly(
          const [
            Offset(-18, -158),
            Offset(-14, -172),
            Offset(12, -173),
            Offset(18, -158),
          ],
          TripsColors.tomato,
          lift: 1.5,
        )
        ..rect(
          const Rect.fromLTWH(4, -160, 23, 5),
          TripsColors.tomatoDark,
          lift: 1.5,
          radius: 2,
        );
  }
}

// -----------------------------------------------------------------------------
// Petites pièces
// -----------------------------------------------------------------------------

/// Punaise vue de dessus.
void paintPin(
  Canvas canvas,
  Offset center, {
  double radius = 8,
  Color color = TripsColors.tomato,
}) {
  PaperPen(canvas).circle(center, radius, color, lift: 3.5, seed: 4);
  canvas.drawCircle(
    center.translate(-radius * .3, -radius * .34),
    radius * .26,
    Paint()..color = const Color(0x8CFFFFFF),
  );
}

/// Morceau de ruban adhésif, bouts dentelés.
Path tapePath(Size size, {int seed = 1}) {
  final path = Path()..moveTo(0, 0);
  const teeth = 5;
  path.lineTo(size.width, 0);
  for (var i = 0; i < teeth; i++) {
    path
      ..lineTo(size.width - 3.5, size.height * (i + .5) / teeth)
      ..lineTo(size.width, size.height * (i + 1) / teeth);
  }
  path.lineTo(0, size.height);
  for (var i = teeth - 1; i >= 0; i--) {
    path
      ..lineTo(3.5, size.height * (i + .5) / teeth)
      ..lineTo(0, size.height * i / teeth);
  }
  return path..close();
}

/// Trait de coupe en pointillés.
void paintCutLine(
  Canvas canvas,
  List<Offset> points, {
  Color color = TripsColors.ink,
  double width = 2,
  double dash = 11,
  double gap = 8,
  double opacity = .6,
}) {
  final path = Path()..moveTo(points.first.dx, points.first.dy);
  for (final point in points.skip(1)) {
    path.lineTo(point.dx, point.dy);
  }
  final paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.butt
    ..color = color.withValues(alpha: opacity);
  for (final metric in path.computeMetrics()) {
    for (var at = 0.0; at < metric.length; at += dash + gap) {
      canvas.drawPath(metric.extractPath(at, at + dash), paint);
    }
  }
}
