import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/defilement.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/page.dart';
import 'package:trips/papier/villes.dart';
import 'package:trips/theme/trips_theme.dart';

/// Le minutage du voyage, en écrans défilés.
abstract final class Voyage {
  static const duree = 7.6;

  /// Instants où la voiture est arrêtée dans chaque ville.
  static const arrivees = [1.75, 3.1, 4.5, 5.9];
  static const departs = [2.45, 3.85, 5.25, 6.85];

  static final villes = [abidjan, yamoussoukro, bouake, korhogo];

  static double coupe(double s) => interval(s, .015, .9);
  static double envol(double s) => interval(s, .9, 1.5);

  /// Position de la caméra, en villes. Elle dérive un peu à l'arrêt : rien
  /// n'est jamais tout à fait figé.
  static double camera(double s) {
    var at = 0.0;
    for (var i = 0; i < 3; i++) {
      at += smooth(interval(s, departs[i], arrivees[i + 1]));
    }
    return at + _derive(s);
  }

  static double _derive(double s) => .022 * (s - arrivees[0]);

  /// Place de la ville [i] sur la route, dérive comprise.
  static double ville(int i) => i + _derive((arrivees[i] + departs[i]) / 2);

  /// Présence de la ville [i] : 0 loin, 1 à l'arrêt, 0 une fois dépassée.
  static double etape(int i, double s) {
    final enter = interval(s, arrivees[i] - .32, arrivees[i] + .12);
    final leave = interval(s, departs[i] - .02, departs[i] + .3);
    return enter * (1 - leave);
  }

  static double nuit(double s) => smooth(interval(s, 4.9, 6.1));

  /// Voyageurs à bord, conducteur compris.
  static int aBord(double s) {
    if (s > arrivees[3] + .42) return 1;
    var count = 1;
    for (var i = 0; i < 3; i++) {
      if (s > arrivees[i] + .42) count++;
    }
    return count;
  }
}

/// Le décor : un théâtre de papier en plusieurs plans, qui défilent à des
/// vitesses différentes.
class Monde {
  Monde() {
    _composer();
  }

  final _atelier = SpriteAtelier();
  final _voiture = CarSprites();
  double _preparedFor = 0;
  bool _toutPrepare = false;

  static const _periodeLoin = 1500.0;
  static const _periodePres = 1760.0;
  static const _periodeAvant = 1340.0;

  void dispose() {
    _atelier.dispose();
    _voiture.dispose();
  }

  // ---------------------------------------------------------------------------
  // Fabrication des pièces
  // ---------------------------------------------------------------------------

  static double _crete(double x, double period, int seed, double height) {
    final a = x / period * 2 * math.pi;
    return height *
        (.5 +
            .27 * math.sin(2 * a + seed) +
            .17 * math.sin(3 * a + seed * 2.3) +
            .06 * math.sin(7 * a + seed * 1.7));
  }

  static Path _colline(double period, int seed, double height) {
    final path = Path()..moveTo(-60, 60);
    for (var x = -60.0; x <= period + 60; x += 20) {
      path.lineTo(x, -_crete(x, period, seed, height));
    }
    return path
      ..lineTo(period + 60, 60)
      ..close();
  }

