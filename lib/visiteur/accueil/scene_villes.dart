import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/recherche_en_attente.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/defilement.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/page.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/papier/villes.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/visiteur/accueil/partage.dart';
import 'package:trips/visiteur/accueil/recherche.dart';
import 'package:trips/visiteur/entete_visiteur.dart';

/// Les destinations, en boîtes de papier. Le défilement vertical fait glisser
/// l'étal de gauche à droite, et chaque ville se relève en arrivant.
class SceneVilles extends StatefulWidget {
  const SceneVilles({super.key});

  @override
  State<SceneVilles> createState() => _SceneVillesState();
}

class _SceneVillesState extends State<SceneVilles> {
  static final _cities = [
    (abidjan, 'La lagune, les tours du Plateau.'),
    (grandBassam, 'Les façades coloniales, la mer.'),
    (yamoussoukro, 'La basilique au milieu de la savane.'),
    (bouake, 'Le grand marché, au centre du pays.'),
    (korhogo, 'La mosquée de terre, le Nord.'),
    (man, 'La cascade, le pont de lianes.'),
    (sanPedro, 'Le port, les plages de l’Ouest.'),
    (daloa, 'Les plantations de cacao.'),
  ];

  final _atelier = SpriteAtelier();

  @override
  void initState() {
    super.initState();
    for (var i = 0; i < 2; i++) {
      _atelier.add(
        ('nuage', i),
        const Rect.fromLTRB(-90, -70, 100, 40),
        (canvas) => paintCloud(
          canvas,
          width: i == 0 ? 128 : 88,
          seed: i * 3 + 2,
          lift: 5,
        ),
      );
    }
    for (var i = 0; i < _cities.length; i++) {
      final city = _cities[i].$1;
      for (var l = 0; l < city.layers.length; l++) {
        _atelier.add(
          (i, l),
          Rect.fromLTRB(
            -city.width / 2 - 60,
            -city.height - 60,
            city.width / 2 + 60,
            40,
          ),
          (canvas) => city.layers[l](PaperPen(canvas)),
        );
      }
    }
  }

  @override
  void dispose() {
    _atelier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final layout = _Etal(size, EnteteVisiteur.heightOf(context));
    final travel = layout.travel(_cities.length);
    final ratio = spriteRatio(context);
    if (reduceMotion(context)) return _Fixe(atelier: _atelier, layout: layout);
    return PinnedScene(
      length: travel / size.height,
      minHeight: 540,
      builder: (context, progress) => CustomPaint(
        painter: PaperPainter((canvas, size) {
          paintTornSheet(
            canvas,
            size,
            TripsColors.sage,
            seed: 7,
            fibre: TripsColors.sageLight,
          );
          canvas
            ..save()
            ..clipRect(Offset.zero & size);
          _grid(canvas, size);
          canvas.restore();
        }, signature: size),
        child: ClipRect(
          child: AnimatedBuilder(
            animation: progress,
            builder: (context, child) {
              final moved = (progress.value * size.height).clamp(0.0, travel);
              return Transform.translate(
                offset: Offset(-moved, 0),
                child: child,
              );
            },
            child: OverflowBox(
              alignment: Alignment.topLeft,
              maxWidth: double.infinity,
              child: SizedBox(
                height: size.height,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: layout.margin),
                    Padding(
                      padding: EdgeInsets.only(top: layout.top),
                      child: SizedBox(
                        width: layout.intro,
                        height: layout.height,
                        child: _Titre(compact: layout.compact),
                      ),
                    ),
                    for (var i = 0; i < _cities.length; i++)
                      Padding(
                        padding: EdgeInsets.only(
                          top: layout.top + (i.isEven ? 0 : layout.drop),
                          left: layout.gap,
                        ),
                        child: _Boite(
                          index: i,
                          city: _cities[i].$1,
                          text: _cities[i].$2,
                          atelier: _atelier,
                          layout: layout,
                          ratio: ratio,
                          progress: progress,
                        ),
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

  static void _grid(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = TripsColors.card.withValues(alpha: .16)
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 32) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), pen);
    }
    for (var y = 16.0; y < size.height; y += 32) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), pen);
    }
  }
}

/// Mesures de l'étal.
class _Etal {
  _Etal(this.size, this.header);

  final Size size;
  final double header;

