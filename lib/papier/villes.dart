import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/theme/trips_theme.dart';

/// Les villes du voyage, en pages de livre animé : chaque ville est faite de
/// plusieurs couches qui se dressent l'une après l'autre.
///
/// Origine au sol, au centre ; `y` négatif vers le haut.
class PaperCity {
  const PaperCity({
    required this.name,
    required this.width,
    required this.height,
    required this.layers,
  });

  final String name;
  final double width;
  final double height;

  /// Du fond vers l'avant.
  final List<void Function(PaperPen pen)> layers;

  static PaperCity? of(String city) => switch (city) {
    'Abidjan' => abidjan,
    'Yamoussoukro' => yamoussoukro,
    'Bouaké' => bouake,
    'Korhogo' => korhogo,
    'San-Pédro' => sanPedro,
    'Grand-Bassam' => grandBassam,
    'Man' => man,
    'Daloa' => daloa,
    _ => null,
  };
}

const _white = TripsColors.card;
const _earth = Color(0xFFCDB487);
const _earthDark = Color(0xFFB2966A);

void _windows(
  PaperPen pen, {
  required double left,
  required double top,
  required int columns,
  required int rows,
  double dx = 11,
  double dy = 15,
  Size size = const Size(5, 8),
  Color color = TripsColors.moss,
}) {
  final paint = Paint()..color = color;
  for (var r = 0; r < rows; r++) {
    for (var c = 0; c < columns; c++) {
      pen.canvas.drawRect(
        Rect.fromLTWH(
          left + c * dx + paperNoise(r, c) * .5,
          top + r * dy + paperNoise(c, r + 7) * .5,
          size.width,
          size.height,
        ),
        paint,
      );
    }
  }
}

Path _arch(double x, double width, double height, [double y = 0]) => Path()
  ..moveTo(x - width / 2, y)
  ..lineTo(x - width / 2, y - height + width / 2)
  ..arcToPoint(
    Offset(x + width / 2, y - height + width / 2),
    radius: Radius.circular(width / 2),
  )
  ..lineTo(x + width / 2, y)
  ..close();

/// Bande d'eau découpée en vagues.
void _water(
  PaperPen pen,
  double from,
  double to, {
  double top = -26,
  Color color = TripsColors.sageMist,
  int seed = 1,
  double lift = 3,
}) {
  final path = Path()..moveTo(from, 6);
  path.lineTo(from, top);
  const wave = 34.0;
  final count = ((to - from) / wave).round();
  for (var i = 0; i < count; i++) {
    final x = from + (to - from) * i / count;
    final next = from + (to - from) * (i + 1) / count;
    path.quadraticBezierTo(
      (x + next) / 2 + paperNoise(seed, i) * 3,
      top - 11,
      next,
      top,
    );
  }
  path
    ..lineTo(to, 6)
    ..close();
  pen.piece(path, color, lift: lift);
}

// -----------------------------------------------------------------------------
// Abidjan : le Plateau, la lagune, le pont à haubans
// -----------------------------------------------------------------------------