  void _composer() {
    _atelier
      ..add(
        'loin',
        const Rect.fromLTRB(0, -230, _periodeLoin, 50),
        (canvas) => PaperPen(canvas).piece(
          _colline(_periodeLoin, 2, 200),
          Color.lerp(TripsColors.sage, TripsColors.sageMid, .5)!,
          lift: 8,
        ),
      )
      ..add('pres', const Rect.fromLTRB(0, -260, _periodePres, 50), (canvas) {
        final pen = PaperPen(canvas)
          ..piece(_colline(_periodePres, 5, 130), TripsColors.sageMid, lift: 8);
        for (var i = 0; i < 11; i++) {
          final x = 80 + i * (_periodePres - 160) / 10.4;
          final y = 14 - _crete(x, _periodePres, 5, 130);
          if (i % 5 == 2) {
            pen.at(
              Offset(x, y),
              () => paintBaobab(canvas, seed: i, leaf: TripsColors.moss),
              s: .5,
            );
          } else {
            pen.at(
              Offset(x, y),
              () => paintTree(canvas, seed: i + 2, color: TripsColors.moss),
              s: .46 + .12 * paperNoise(4, i),
            );
          }
        }
      })
      ..add('avant', const Rect.fromLTRB(0, -150, _periodeAvant, 60), (canvas) {
        final pen = PaperPen(canvas);
        for (var i = 0; i < 8; i++) {
          final x = 70 + i * (_periodeAvant - 140) / 7.4;
          if (i % 3 == 1) {
            for (final (angle, length) in const [
              (-.62, 104.0),
              (.58, 96.0),
              (-.04, 122.0),
            ]) {
              pen.at(
                Offset(x, 10),
                () => pen.piece(
                  leafPath(length: length, seed: i),
                  i.isEven ? TripsColors.moss : TripsColors.greenDark,
                  lift: 6,
                ),
                angle: angle,
              );
            }
          } else {
            pen.at(
              Offset(x, -24),
              () => pen.piece(
                grassPath(width: 96, height: 62, seed: i + 3),
                TripsColors.greenDark,
                lift: 5,
              ),
            );
          }
        }
        pen.piece(_colline(_periodeAvant, 9, 42), TripsColors.forest, lift: 8);
      })
      ..add(
        'soleil',
        const Rect.fromLTRB(-180, -180, 190, 190),
        (canvas) => paintSun(canvas, radius: 100, lift: 9),
      )
      ..add('lune', const Rect.fromLTRB(-80, -80, 90, 90), (canvas) {
        PaperPen(canvas)
          ..circle(Offset.zero, 60, TripsColors.paper, lift: 8)
          ..hole(
            cutPaperCircle(const Offset(-18, -14), 12, seed: 3),
            TripsColors.sageLight,
          )
          ..hole(
            cutPaperCircle(const Offset(20, 12), 17, seed: 5),
            TripsColors.sageLight,
          )
          ..hole(
            cutPaperCircle(const Offset(-12, 26), 7, seed: 7),
            TripsColors.sageLight,
          );
      })
      ..add(
        'etoile',
        const Rect.fromLTRB(-26, -26, 32, 34),
        (canvas) =>
            PaperPen(canvas)
                .piece(starPath(Offset.zero, 17), TripsColors.paper, lift: 5),
      )
      ..add(
        'fumee',
        const Rect.fromLTRB(-24, -24, 28, 30),
        (canvas) =>
            PaperPen(canvas).circle(Offset.zero, 15, TripsColors.card, lift: 3),
      );
    for (var i = 0; i < 3; i++) {
      _atelier.add(
        ('nuage', i),
        const Rect.fromLTRB(-130, -110, 145, 40),
        (canvas) => paintCloud(canvas, width: 210, seed: i + 2),
      );
      _atelier.add(
        ('voyageur', i),
        const Rect.fromLTRB(-60, -190, 70, 26),
        (canvas) => paintPerson(
          canvas,
          style: const [1, 0, 3][i],
          clothes: const [
            TripsColors.paper,
            TripsColors.kraft,
            TripsColors.tomatoSoft,
          ][i],
          accent: const [
            TripsColors.tomato,
            TripsColors.moss,
            TripsColors.tomato,
          ][i],
          raise: 1,
        ),
      );
    }
    for (var i = 0; i < Voyage.villes.length; i++) {
      final city = Voyage.villes[i];
      final frame = Rect.fromLTRB(
        -city.width / 2 - 70,
        -city.height - 70,
        city.width / 2 + 70,
        40,
      );
      for (var l = 0; l < city.layers.length; l++) {
        _atelier.add(
          ('ville', i, l),
          frame,
          (canvas) => city.layers[l](PaperPen(canvas)),
        );
      }
      _atelier.add(
        ('panneau', i),
        const Rect.fromLTRB(-170, -210, 180, 30),
        (canvas) => _panneau(canvas, city.name),
      );
    }
  }

