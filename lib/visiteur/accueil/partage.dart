import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/defilement.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/page.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/visiteur/accueil/scene_voyage.dart';
import 'package:trips/widgets/trips_motion.dart';

/// Peint une feuille pleine largeur dont le bord haut est déchiré. Le bord
/// dépasse au-dessus du cadre : il mord sur la section précédente.
void paintTornSheet(
  Canvas canvas,
  Size size,
  Color color, {
  int seed = 1,
  Color fibre = TripsColors.card,
}) {
  Path under(List<Offset> points) => Path()
    ..addPolygon([
      ...points,
      Offset(size.width + 20, size.height + 4),
      Offset(-20, size.height + 4),
    ], true);
  paintPaper(
    canvas,
    under(tornEdge(width: size.width, y: -18, seed: seed)),
    fibre,
    shadows: const [
      BoxShadow(
        color: Color(0x381C2216),
        blurRadius: 18,
        offset: Offset(0, -6),
      ),
    ],
  );
  paintPaper(
    canvas,
    under(tornEdge(width: size.width, y: -7, seed: seed + 5, amplitude: 5)),
    color,
    shadows: const [],
  );
}

/// Section ordinaire posée sur la précédente, au bord déchiré.
class TornSection extends StatelessWidget {
  const TornSection({
    super.key,
    required this.child,
    this.color = TripsColors.paper,
    this.seed = 1,
  });

  final Widget child;
  final Color color;
  final int seed;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: PaperPainter(
      (canvas, size) => paintTornSheet(canvas, size, color, seed: seed),
      signature: (color, seed, MediaQuery.sizeOf(context).width),
    ),
    child: child,
  );
}

/// Le coût de la route, découpé en parts. Le visiteur choisit le montant et le
/// nombre de personnes ; les ciseaux refont le découpage.
class SectionPartage extends StatefulWidget {
  const SectionPartage({super.key});

  @override
  State<SectionPartage> createState() => _SectionPartageState();
}