final abidjan = PaperCity(
  name: 'Abidjan',
  width: 640,
  height: 340,
  layers: [
    (pen) {
      // Les tours de la cité administrative, aux sommets en biseau.
      pen
        ..poly(
          const [
            Offset(-150, 0),
            Offset(-150, -226),
            Offset(-132, -252),
            Offset(-112, -232),
            Offset(-112, 0),
          ],
          TripsColors.sageMid,
          seed: 2,
        )
        ..poly(
          const [
            Offset(-106, 0),
            Offset(-106, -268),
            Offset(-74, -292),
            Offset(-74, 0),
          ],
          TripsColors.sageLight,
          seed: 3,
        )
        ..poly(
          const [
            Offset(-68, 0),
            Offset(-68, -212),
            Offset(-50, -232),
            Offset(-30, -214),
            Offset(-30, 0),
          ],
          TripsColors.sageMid,
          seed: 4,
        );
      _windows(pen, left: -144, top: -214, columns: 3, rows: 13);
      _windows(pen, left: -100, top: -252, columns: 2, rows: 16, dx: 13);
      _windows(pen, left: -62, top: -200, columns: 3, rows: 12);
      // À droite, une tour à gradins et une tour arrondie.
      pen
        ..poly(
          const [
            Offset(120, 0),
            Offset(120, -282),
            Offset(134, -282),
            Offset(134, -300),
            Offset(156, -300),
            Offset(156, -282),
            Offset(170, -282),
            Offset(170, 0),
          ],
          TripsColors.sageLight,
          seed: 5,
        )
        ..piece(
          Path()
            ..moveTo(182, 0)
            ..lineTo(182, -210)
            ..quadraticBezierTo(206, -246, 230, -210)
            ..lineTo(230, 0)
            ..close(),
          TripsColors.sageMid,
        );
      _windows(pen, left: 127, top: -268, columns: 3, rows: 17, dx: 13);
      for (var i = 0; i < 4; i++) {
        pen.canvas.drawRect(
          Rect.fromLTWH(188.0 + i * 10, -204, 4, 190),
          Paint()..color = TripsColors.moss,
        );
      }
    },
    (pen) {
      // La Pyramide.
      pen.poly(
        const [
          Offset(-92, 0),
          Offset(-34, -186),
          Offset(46, -186),
          Offset(104, 0),
        ],
        _white,
        lift: 5,
      );
      final slot = Paint()..color = TripsColors.moss;
      for (var i = 0; i < 10; i++) {
        final t = i / 10;
        final y = -14.0 - i * 17;
        final left = -92 + 58 * (-y / 186) + 9;
        final right = 104 - 58 * (-y / 186) - 9;
        pen.canvas.drawRect(Rect.fromLTRB(left, y - 6 + t, right, y), slot);
      }
      pen
        ..rect(
          const Rect.fromLTRB(-10, -206, 3, 0),
          TripsColors.sageLight,
          lift: 2,
        )
        ..rect(
          const Rect.fromLTRB(11, -206, 24, 0),
          TripsColors.sageLight,
          lift: 2,
        )
        ..rect(
          const Rect.fromLTRB(-20, -212, 34, -200),
          TripsColors.tomato,
          lift: 2,
        );
    },
    (pen) {
      // La cathédrale Saint-Paul : une voile tendue par une croix.
      pen
        ..piece(
          Path()
            ..moveTo(136, 0)
            ..quadraticBezierTo(196, -44, 226, -172)
            ..quadraticBezierTo(246, -70, 316, 0)
            ..close(),
          _white,
          lift: 6,
        )
        ..hole(
          cutPolygon(const [Offset(186, 0), Offset(218, -74), Offset(226, 0)]),
          TripsColors.tomato,
        )
        ..hole(
          cutPolygon(const [Offset(232, 0), Offset(232, -82), Offset(266, 0)]),
          TripsColors.sageMid,
        )
        ..piece(
          Path()
            ..moveTo(219, -120)
            ..quadraticBezierTo(224, -190, 222, -232)
            ..lineTo(230, -234)
            ..quadraticBezierTo(232, -188, 234, -120)
            ..close(),
          _white,
          lift: 4,
        )
        ..piece(
          Path()
            ..moveTo(194, -206)
            ..quadraticBezierTo(226, -190, 260, -210)
            ..lineTo(260, -203)
            ..quadraticBezierTo(226, -180, 194, -198)
            ..close(),
          _white,
          lift: 3,
        );
      // Le pont à haubans, sur la lagune.
      const deck = -50.0;
      pen.poly(
        const [
          Offset(-232, 0),
          Offset(-206, -238),
          Offset(-198, -238),
          Offset(-172, 0),
          Offset(-182, 0),
          Offset(-202, -184),
          Offset(-222, 0),
        ],
        _white,
        lift: 5,
      );
      for (var i = 1; i <= 6; i++) {
        pen
          ..thread(
            Offset(-202, -232.0 + i * 9),
            Offset(-202.0 - i * 18, deck),
            TripsColors.tomato,
            width: 1.5,
          )
          ..thread(
            Offset(-202, -232.0 + i * 9),
            Offset(-202.0 + i * 18, deck),
            TripsColors.tomato,
            width: 1.5,
          );
      }
      pen.rect(
        const Rect.fromLTRB(-322, deck, -70, deck + 11),
        TripsColors.forest,
        lift: 4,
      );
      for (final x in const [-300.0, -262.0, -112.0, -84.0]) {
        pen.rect(
          Rect.fromLTRB(x, deck + 9, x + 7, 0),
          TripsColors.sageLight,
          lift: 2,
        );
      }
    },
    (pen) {
      _water(pen, -324, 12, top: -24, seed: 3);
      // Une pinasse traverse la lagune.
      pen
        ..piece(
          Path()
            ..moveTo(-166, -22)
            ..lineTo(-84, -22)
            ..lineTo(-95, -4)
            ..lineTo(-152, -4)
            ..close(),
          TripsColors.tomato,
        )
        ..rect(const Rect.fromLTRB(-150, -40, -100, -22), _white, lift: 2);
      _windows(
        pen,
        left: -145,
        top: -35,
        columns: 4,
        rows: 1,
        size: const Size(7, 8),
      );
      _water(pen, -324, -20, top: -10, color: TripsColors.sageLight, seed: 8);
      pen
        ..at(const Offset(60, 2), () => paintPalm(pen.canvas, seed: 2), s: .62)
        ..at(const Offset(112, 2), () => paintPalm(pen.canvas, seed: 3), s: .5)
        ..at(
          const Offset(292, 2),
          () => paintPalm(pen.canvas, seed: 4),
          s: .68,
        );
    },
  ],
);