  /// Panneau d'entrée d'agglomération : blanc, bordé de rouge.
  static void _panneau(Canvas canvas, String name) {
    final text = TextPainter(
      text: TextSpan(
        text: name,
        style: TripsType.display(29, width: 88, height: 1.1),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final width = text.width + 44;
    const top = -184.0;
    final board = Rect.fromLTWH(-width / 2, top, width, 54);
    PaperPen(canvas)
      ..rect(
        const Rect.fromLTWH(-4, top + 42, 8, -top - 40),
        TripsColors.forest,
        lift: 2,
      )
      ..rect(board, TripsColors.tomato, radius: 6, lift: 5)
      ..rect(board.deflate(5), TripsColors.card, radius: 3, lift: .8);
    text
      ..paint(canvas, Offset(-text.width / 2, top + (54 - text.height) / 2))
      ..dispose();
  }

  // ---------------------------------------------------------------------------
  // Peinture
  // ---------------------------------------------------------------------------

  /// Prépare d'abord ce que le premier geste dévoile. Le reste du pays attend
  /// que le voyage commence : beaucoup de visiteurs ne vont pas jusque-là.
  void _preparer(double scale, {required bool parti}) {
    if ((_preparedFor - scale).abs() / scale >= .2) {
      _preparedFor = scale;
      _toutPrepare = false;
      _atelier.warmUp(
        (_) => scale,
        seulement: _dAbord,
        ensuite: _voiture.preparations(scale, passengers: 1),
      );
    }
    if (parti && !_toutPrepare) {
      _toutPrepare = true;
      _atelier.warmUp(
        (_) => scale,
        ensuite: _voiture.preparations(scale, passengers: 4),
        presse: true,
      );
    }
  }

  /// Ce qui se voit jusqu'à la première ville.
  static bool _dAbord(Object key) => switch (key) {
    'lune' || 'etoile' => false,
    ('ville', final int i, _) ||
    ('panneau' || 'voyageur', final int i) => i == 0,
    _ => true,
  };

  void peindre(
    Canvas canvas,
    Size size, {
    required double s,
    required double swing,
    required double speed,
    required double ratio,
    required double coupeY,
  }) {
    final cadre = CadreMonde(size);
    final k = cadre.k;
    final scale = k * ratio;
    _preparer(scale, parti: s > .05);
    final ground = cadre.sol;
    final night = Voyage.nuit(s);
    final light = 1 - .3 * night;
    final camera = Voyage.camera(s);
    final travelled = camera * cadre.distance;
    final rise = 1 - spring(interval(s, .72, 1.55));

    // Le tapis de coupe devient le ciel.
    paintMat(
      canvas,
      size,
      strength: 1 - interval(s, .95, 1.7),
      color: Color.lerp(TripsColors.sage, const Color(0xFF38452B), night)!,
    );
    // Tant que les ciseaux n'ont rien coupé, l'affiche cache tout le reste :
    // l'ouverture du site n'attend pas le dessin du soleil.
    if (Voyage.coupe(s) <= 0) return;

    void sprite(
      Object key,
      Offset at,
      double factor, {
      double turn = 0,
      double? lit,
    }) {
      canvas
        ..save()
        ..translate(at.dx, at.dy);
      if (turn != 0) canvas.rotate(turn);
      canvas.scale(k * factor);
      _atelier[key].paint(canvas, scale: scale * factor, light: lit ?? light);
      canvas.restore();
    }

    if (night > .02) _etoiles(canvas, size, s, swing, k, scale);

    // Le soleil attend derrière la feuille, puis traverse la journée.
    final leaving = smooth(interval(s, .95, 1.7));
    final day = interval(s, 1.7, 6);
    final sunset = Curves.easeInQuad.transform(interval(s, 4.9, 6.05));
    final sun = Offset.lerp(
      Offset(size.width * .5, coupeY),
      Offset(
        size.width * (.14 + .76 * day),
        size.height * (.25 - .08 * math.sin(math.pi * day)) +
            sunset * (ground - size.height * .02),
      ),
      leaving,
    )!;
    if (sunset < 1) {
      final big = size.shortestSide * .0023 / k;
      sprite(
        'soleil',
        sun,
        ui.lerpDouble(big, .62, leaving)!,
        turn: s * .55,
        lit: 1,
      );
    }
    // La lune descend des cintres, à l'opposé du couchant.
    final moon = spring(interval(s, 5.45, 6.35));
    if (moon > 0) {
      final drop =
          size.height * (cadre.etroit ? .5 : .3) * moon - 70 * k * (1 - moon);
      final angle = swing * .4;
      final x = size.width * (cadre.etroit ? .78 : .62);
      final at = Offset(x - math.sin(angle) * drop, drop);
      canvas.drawLine(
        Offset(x, 0),
        at,
        Paint()
          ..color = const Color(0x66F7F5EF)
          ..strokeWidth = 1,
      );
      sprite('lune', at, cadre.etroit ? .8 : 1.1, turn: angle, lit: 1);
    }

    // Les nuages pendent à des fils.
    final clouds = interval(s, 1, 1.8);
    if (clouds > 0) {
      for (var i = 0; i < 5; i++) {
        final depth = .1 + .05 * (i % 3);
        final lane = size.width + 360 * k;
        final x =
            (i * lane * .37 + lane * .1 - travelled * k * depth) % lane -
            180 * k;
        final y =
            size.height * (.15 + .075 * ((i * 3) % 4)) -
            (1 - spring(clouds)) * size.height * .5;
        final angle = swing * (.35 + .12 * (i % 3));
        canvas
          ..save()
          ..translate(x, 0)
          ..rotate(angle)
          ..drawLine(
            Offset.zero,
            Offset(0, y - 34 * k),
            Paint()
              ..color = const Color(0x551C2216)
              ..strokeWidth = 1,
          );
        canvas.restore();
        sprite(
          ('nuage', i % 3),
          Offset(x - math.sin(angle) * y, y),
          .62 + .16 * (i % 3),
          turn: angle,
        );
      }
    }

    if (rise < 1) {
      _bande(
        canvas,
        'loin',
        _periodeLoin,
        travelled * .16,
        ground + 8 * k + rise * size.height * .35,
        size.width,
        k * cadre.relief,
        scale * cadre.relief,
        light,
      );
      _bande(
        canvas,
        'pres',
        _periodePres,
        travelled * .42,
        ground + 8 * k + rise * size.height * .5,
        size.width,
        k * cadre.relief,
        scale * cadre.relief,
        light,
      );
      final down = rise * size.height * .6;
      canvas
        ..save()
        ..translate(0, down);
      _sol(canvas, size, cadre, travelled, light);
      for (var i = 0; i < Voyage.villes.length; i++) {
        _ville(canvas, size, cadre, i, s, camera, scale, light);
      }
      _voyageurs(canvas, cadre, s, sprite);
      _auto(canvas, size, cadre, s, travelled, speed, scale, light);
      canvas.restore();
      _bande(
        canvas,
        'avant',
        _periodeAvant,
        travelled * 1.45,
        size.height - 42 * k + rise * size.height * .7,
        size.width,
        k,
        scale,
        light,
      );
    }
  }

  void _etoiles(
    Canvas canvas,
    Size size,
    double s,
    double swing,
    double k,
    double scale,
  ) {
    const count = 17;
    final thread = Paint()
      ..color = const Color(0x40F7F5EF)
      ..strokeWidth = 1;
    for (var i = 0; i < count; i++) {
      final drop = spring(interval(s, 5 + .04 * ((i * 7) % count), 6.2));
      if (drop <= 0) continue;
      final x = size.width * ((i + .5) / count + .02 * paperNoise(6, i));
      final y = size.height * (.2 + .17 * paperNoise(2, i)) * drop;
      final angle = swing * (.8 + .5 * paperNoise(9, i));
      final star = Offset(x - math.sin(angle) * y, y * math.cos(angle));
      canvas
        ..drawLine(Offset(x, 0), star, thread)
        ..save()
        ..translate(star.dx, star.dy)
        ..rotate(angle + .5 * paperNoise(4, i))
        ..scale(k * (.62 + .3 * paperNoise(7, i).abs()));
      _atelier['etoile'].paint(canvas, scale: scale);
      canvas.restore();
    }
  }

  /// Un plan répété à l'infini.
  void _bande(
    Canvas canvas,
    Object key,
    double period,
    double shift,
    double y,
    double width,
    double k,
    double scale,
    double light,
  ) {
    final step = period * k;
    for (var x = -((shift * k) % step); x < width; x += step) {
      canvas
        ..save()
        ..translate(x, y)
        // Un demi-pixel de recouvrement évite un filet entre deux répétitions.
        ..scale(k * 1.0006, k);
      _atelier[key].paint(canvas, scale: scale, light: light);
      canvas.restore();
    }
  }

  void _sol(
    Canvas canvas,
    Size size,
    CadreMonde cadre,
    double travelled,
    double light,
  ) {
    Color lit(Color color) => Color.lerp(TripsColors.ink, color, light)!;
    final k = cadre.k;
    final ground = cadre.sol;
    canvas
      ..drawRect(
        Rect.fromLTRB(0, ground, size.width, size.height * 1.7),
        Paint()..color = lit(TripsColors.moss),
      )
      ..drawRect(
        Rect.fromLTRB(0, ground, size.width, ground + 2),
        Paint()..color = const Color(0x33F7F5EF),
      );
    final road = Rect.fromLTRB(0, ground + 22 * k, size.width, ground + 88 * k);
    canvas
      ..drawRect(
        road.shift(Offset(0, 4 * k)),
        Paint()
          ..color = const Color(0x4D1C2216)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 5 * k),
      )
      ..drawRect(road, Paint()..color = lit(TripsColors.forest));
    // La ligne médiane est le trait de coupe, jamais coupé.
    const dash = 46.0;
    const gap = 34.0;
    final paint = Paint()
      ..color = lit(TripsColors.paper)
      ..strokeWidth = 4.5 * k;
    final y = road.center.dy + 4 * k;
    for (
      var x = -((travelled * k) % ((dash + gap) * k));
      x < size.width;
      x += (dash + gap) * k
    ) {
      canvas.drawLine(Offset(x, y), Offset(x + dash * k, y), paint);
    }
  }

  void _ville(
    Canvas canvas,
    Size size,
    CadreMonde cadre,
    int i,
    double s,
    double camera,
    double scale,
    double light,
  ) {
    final from = Voyage.ville(i) - camera;
    if (from.abs() > 1.05) return;
    final x = cadre.villeX + from * cadre.distance * cadre.k;
    // Debout quand on approche, repliée une fois dépassée.
    final stand =
        (i == 0 ? interval(s, 1.15, 1.8) : interval(from, .74, .22)) *
        (1 - interval(from, -.42, -.86));
    if (stand <= 0) return;
    final f = cadre.ville;
    final layers = Voyage.villes[i].layers.length;
    canvas
      ..save()
      ..translate(x, cadre.sol + 4 * cadre.k)
      ..scale(cadre.k * f);
    for (var l = 0; l < layers; l++) {
      final part = l * .5 / layers;
      final t = spring(interval(stand, part, part + .5));
      popUp(
        canvas,
        t,
        () => _atelier[('ville', i, l)].paint(
          canvas,
          scale: scale * f,
          light: light * (.55 + .45 * t.clamp(0.0, 1.0)),
        ),
      );
    }
    final sign = spring(interval(stand, .45, 1));
    canvas.translate(-Voyage.villes[i].width / 2 - 34, 10);
    if (cadre.panneaux) {
      popUp(
        canvas,
        sign,
        () => _atelier[('panneau', i)].paint(
          canvas,
          scale: scale * f,
          light: .5 + .5 * light,
        ),
      );
    }
    canvas.restore();
  }

  /// À chaque ville, une personne attend puis monte. À la dernière, tout le
  /// monde descend.
  void _voyageurs(
    Canvas canvas,
    CadreMonde cadre,
    double s,
    void Function(Object key, Offset at, double factor, {double? lit}) sprite,
  ) {
    final k = cadre.k;
    final base = cadre.sol + 34 * k;
    for (var i = 0; i < 3; i++) {
      final stop = Voyage.arrivees[i];
      final near = interval(s, stop - .34, stop);
      final board = interval(s, stop + .2, stop + .42);
      if (near <= 0 || board >= 1) continue;
      // La personne arrive avec le paysage, puis saute dans la voiture.
      final x =
          cadre.autoX +
          (178 + (1 - near) * cadre.distance * .4 - 178 * board) *
              k *
              cadre.auto;
      final hop = math.sin(math.pi * board) * 46 * k;
      sprite(
        ('voyageur', i),
        Offset(x, base - hop),
        .78 * cadre.auto * (1 - .5 * board),
      );
    }
    final out = interval(s, Voyage.arrivees[3] + .4, Voyage.arrivees[3] + .75);
    if (out <= 0) return;
    final left = interval(s, 6.95, Voyage.duree);
    for (var i = 0; i < 3; i++) {
      final t = spring(interval(out, i * .16, .68 + i * .16));
      final hop = math.sin(math.pi * interval(out, i * .16, .68 + i * .16));
      sprite(
        ('voyageur', i),
        Offset(
          cadre.autoX + (185 + i * 84) * t * k * cadre.auto - left * 60 * k,
          base - hop * 40 * k,
        ),
        .78 * cadre.auto,
        lit: .92,
      );
    }
  }

  void _auto(
    Canvas canvas,
    Size size,
    CadreMonde cadre,
    double s,
    double travelled,
    double speed,
    double scale,
    double light,
  ) {
    final k = cadre.k;
    final f = cadre.auto;
    final enter = Curves.easeOutCubic.transform(interval(s, 1.15, 1.75));
    final exit = Curves.easeInCubic.transform(
      interval(s, 6.9, Voyage.duree + .3),
    );
    final x =
        ui.lerpDouble(-220 * k, cadre.autoX, enter)! +
        exit * (size.width * .95);
    final distance = travelled + (x - cadre.autoX) / k / f;
    // La caisse s'enfonce quand quelqu'un monte.
    var dip = 0.0;
    for (final stop in Voyage.arrivees) {
      dip += math.sin(math.pi * interval(s, stop + .4, stop + .56)) * 5;
    }
    final moving = speed.abs().clamp(0.0, 1.0);
    canvas
      ..save()
      ..translate(x, cadre.sol + 66 * k)
      ..scale(k * f);
    if (moving > .06 && (exit > 0 || enter < 1 || _roule(s))) {
      for (var i = 0; i < 3; i++) {
        final t = (distance / 90 + i / 3) % 1;
        canvas
          ..save()
          ..translate(-142 - 70 * t, -30 - 26 * t)
          ..scale(.35 + .7 * t);
        _atelier['fumee'].paint(
          canvas,
          scale: scale,
          opacity: (1 - t) * moving,
          light: light,
        );
        canvas.restore();
      }
    }
    if (light < .95) {
      canvas.drawPath(
        Path()..addPolygon(const [
          Offset(112, -52),
          Offset(430, -92),
          Offset(430, 14),
          Offset(112, -40),
        ], true),
        Paint()
          ..shader = LinearGradient(
            colors: [
              TripsColors.paper.withValues(alpha: (1 - light) * 1.1),
              TripsColors.paper.withValues(alpha: 0),
            ],
          ).createShader(const Rect.fromLTRB(112, -92, 430, 14)),
      );
    }
    _voiture.paint(
      canvas,
      scale: scale * f,
      roll: distance,
      bounce: dip + math.sin(distance / 27) * 1.3 * moving,
      pitch: -.012 * speed.clamp(-2.0, 2.0),
      passengers: Voyage.aBord(s),
    );
    canvas.restore();
  }

  static bool _roule(double s) {
    for (var i = 0; i < 3; i++) {
      if (s > Voyage.departs[i] && s < Voyage.arrivees[i + 1]) return true;
    }
    return false;
  }
}

/// Les mesures du décor pour une taille d'écran.
class CadreMonde {
  CadreMonde(this.size);

  final Size size;

  bool get etroit => size.width < 720;

  /// Sous cette largeur, l'étiquette de prix cacherait le panneau ; la frise
  /// du bas donne déjà le nom des villes.
  bool get panneaux => size.width >= 1000;

  /// Unité du décor : un écran fait 900 unités de haut.
  double get k => size.height / 900 * (etroit ? .95 : 1);
  double get sol => size.height * (etroit ? .755 : .765);
  double get autoX => size.width * (etroit ? .3 : .205);
  double get villeX => size.width * (etroit ? .54 : .65);
  double get auto => etroit ? .72 : 1.06;
  double get relief => etroit ? .8 : 1.15;

  double get ville => etroit
      ? (size.width / (k * 590)).clamp(.45, 1)
      : (size.width * .6 / (k * 700)).clamp(.7, 1.32);

  /// Distance entre deux villes, en unités.
  double get distance => math.max(size.width / k * 1.3, 1200);
}