class _SectionPartageState extends State<SectionPartage>
    with SingleTickerProviderStateMixin {
  late final _cut = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
    value: 1,
  );
  double _total = 20000;
  int _people = 4;
  int _before = 4;

  @override
  void dispose() {
    _cut.dispose();
    super.dispose();
  }

  void _setPeople(int value) {
    if (value == _people) return;
    setState(() {
      _before = _people;
      _people = value;
    });
    if (reduceMotion(context)) {
      _cut.value = 1;
    } else {
      _cut.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 900;
    final share = (_total / _people / 50).round() * 50;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Plus on est,\nmoins c’est cher.',
          style: TripsType.display((width * .058).clamp(40, 82), height: .95),
        ),
        const SizedBox(height: 18),
        const Text(
          'Essayez avec votre route : le carburant et le péage se partagent '
          'entre toutes les personnes à bord.',
          style: TextStyle(
            color: TripsColors.inkSoft,
            fontSize: 17.5,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 26),
        Text(
          'Coût de la route : ${PartDeChacun.montant(_total.round())} FCFA',
          style: const TextStyle(
            color: TripsColors.ink,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        Slider(
          value: _total,
          min: 5000,
          max: 60000,
          divisions: 55,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
          label: '${PartDeChacun.montant(_total.round())} FCFA',
          semanticFormatterCallback: (value) => '${value.round()} francs CFA',
          onChanged: (value) => setState(() => _total = value),
        ),
        const SizedBox(height: 12),
        const Text(
          'Personnes à bord',
          style: TextStyle(
            color: TripsColors.ink,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (var i = 2; i <= 5; i++)
              Semantics(
                selected: i == _people,
                child: PaperButton(
                  label: '$i',
                  tone: i == _people ? PaperTone.tomato : PaperTone.sage,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 14,
                  ),
                  onPressed: () => _setPeople(i),
                ),
              ),
          ],
        ),
      ],
    );
    final strip = Semantics(
      label:
          'À $_people, chacun paie ${PartDeChacun.montant(share)} francs CFA',
      excludeSemantics: true,
      child: SizedBox(
        height: compact ? 300 : 430,
        child: CustomPaint(
          painter: PaperPainter(
            repaint: _cut,
            (canvas, size) => _paintStrip(
              canvas,
              size,
              t: _cut.value,
              before: _before,
              after: _people,
              share: share,
            ),
          ),
        ),
      ),
    );
    return TornSection(
      seed: 3,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          pageMargin(context),
          compact ? 64 : 110,
          pageMargin(context),
          compact ? 70 : 130,
        ),
        child: compact
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  RevealOnScroll(child: text),
                  const SizedBox(height: 30),
                  RevealOnScroll(child: strip),
                ],
              )
            : Row(
                children: [
                  Expanded(flex: 9, child: RevealOnScroll(child: text)),
                  const SizedBox(width: 60),
                  Expanded(
                    flex: 11,
                    child: RevealOnScroll(
                      delay: const Duration(milliseconds: 140),
                      child: strip,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  static const _clothes = [
    TripsColors.tomato,
    TripsColors.sage,
    TripsColors.kraft,
    TripsColors.moss,
    TripsColors.tomatoSoft,
  ];

  void _paintStrip(
    Canvas canvas,
    Size size, {
    required double t,
    required int before,
    required int after,
    required int share,
  }) {
    // D'abord on recolle, puis on coupe, puis on écarte.
    final joined = 1 - smooth(interval(t, 0, .22));
    final cutting = interval(t, .24, .76);
    final apart = spring(interval(t, .74, 1));
    final showAfter = t > .22;
    final count = showAfter ? after : before;
    final gap =
        (showAfter ? apart : joined) * math.min(20.0, size.width * .035);
    final height = size.height * .46;
    final top = size.height * .46;
    final width = (size.width - 12 - gap * (count - 1)) / count;

    for (var i = 0; i < count; i++) {
      final x = 6 + i * (width + gap);
      final angle =
          (showAfter ? apart : joined) * .035 * paperNoise(after * 3, i);
      final rect = Rect.fromLTWH(0, 0, width, height);
      canvas
        ..save()
        ..translate(x + width / 2, top + height / 2)
        ..rotate(angle)
        ..translate(-width / 2, -height / 2);
      final first = i == 0;
      final last = i == count - 1;
      paintPaper(
        canvas,
        cutPaperPath(
          rect,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(first ? 8 : 1),
            bottomLeft: Radius.circular(first ? 8 : 1),
            topRight: Radius.circular(last ? 8 : 1),
            bottomRight: Radius.circular(last ? 8 : 1),
          ),
          seed: i + 2,
        ),
        TripsColors.sage,
        lift: 5,
      );
      // Le filet d'un billet.
      canvas.drawPath(
        cutPaperPath(
          rect.deflate(9),
          borderRadius: BorderRadius.circular(3),
          seed: i + 9,
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = TripsColors.moss.withValues(alpha: .55),
      );
      final shown = showAfter ? interval(t, .8, .96) : joined;
      if (shown > 0) {
        _text(
          canvas,
          PartDeChacun.montant(share),
          Offset(width / 2, height * .42),
          width - 30,
          math.min(56, width * .3),
          opacity: shown,
        );
        _text(
          canvas,
          'FCFA',
          Offset(width / 2, height * .42 + math.min(44, width * .24)),
          width - 30,
          math.min(19, width * .13),
          opacity: shown,
        );
      }
      canvas.restore();

      // Une personne par part.
      final up = showAfter
          ? spring(interval(t, .74 + .03 * i, .94 + .03 * i))
          : joined;
      if (up > .02) {
        final scale = math.min(size.height / 330, width / 92);
        canvas
          ..save()
          ..translate(x + width / 2, top + 6)
          ..scale(scale, scale * up);
        paintPerson(
          canvas,
          style: i % 4,
          clothes: _clothes[i % _clothes.length],
          accent: i.isEven ? TripsColors.paper : TripsColors.tomato,
        );
        canvas.restore();
      }
    }

    if (cutting > 0 && cutting < 1 && after > 1) {
      final cuts = after - 1;
      final at = cutting * cuts;
      final index = math.min(cuts - 1, at.floor());
      final local = at - index;
      final whole = (size.width - 12) / after;
      for (var i = 0; i < cuts; i++) {
        final x = 6 + whole * (i + 1);
        final done = i < index ? 1.0 : (i == index ? local : 0.0);
        paintCutLine(canvas, [
          Offset(x, ui.lerpDouble(top, top + height, done)!),
          Offset(x, top + height),
        ], opacity: .8);
        if (done > 0) {
          canvas.drawLine(
            Offset(x, top),
            Offset(x, top + height * done),
            Paint()
              ..color = TripsColors.paper
              ..strokeWidth = 3,
          );
        }
      }
      paintTravelling(
        canvas,
        Offset(6 + whole * (index + 1), top - 60 + (height + 90) * local),
        local,
      );
    }
  }

  static void paintTravelling(Canvas canvas, Offset at, double t) {
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(math.pi / 2)
      ..scale(.62);
    paintScissors(canvas, open: .15 + .75 * snip(t * 330, bite: 110), lift: 10);
    canvas.restore();
  }

  static void _text(
    Canvas canvas,
    String text,
    Offset center,
    double maxWidth,
    double size, {
    required double opacity,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TripsType.display(
          size,
          color: TripsColors.ink.withValues(alpha: opacity),
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final fit = math.min(1.0, maxWidth / painter.width);
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..scale(fit);
    painter
      ..paint(canvas, Offset(-painter.width / 2, -painter.height / 2))
      ..dispose();
    canvas.restore();
  }
}