// -----------------------------------------------------------------------------
// Yamoussoukro : la basilique
// -----------------------------------------------------------------------------

final yamoussoukro = PaperCity(
  name: 'Yamoussoukro',
  width: 640,
  height: 330,
  layers: [
    (pen) {
      // Le dôme, son tambour et la lanterne.
      pen
        ..rect(const Rect.fromLTRB(-92, -164, 92, -92), _white, lift: 4)
        ..piece(
          Path()
            ..moveTo(-96, -160)
            ..cubicTo(-92, -228, -44, -262, 0, -264)
            ..cubicTo(44, -262, 92, -228, 96, -160)
            ..close(),
          TripsColors.sageMid,
          lift: 5,
        );
      final rib = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..color = TripsColors.sageMist;
      for (final k in const [-.82, -.5, -.18, .18, .5, .82]) {
        pen.canvas.drawPath(
          Path()
            ..moveTo(94 * k, -161)
            ..quadraticBezierTo(84 * k, -236, 10 * k, -262),
          rib,
        );
      }
      for (var i = 0; i < 9; i++) {
        pen.hole(_arch(-76.0 + i * 19, 9, 36, -112), TripsColors.moss);
      }
      pen
        ..rect(const Rect.fromLTRB(-98, -170, 98, -160), _white, lift: 2)
        ..rect(const Rect.fromLTRB(-15, -290, 15, -260), _white, lift: 3)
        ..piece(
          Path()
            ..moveTo(-17, -288)
            ..quadraticBezierTo(0, -314, 17, -288)
            ..close(),
          TripsColors.sageMid,
          lift: 2,
        )
        ..rect(
          const Rect.fromLTRB(-2, -334, 2, -300),
          TripsColors.tomato,
          lift: 1.5,
        )
        ..rect(
          const Rect.fromLTRB(-9, -326, 9, -322),
          TripsColors.tomato,
          lift: 1.5,
        );
    },
    (pen) {
      // Les deux bras de la colonnade.
      for (final side in const [-1.0, 1.0]) {
        pen
          ..poly(
            [
              Offset(side * 108, 0),
              Offset(side * 108, -74),
              Offset(side * 306, -62),
              Offset(side * 306, 0),
            ],
            TripsColors.moss,
            lift: 4,
          )
          ..poly(
            [
              Offset(side * 104, -70),
              Offset(side * 104, -84),
              Offset(side * 312, -70),
              Offset(side * 312, -58),
            ],
            _white,
            lift: 3,
          );
        for (var i = 0; i < 11; i++) {
          final x = side * (120 + i * 18.0);
          pen.rect(
            Rect.fromLTRB(x - 3.6, -71 + i * .9, x + 3.6, 0),
            _white,
            lift: 1.6,
            seed: i + 1,
          );
        }
      }
    },
    (pen) {
      // Le corps central et son portique.
      pen
        ..rect(
          const Rect.fromLTRB(-112, -96, 112, 0),
          TripsColors.moss,
          lift: 5,
        )
        ..rect(const Rect.fromLTRB(-118, -110, 118, -94), _white, lift: 4);
      for (var i = 0; i < 9; i++) {
        final x = -100.0 + i * 25;
        pen
          ..rect(
            Rect.fromLTRB(x - 5.5, -94, x + 5.5, 0),
            _white,
            lift: 2.4,
            seed: i + 3,
          )
          ..rect(
            Rect.fromLTRB(x - 8.5, -97, x + 8.5, -90),
            _white,
            lift: 1,
            seed: i + 5,
          );
      }
      pen
        ..hole(_arch(0, 17, 60), TripsColors.tomatoDeep)
        ..rect(
          const Rect.fromLTRB(-128, -8, 128, 2),
          TripsColors.sageMist,
          lift: 2,
        );
    },
    (pen) {
      // Le parterre.
      for (final x in const [-268.0, -214.0, 214.0, 268.0]) {
        pen.at(
          Offset(x, 2),
          () => paintTree(pen.canvas, seed: x.round().abs()),
          s: .44,
        );
      }
      for (final x in const [-160.0, 160.0]) {
        pen.at(
          Offset(x, 2),
          () => paintPalm(pen.canvas, seed: x < 0 ? 1 : 2),
          s: .6,
        );
      }
    },
  ],
);