  bool get compact => size.width < 720;
  double get margin => compact ? 22 : size.width * .065;
  double get gap => compact ? 20 : 40;
  double get drop => compact ? 0 : 34;
  double get intro => compact ? size.width * .78 : size.width * .36;
  double get height => math.min(
    size.height - header - (compact ? 74 : 112) - drop,
    compact ? width * 1.52 : 620,
  );
  double get top => header + (size.height - header - height - drop) / 2;
  double get width => compact
      ? math.min(size.width * .8, 330)
      : math.min((size.height - header - 112 - drop) * .78, 460);

  double travel(int count) =>
      margin * 2 + intro + count * (width + gap) - size.width;

  /// Position à l'écran du centre de la boîte [index].
  double centre(int index, double moved) =>
      margin + intro + gap + index * (width + gap) + width / 2 - moved;
}

class _Titre extends StatelessWidget {
  const _Titre({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'On va où ?',
          style: TripsType.display(
            compact ? 62 : (width * .092).clamp(70, 150),
            height: .9,
          ),
        ),
        const SizedBox(height: 20),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Text(
            'Huit villes pour commencer. Touchez une boîte pour chercher un '
            'trajet vers elle.',
            style: TextStyle(
              color: TripsColors.ink,
              fontSize: compact ? 17 : 20,
              height: 1.45,
            ),
          ),
        ),
      ],
    );
  }
}

/// Une boîte : un cadre de papier percé d'une fenêtre, et la ville dedans, en
/// plusieurs plans.
class _Boite extends StatefulWidget {
  const _Boite({
    required this.index,
    required this.city,
    required this.text,
    required this.atelier,
    required this.layout,
    required this.ratio,
    required this.progress,
  });

  final int index;
  final PaperCity city;
  final String text;
  final SpriteAtelier atelier;
  final _Etal layout;
  final double ratio;
  final SceneProgress? progress;

  @override
  State<_Boite> createState() => _BoiteState();
}

class _BoiteState extends State<_Boite> {
  bool _hovered = false;