// -----------------------------------------------------------------------------
// Bouaké : le marché
// -----------------------------------------------------------------------------

void _awning(PaperPen pen, double x, double width, double top, Color color) {
  final stripes = 6;
  final step = width / stripes;
  pen
    ..rect(
      Rect.fromLTRB(x + 4, top + 10, x + 9, 0),
      TripsColors.kraftDark,
      lift: 1.5,
    )
    ..rect(
      Rect.fromLTRB(x + width - 9, top + 10, x + width - 4, 0),
      TripsColors.kraftDark,
      lift: 1.5,
    );
  for (var i = 0; i < stripes; i++) {
    final left = x + i * step;
    pen.piece(
      Path()
        ..moveTo(left + (i - stripes / 2) * -1.6, top)
        ..lineTo(left + step + (i + 1 - stripes / 2) * -1.6, top)
        ..lineTo(left + step, top + 26)
        ..arcToPoint(Offset(left, top + 26), radius: Radius.circular(step / 2))
        ..close(),
      i.isEven ? color : _white,
      lift: 3,
      thickness: .6,
    );
  }
}

final bouake = PaperCity(
  name: 'Bouaké',
  width: 640,
  height: 300,
  layers: [
    (pen) {
      // Les arcades du centre et le château d'eau.
      pen
        ..piece(
          Path()
            ..moveTo(196, 0)
            ..lineTo(206, -190)
            ..lineTo(170, -232)
            ..lineTo(270, -232)
            ..lineTo(234, -190)
            ..lineTo(244, 0)
            ..close(),
          TripsColors.sageLight,
          lift: 4,
        )
        ..rect(
          const Rect.fromLTRB(162, -250, 278, -230),
          TripsColors.sageMid,
          lift: 3,
        )
        ..rect(const Rect.fromLTRB(-300, -128, 150, 0), _white, lift: 4)
        ..poly(
          const [
            Offset(-314, -124),
            Offset(-286, -164),
            Offset(136, -164),
            Offset(164, -124),
          ],
          TripsColors.tomatoDark,
          lift: 4,
        );
      for (var i = 0; i < 10; i++) {
        pen.hole(_arch(-276.0 + i * 44, 27, 92), TripsColors.moss);
      }
      pen.poly(
        const [Offset(-112, -160), Offset(-76, -202), Offset(-40, -160)],
        _white,
        lift: 3,
      );
      pen.circle(const Offset(-76, -174), 8, TripsColors.tomato, lift: 1);
    },
    (pen) {
      _awning(pen, -258, 118, -98, TripsColors.tomato);
      _awning(pen, -118, 126, -112, TripsColors.sageMid);
      _awning(pen, 34, 120, -96, TripsColors.tomato);
      // Étals : mangues, tomates, pagnes.
      for (final (x, width) in const [
        (-254.0, 110.0),
        (-112.0, 114.0),
        (40.0, 108.0),
      ]) {
        pen.rect(Rect.fromLTWH(x, -36, width, 36), TripsColors.kraft, lift: 3);
      }
      for (var i = 0; i < 9; i++) {
        pen
          ..circle(
            Offset(-246.0 + i * 12, -41.0 - (i % 3) * 5),
            7.5,
            i % 3 == 1 ? TripsColors.kraftDark : TripsColors.tomato,
            lift: 1.6,
            seed: i + 1,
          )
          ..circle(
            Offset(48.0 + i * 11.4, -41.0 - (i.isOdd ? 6 : 0)),
            7,
            i.isEven ? TripsColors.sageMid : TripsColors.kraftDark,
            lift: 1.6,
            seed: i + 4,
          );
      }
      const cloths = [
        TripsColors.tomato,
        _white,
        TripsColors.sage,
        TripsColors.forest,
        _white,
        TripsColors.tomato,
        TripsColors.kraft,
      ];
      for (var i = 0; i < cloths.length; i++) {
        pen.rect(
          Rect.fromLTWH(-106.0 + i * 15, -76, 13, 41),
          cloths[i],
          lift: 1.6,
          seed: i + 2,
        );
      }
    },
    (pen) {
      pen
        ..at(
          const Offset(-158, 2),
          () => paintPerson(
            pen.canvas,
            style: 1,
            clothes: TripsColors.sageLight,
            accent: TripsColors.tomato,
          ),
          s: .58,
        )
        ..at(
          const Offset(12, 2),
          () => paintPerson(
            pen.canvas,
            style: 3,
            clothes: TripsColors.kraft,
            accent: TripsColors.tomatoDark,
          ),
          s: .6,
        )
        ..at(
          const Offset(186, 2),
          () => paintPerson(
            pen.canvas,
            clothes: _white,
            accent: TripsColors.sageMid,
          ),
          s: .6,
        );
      // Grand parasol.
      pen.thread(
        const Offset(268, 0),
        const Offset(268, -132),
        TripsColors.kraftDark,
        width: 5,
      );
      for (var i = 0; i < 6; i++) {
        final a = -70.0 + i * 23.4;
        pen.piece(
          Path()
            ..moveTo(268, -152)
            ..quadraticBezierTo(268 + a * .7, -140, 268 + a, -104)
            ..quadraticBezierTo(268 + a + 11.7, -113, 268 + a + 23.4, -104)
            ..quadraticBezierTo(268 + (a + 23.4) * .7, -140, 268, -152)
            ..close(),
          i.isEven ? TripsColors.tomato : _white,
          lift: 3,
          thickness: .6,
        );
      }
    },
  ],
);

// -----------------------------------------------------------------------------
// Korhogo : le Nord, banco et greniers
// -----------------------------------------------------------------------------

void _granary(PaperPen pen, double x, double scale) {
  pen.at(Offset(x, 0), () {
    pen
      ..piece(
        Path()
          ..moveTo(-30, 0)
          ..quadraticBezierTo(-36, -44, -29, -78)
          ..lineTo(29, -78)
          ..quadraticBezierTo(36, -44, 30, 0)
          ..close(),
        _earth,
        lift: 4,
      )
      ..rect(const Rect.fromLTRB(-9, -56, 9, -32), TripsColors.forest, lift: 0);
    for (var i = 0; i < 3; i++) {
      final half = 46.0 - i * 13;
      final y = -66.0 - i * 23;
      pen.piece(
        Path()
          ..moveTo(-half, y)
          ..lineTo(0, y - 34 - (i == 2 ? 10 : 0))
          ..lineTo(half, y)
          ..quadraticBezierTo(0, y + 10, -half, y)
          ..close(),
        i.isEven ? TripsColors.moss : TripsColors.sageMid,
        lift: 3,
      );
    }
  }, s: scale);
}

final korhogo = PaperCity(
  name: 'Korhogo',
  width: 640,
  height: 310,
  layers: [
    (pen) {
      // Le mont Korhogo.
      pen
        ..piece(
          smoothClosedPath(const [
            Offset(-330, 10),
            Offset(-300, -60),
            Offset(-220, -120),
            Offset(-150, -188),
            Offset(-70, -202),
            Offset(0, -150),
            Offset(90, -116),
            Offset(200, -86),
            Offset(320, -20),
            Offset(330, 20),
          ]),
          TripsColors.sageLight,
          lift: 5,
        )
        ..piece(
          smoothClosedPath(const [
            Offset(-310, 12),
            Offset(-240, -54),
            Offset(-160, -70),
            Offset(-40, -100),
            Offset(80, -62),
            Offset(220, -58),
            Offset(330, 10),
          ]),
          TripsColors.sageMid,
          lift: 5,
        );
    },
    (pen) {
      // La mosquée de style soudanais et ses poutres saillantes.
      final wall = Path()..moveTo(-170, 0);
      const peaks = [
        (-156.0, -128.0),
        (-118.0, -112.0),
        (-80.0, -134.0),
        (-40.0, -118.0),
        (42.0, -118.0),
        (80.0, -134.0),
        (118.0, -112.0),
        (156.0, -128.0),
      ];
      wall.lineTo(-170, -84);
      for (final (x, y) in peaks) {
        wall
          ..quadraticBezierTo(x - 10, -92, x - 4, y + 8)
          ..quadraticBezierTo(x, y - 6, x + 4, y + 8)
          ..quadraticBezierTo(x + 10, -92, x + 19, -88);
      }
      wall
        ..lineTo(170, 0)
        ..close();
      pen.piece(wall, _earth, lift: 6);
      // Contreforts.
      for (final x in const [-138.0, -99.0, -60.0, 60.0, 99.0, 138.0]) {
        pen.piece(
          Path()
            ..moveTo(x - 9, 0)
            ..lineTo(x - 5, -82)
            ..quadraticBezierTo(x, -94, x + 5, -82)
            ..lineTo(x + 9, 0)
            ..close(),
          _earthDark,
          lift: 2,
        );
      }
      // Le minaret.
      pen.piece(
        Path()
          ..moveTo(-44, 0)
          ..quadraticBezierTo(-36, -120, -17, -206)
          ..quadraticBezierTo(0, -248, 17, -206)
          ..quadraticBezierTo(36, -120, 44, 0)
          ..close(),
        _earth,
        lift: 6,
      );
      final beam = Paint()
        ..color = TripsColors.forest
        ..strokeWidth = 3.4
        ..strokeCap = StrokeCap.butt;
      for (var row = 0; row < 5; row++) {
        final y = -72.0 - row * 30;
        final half = 34.0 - row * 4.6;
        for (var i = 0; i < 4; i++) {
          final x = -half + 2 * half * i / 3;
          pen.canvas.drawLine(Offset(x - 4, y), Offset(x + 4, y - 1), beam);
        }
      }
      pen
        ..circle(const Offset(0, -238), 7, _white, lift: 2)
        ..hole(_arch(0, 24, 48), TripsColors.forest);
      for (final (x, y) in peaks) {
        pen.circle(Offset(x, y), 3.6, _white, lift: 1);
      }
    },
    (pen) {
      _granary(pen, -232, 1);
      _granary(pen, -290, .74);
      _granary(pen, 234, .92);
      pen
        ..at(
          const Offset(292, 2),
          () => paintBaobab(pen.canvas, seed: 5),
          s: .66,
        )
        ..at(
          const Offset(-182, 2),
          () => paintPerson(
            pen.canvas,
            style: 1,
            clothes: TripsColors.tomato,
            accent: _white,
          ),
          s: .46,
        );
    },
  ],
);