  void _open() => lancerRecherche(
    context,
    RechercheEnAttente(
      depart: widget.city.name == 'Abidjan' ? '' : 'Abidjan',
      arrivee: widget.city.name,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final layout = widget.layout;
    final name = widget.city.name;
    return Semantics(
      button: true,
      label: 'Chercher un trajet vers $name',
      excludeSemantics: true,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (value) => setState(() => _hovered = value),
        onShowFocusHighlight: (value) => setState(() => _hovered = value),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _open();
              return null;
            },
          ),
        },
        child: GestureDetector(
          onTap: _open,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: _hovered ? 1 : 0),
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeOutBack,
            builder: (context, hover, child) => Transform.translate(
              offset: Offset(0, -10 * hover),
              child: Transform.rotate(
                angle: (widget.index.isEven ? -.012 : .014) * (1 - hover),
                child: SizedBox(
                  width: layout.width,
                  height: layout.height,
                  child: CustomPaint(
                    painter: PaperPainter(
                      repaint: widget.progress,
                      (canvas, size) => _paint(canvas, size, hover),
                    ),
                    child: child,
                  ),
                ),
              ),
            ),
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              name,
                              style: TripsType.display(
                                layout.compact ? 34 : 42,
                                height: 1,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Icon(
                          Icons.arrow_forward_rounded,
                          color: TripsColors.tomato,
                          size: 30,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.text,
                      maxLines: 2,
                      style: const TextStyle(
                        color: TripsColors.inkSoft,
                        fontSize: 15.5,
                        height: 1.35,
                      ),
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

  static const _skies = [
    TripsColors.sageMist,
    TripsColors.tomatoSoft,
    TripsColors.kraftSoft,
    TripsColors.sageLight,
  ];

  void _paint(Canvas canvas, Size size, double hover) {
    final layout = widget.layout;
    final progress = widget.progress;
    final screen = layout.size;
    final moved = progress == null
        ? 0.0
        : (progress.value * screen.height)
              .clamp(0.0, math.max(0.0, layout.travel(8)))
              .toDouble();
    final centre = progress == null
        ? screen.width / 2
        : layout.centre(widget.index, moved);
    // Hors de l'écran, rien à peindre.
    if (centre < -size.width || centre > screen.width + size.width) return;
    // De -1 (à gauche) à 1 (à droite).
    final side = ((centre - screen.width / 2) / screen.width * 2).clamp(
      -1.2,
      1.2,
    );
    final window = Rect.fromLTRB(18, 18, size.width - 18, size.height - 112);
    final opening = cutPaperPath(
      window,
      borderRadius: BorderRadius.circular(5),
      seed: widget.index + 4,
      wobble: 2,
    );
    final rise = interval(side, 1.12, .42);
    canvas
      ..save()
      ..clipPath(opening);
    final sky = _skies[widget.index % _skies.length];
    canvas.drawRect(window, Paint()..color = sky);
    PaperGrain.paint(canvas, Path()..addRect(window));
    final ground = window.bottom - window.height * .12;
    final unit = window.width / (widget.city.width * .98);
    // Le soleil glisse derrière les plans.
    canvas
      ..save()
      ..translate(
        window.center.dx + window.width * (.26 - .3 * side),
        window.top + window.height * .25,
      )
      ..scale(window.width / 420);
    PaperPen(canvas).circle(
      Offset.zero,
      46,
      widget.index % 4 == 1 ? TripsColors.card : TripsColors.tomato,
      lift: 6,
    );
    canvas.restore();
    // Deux nuages pendus à leur fil, chacun à sa profondeur.
    final thread = Paint()
      ..color = TripsColors.ink.withValues(alpha: .28)
      ..strokeWidth = 1;
    for (var i = 0; i < 2; i++) {
      final seed = widget.index * 2 + i;
      final at = Offset(
        window.left +
            window.width * (.2 + .46 * i + .1 * paperNoise(13, seed)) +
            side * (i == 0 ? -34 : 26),
        window.top + window.height * (.2 + .17 * i + .05 * paperNoise(5, seed)),
      );
      final k = window.width / 420;
      canvas.drawLine(
        Offset(at.dx, window.top),
        at.translate(0, -22 * k),
        thread,
      );
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..scale(k);
      widget.atelier[('nuage', i)].paint(canvas, scale: k * widget.ratio);
      canvas.restore();
    }
    canvas.drawRect(
      Rect.fromLTRB(window.left, ground, window.right, window.bottom),
      Paint()..color = TripsColors.sageMid,
    );
    final layers = widget.city.layers.length;
    for (var l = 0; l < layers; l++) {
      // Plus un plan est proche, plus il bouge.
      final depth = (l + 1) / layers;
      final shift = side * (14 + 34 * depth) + hover * (depth - .5) * 9;
      final t = spring(
        interval(rise, l * .42 / layers, .58 + l * .42 / layers),
      );
      canvas
        ..save()
        ..translate(window.center.dx + shift, ground + 2 + 6 * depth)
        ..scale(unit * (1 + .05 * depth + .035 * hover * depth));
      popUp(
        canvas,
        t,
        () => widget.atelier[(widget.index, l)].paint(
          canvas,
          scale: unit * widget.ratio,
          light: .6 + .4 * t.clamp(0.0, 1.0),
        ),
      );
      canvas.restore();
    }
    paintInnerShadow(canvas, opening, window, depth: 2.6);
    canvas.restore();

    // Le cadre, percé.
    // Pair-impair plutôt que Path.combine : sur le web, celui-ci rebouche les
    // trous intérieurs.
    final frame = Path()
      ..fillType = PathFillType.evenOdd
      ..addPath(
        cutPaperPath(
          Offset.zero & size,
          borderRadius: BorderRadius.circular(7),
          seed: widget.index + 1,
          wobble: 2.2,
        ),
        Offset.zero,
      )
      ..addPath(opening, Offset.zero);
    paintPaper(canvas, frame, TripsColors.card, lift: 5 + 6 * hover);
  }
}

/// La même liste, à plat, pour qui a réduit les animations.
class _Fixe extends StatelessWidget {
  const _Fixe({required this.atelier, required this.layout});

  final SpriteAtelier atelier;
  final _Etal layout;

  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
    child: TornSection(
      color: TripsColors.sage,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: pageMargin(context),
          vertical: 80,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Titre(compact: layout.compact),
            const SizedBox(height: 40),
            Wrap(
              spacing: 28,
              runSpacing: 28,
              children: [
                for (var i = 0; i < _SceneVillesState._cities.length; i++)
                  _Boite(
                    index: i,
                    city: _SceneVillesState._cities[i].$1,
                    text: _SceneVillesState._cities[i].$2,
                    atelier: atelier,
                    layout: layout,
                    ratio: spriteRatio(context),
                    progress: null,
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