// -----------------------------------------------------------------------------
// Les autres destinations, pour les billets
// -----------------------------------------------------------------------------

final sanPedro = PaperCity(
  name: 'San-Pédro',
  width: 560,
  height: 250,
  layers: [
    (pen) {
      pen.piece(
        smoothClosedPath(const [
          Offset(-290, 10),
          Offset(-270, -70),
          Offset(-180, -116),
          Offset(-90, -84),
          Offset(20, -54),
          Offset(120, -50),
          Offset(280, -46),
          Offset(290, 12),
        ]),
        TripsColors.sageMid,
        lift: 5,
      );
      _water(pen, -286, 286, top: -44, color: TripsColors.sageMist, seed: 2);
    },
    (pen) {
      // Le cargo du port et la pirogue.
      pen
        ..poly(
          const [
            Offset(30, -52),
            Offset(214, -52),
            Offset(196, -18),
            Offset(50, -18),
          ],
          TripsColors.tomato,
          lift: 4,
        )
        ..rect(const Rect.fromLTRB(170, -98, 200, -52), _white, lift: 3);
      const boxes = [
        TripsColors.kraft,
        TripsColors.moss,
        _white,
        TripsColors.sageMid,
        TripsColors.kraftDark,
        TripsColors.sageLight,
      ];
      for (var i = 0; i < boxes.length; i++) {
        pen.rect(
          Rect.fromLTWH(48.0 + (i % 3) * 38, -70.0 - (i ~/ 3) * 18, 35, 17),
          boxes[i],
          lift: 1.6,
          seed: i + 1,
        );
      }
      _water(pen, -286, 286, top: -22, color: TripsColors.sageLight, seed: 5);
    },
    (pen) {
      pen
        ..piece(
          smoothClosedPath(const [
            Offset(-300, 14),
            Offset(-280, -16),
            Offset(-170, -20),
            Offset(-40, -8),
            Offset(140, -3),
            Offset(300, 0),
            Offset(300, 16),
          ]),
          TripsColors.kraft,
          lift: 3,
        )
        ..at(const Offset(-206, -8), () => paintPalm(pen.canvas, seed: 1))
        ..at(
          const Offset(-128, -4),
          () => paintPalm(pen.canvas, seed: 2),
          s: .8,
        );
    },
  ],
);

final grandBassam = PaperCity(
  name: 'Grand-Bassam',
  width: 560,
  height: 260,
  layers: [
    (pen) {
      _water(pen, -286, 286, top: -56, color: TripsColors.sageMist, seed: 6);
      // Le phare.
      pen
        ..poly(
          const [
            Offset(146, 0),
            Offset(156, -186),
            Offset(192, -186),
            Offset(202, 0),
          ],
          _white,
          lift: 5,
        )
        ..poly(
          const [
            Offset(149, -56),
            Offset(151.4, -96),
            Offset(196.6, -96),
            Offset(199, -56),
          ],
          TripsColors.tomato,
          lift: 1,
        )
        ..poly(
          const [
            Offset(153.6, -138),
            Offset(155.6, -172),
            Offset(192.4, -172),
            Offset(194.4, -138),
          ],
          TripsColors.tomato,
          lift: 1,
        )
        ..rect(
          const Rect.fromLTRB(150, -196, 198, -186),
          TripsColors.forest,
          lift: 2,
        )
        ..rect(
          const Rect.fromLTRB(160, -222, 188, -196),
          TripsColors.sageMist,
          lift: 2,
        )
        ..poly(
          const [Offset(154, -220), Offset(174, -244), Offset(194, -220)],
          TripsColors.tomato,
          lift: 3,
        );
    },
    (pen) {
      // Une maison coloniale à galerie.
      pen
        ..rect(const Rect.fromLTRB(-190, -130, 76, 0), _white, lift: 5)
        ..poly(
          const [
            Offset(-206, -126),
            Offset(-166, -170),
            Offset(52, -170),
            Offset(92, -126),
          ],
          TripsColors.tomatoDark,
          lift: 4,
        )
        ..rect(
          const Rect.fromLTRB(-198, -72, 84, -62),
          TripsColors.sageLight,
          lift: 2.4,
        );
      for (var i = 0; i < 6; i++) {
        final x = -166.0 + i * 44;
        pen
          ..hole(_arch(x, 25, 52), TripsColors.moss)
          ..hole(_arch(x, 22, 44, -74), TripsColors.sageMid);
      }
    },
    (pen) {
      pen
        ..at(const Offset(-230, 2), () => paintPalm(pen.canvas, seed: 2))
        ..at(
          const Offset(110, 2),
          () => paintPalm(pen.canvas, seed: 3),
          s: .86,
        );
    },
  ],
);

final man = PaperCity(
  name: 'Man',
  width: 560,
  height: 270,
  layers: [
    (pen) {
      // La Dent de Man.
      pen.piece(
        cutPolygon(const [
          Offset(-60, 0),
          Offset(-20, -120),
          Offset(4, -150),
          Offset(16, -226),
          Offset(44, -248),
          Offset(70, -226),
          Offset(82, -168),
          Offset(120, -120),
          Offset(196, 0),
        ], wobble: 2),
        TripsColors.sageLight,
        lift: 6,
      );
    },
    (pen) {
      pen
        ..piece(
          smoothClosedPath(const [
            Offset(-290, 12),
            Offset(-260, -96),
            Offset(-190, -158),
            Offset(-120, -120),
            Offset(-50, -70),
            Offset(40, -62),
            Offset(130, -104),
            Offset(220, -84),
            Offset(290, 12),
          ]),
          TripsColors.sageMid,
          lift: 6,
        )
        // La cascade : des rubans verticaux qui tombent de la crête.
        ..piece(
          Path()
            ..moveTo(-212, -140)
            ..quadraticBezierTo(-188, -152, -160, -136)
            ..cubicTo(-166, -96, -154, -50, -160, 2)
            ..lineTo(-216, 2)
            ..cubicTo(-210, -50, -220, -96, -212, -140)
            ..close(),
          TripsColors.sageLight,
          lift: 3,
        )
        ..piece(
          Path()
            ..moveTo(-205, -138)
            ..quadraticBezierTo(-198, -144, -190, -143)
            ..cubicTo(-195, -100, -186, -54, -192, 2)
            ..lineTo(-208, 2)
            ..cubicTo(-201, -54, -212, -100, -205, -138)
            ..close(),
          _white,
          lift: 1.4,
        )
        ..piece(
          Path()
            ..moveTo(-183, -142)
            ..quadraticBezierTo(-175, -141, -168, -135)
            ..cubicTo(-173, -92, -162, -60, -168, 2)
            ..lineTo(-184, 2)
            ..cubicTo(-178, -50, -189, -96, -183, -142)
            ..close(),
          _white,
          lift: 1.4,
        )
        ..piece(
          smoothClosedPath(const [
            Offset(-232, 5),
            Offset(-226, -9),
            Offset(-212, -8),
            Offset(-204, -20),
            Offset(-190, -11),
            Offset(-178, -22),
            Offset(-166, -9),
            Offset(-150, -11),
            Offset(-142, 5),
          ]),
          _white,
          lift: 2,
        );
    },
    (pen) {
      // Le pont de lianes.
      const left = Offset(-86, -70);
      const right = Offset(176, -70);
      for (var i = 0; i <= 14; i++) {
        final t = i / 14;
        final x = left.dx + (right.dx - left.dx) * t;
        final sag = math.sin(math.pi * t);
        pen.thread(
          Offset(x, -72 + sag * 18),
          Offset(x + (t - .5) * -8, -36 + sag * 22),
          TripsColors.kraftDark,
          width: 1.4,
        );
      }
      final rope = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.6
        ..strokeCap = StrokeCap.round
        ..color = TripsColors.kraftDark;
      pen.canvas
        ..drawPath(
          Path()
            ..moveTo(left.dx, left.dy)
            ..quadraticBezierTo(45, -34, right.dx, right.dy),
          rope,
        )
        ..drawPath(
          Path()
            ..moveTo(left.dx + 2, -36)
            ..quadraticBezierTo(45, 8, right.dx - 2, -36),
          rope..strokeWidth = 6,
        );
      for (final (x, s, seed) in const [
        (-110.0, .9, 1),
        (-240.0, .74, 3),
        (200.0, .95, 5),
        (252.0, .7, 8),
      ]) {
        pen.at(Offset(x, 2), () => paintTree(pen.canvas, seed: seed), s: s);
      }
    },
  ],
);

final daloa = PaperCity(
  name: 'Daloa',
  width: 560,
  height: 240,
  layers: [
    (pen) {
      for (final (x, s, seed) in const [
        (-230.0, 1.3, 2),
        (-130.0, 1.42, 6),
        (-20.0, 1.26, 9),
        (90.0, 1.46, 4),
        (200.0, 1.3, 7),
      ]) {
        pen.at(
          Offset(x, 2),
          () => paintTree(pen.canvas, seed: seed, color: TripsColors.sageMid),
          s: s,
        );
      }
    },
    (pen) {
      // Un cacaoyer et ses cabosses.
      pen.poly(
        const [
          Offset(-12, 2),
          Offset(-7, -90),
          Offset(-40, -138),
          Offset(-34, -142),
          Offset(0, -104),
          Offset(30, -146),
          Offset(36, -142),
          Offset(9, -90),
          Offset(13, 2),
        ],
        TripsColors.kraftDark,
        lift: 4,
      );
      for (var i = 0; i < 7; i++) {
        final angle = -math.pi + i * math.pi / 6;
        pen.at(
          Offset(math.cos(angle) * 34, -150 + math.sin(angle) * 20),
          () => pen.piece(
            smoothClosedPath(const [
              Offset(0, 8),
              Offset(17, -16),
              Offset(14, -50),
              Offset(0, -76),
              Offset(-14, -50),
              Offset(-17, -16),
            ]),
            i.isEven ? TripsColors.moss : TripsColors.sage,
            lift: 3,
          ),
          angle: angle + math.pi / 2,
        );
      }
      for (final (dx, dy, color) in const [
        (-13.0, -66.0, TripsColors.tomato),
        (14.0, -46.0, TripsColors.kraft),
        (-12.0, -30.0, TripsColors.tomatoDark),
        (32.0, -112.0, TripsColors.tomato),
        (-34.0, -108.0, TripsColors.kraft),
      ]) {
        pen.piece(
          smoothClosedPath([
            Offset(dx, dy - 4),
            Offset(dx + 9, dy + 6),
            Offset(dx + 8, dy + 22),
            Offset(dx, dy + 32),
            Offset(dx - 8, dy + 22),
            Offset(dx - 9, dy + 6),
          ]),
          color,
          lift: 2.4,
        );
      }
    },
    (pen) {
      for (final (x, color) in const [
        (-170.0, TripsColors.kraft),
        (-122.0, _earth),
        (128.0, TripsColors.kraft),
      ]) {
        pen.piece(
          smoothClosedPath([
            Offset(x - 26, 4),
            Offset(x - 30, -20),
            Offset(x - 18, -42),
            Offset(x, -38),
            Offset(x + 18, -42),
            Offset(x + 30, -20),
            Offset(x + 26, 4),
          ]),
          color,
          lift: 3,
        );
      }
      pen.at(
        const Offset(186, 2),
        () => paintPerson(
          pen.canvas,
          clothes: TripsColors.tomato,
          accent: _white,
        ),
        s: .6,
      );
    },
  ],
);
