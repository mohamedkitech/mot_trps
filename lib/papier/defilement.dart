import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';

/// Le moteur de défilement du site :
/// - [SmoothScrollController] amortit les crans de la molette ;
/// - [PinnedScene] épingle une scène à l'écran et lui donne l'avancée du
///   défilement, en nombre d'écrans ;
/// - [PaperSprite] peint une pièce une seule fois, puis la recopie ;
/// - [CutScrollbar] remplace la barre de défilement par des ciseaux.

// -----------------------------------------------------------------------------
// Molette
// -----------------------------------------------------------------------------

class SmoothScrollController extends ScrollController {
  SmoothScrollController({super.initialScrollOffset, super.keepScrollOffset});

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _SmoothScrollPosition(
    physics: physics,
    context: context,
    initialPixels: initialScrollOffset,
    keepScrollOffset: keepScrollOffset,
    oldPosition: oldPosition,
  );
}

class _SmoothScrollPosition extends ScrollPositionWithSingleContext {
  _SmoothScrollPosition({
    required super.physics,
    required super.context,
    super.initialPixels,
    super.keepScrollOffset,
    super.oldPosition,
  });

  /// En dessous, c'est un pavé tactile : ses petits pas sont déjà continus.
  static const _notch = 50.0;

  @override
  void pointerScroll(double delta) {
    final current = activity;
    final gliding = current is _GlideActivity;
    if (delta == 0 || (delta.abs() < _notch && !gliding)) {
      super.pointerScroll(delta);
      return;
    }
    final target = ((gliding ? current.target : pixels) + delta).clamp(
      minScrollExtent,
      maxScrollExtent,
    );
    if (target == pixels) return;
    updateUserScrollDirection(
      delta < 0 ? ScrollDirection.forward : ScrollDirection.reverse,
    );
    if (gliding) {
      current.target = target;
    } else {
      beginActivity(_GlideActivity(this, this, target, context.vsync));
    }
  }
}

/// Rejoint la cible en ralentissant ; la cible peut reculer en cours de route.
class _GlideActivity extends ScrollActivity {
  _GlideActivity(
    super.delegate,
    this._position,
    this.target,
    TickerProvider vsync,
  ) {
    _ticker = vsync.createTicker(_tick)..start();
  }

  static const _tau = .105;

  final ScrollPosition _position;
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double target;

  void _tick(Duration elapsed) {
    final dt = math.min(.05, (elapsed - _last).inMicroseconds / 1e6);
    _last = elapsed;
    final next = target + (_position.pixels - target) * math.exp(-dt / _tau);
    if ((target - next).abs() < .4) {
      delegate
        ..setPixels(target)
        ..goIdle();
    } else if (delegate.setPixels(next).abs() > precisionErrorTolerance) {
      delegate.goIdle();
    }
  }

  @override
  bool get shouldIgnorePointer => false;

  @override
  bool get isScrolling => true;

  @override
  double get velocity => (target - _position.pixels) / _tau;

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}

// -----------------------------------------------------------------------------
// Scène épinglée
// -----------------------------------------------------------------------------

/// L'avancée d'une scène. [value] compte les écrans défilés depuis que la
/// scène occupe tout l'écran : de -1 à 0 elle arrive, puis elle est épinglée,
/// et la suivante la recouvre pendant le dernier écran.
class SceneProgress extends ValueNotifier<double> {
  SceneProgress(super.value);

  /// Vitesse lissée, en écrans par seconde.
  double speed = 0;

  /// Angle d'un objet suspendu que le défilement balance, en radians.
  double swing = 0;
  double _swingSpeed = 0;

  void Function(double screens)? _seek;

  /// Fait défiler la page jusqu'à ce moment de la scène.
  void seek(double screens) => _seek?.call(screens);

  /// Avance les ressorts. Retourne faux quand tout est au repos.
  bool _advance(double target, double dt) {
    final before = value;
    final next = target + (before - target) * math.exp(-dt / .085);
    final instant = dt > 0 ? (next - before) / dt : 0.0;
    speed += (instant - speed) * (1 - math.exp(-dt / .06));
    // Un pendule amorti, poussé par la vitesse du défilement.
    final push = -speed.clamp(-3.0, 3.0) * 1.15;
    _swingSpeed += (-46 * swing - 5.2 * _swingSpeed + push * 4.4) * dt;
    swing = (swing + _swingSpeed * dt).clamp(-.34, .34);
    final resting =
        (target - next).abs() < .0004 &&
        speed.abs() < .002 &&
        swing.abs() < .0006 &&
        _swingSpeed.abs() < .004;
    if (resting) {
      speed = 0;
      swing = 0;
      _swingSpeed = 0;
    }
    final settled = resting ? target : next;
    if (settled == value) {
      notifyListeners();
    } else {
      value = settled;
    }
    return !resting;
  }
}

/// Garde [builder] plein écran pendant que l'on défile de [length] écrans.
/// La section suivante vient ensuite la recouvrir, comme une feuille posée
/// par-dessus : la vue doit donc peindre la dernière section au-dessus
/// (`paintOrder: SliverPaintOrder.lastIsTop`).
class PinnedScene extends StatefulWidget {
  const PinnedScene({
    super.key,
    required this.length,
    required this.builder,
    this.still = 0,
    this.minHeight = 0,
  });

  final double length;

  /// Image fixe montrée quand l'utilisateur a réduit les animations.
  final double still;

  /// Sous cette hauteur d'écran, la scène garde cette taille et défile.
  final double minHeight;
  final Widget Function(BuildContext context, SceneProgress progress) builder;

  @override
  State<PinnedScene> createState() => _PinnedSceneState();
}

class _PinnedSceneState extends State<PinnedScene>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  late final _progress = SceneProgress(-1).._seek = _seek;
  ScrollPosition? _position;
  Duration _last = Duration.zero;
  double _start = 0;
  double _screen = 1;
  double _target = -1;
  bool _reduced = false;
  bool _ready = false;
  bool _premiere = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = reduceMotion(context);
    final position = Scrollable.of(context).position;
    if (position != _position) {
      _position?.removeListener(_onScroll);
      _position = position..addListener(_onScroll);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _onScroll());
  }

  @override
  void dispose() {
    _position?.removeListener(_onScroll);
    _ticker.dispose();
    _progress.dispose();
    super.dispose();
  }

  void _seek(double screens) {
    final position = _position;
    if (position == null || _reduced) return;
    final target = (_start + screens * _screen).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    final distance = (target - position.pixels).abs() / _screen;
    unawaited(
      position.animateTo(
        target,
        duration: Duration(milliseconds: (500 + 620 * distance).round()),
        curve: Curves.easeInOutCubic,
      ),
    );
  }

  void _onLayout(double start, double screen) {
    if (start == _start && screen == _screen && _ready) return;
    _start = start;
    _screen = screen;
    _ready = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _onScroll());
  }

  void _onScroll() {
    final position = _position;
    if (!mounted || !_ready || position == null || !position.hasPixels) return;
    if (_reduced) {
      _progress.value = widget.still;
      return;
    }
    final premiere = _premiere;
    _premiere = false;
    final raw = (position.pixels - _start) / _screen;
    final target = raw.clamp(-1.0, widget.length + 1);
    final outside = raw <= -1 || raw >= widget.length + 1;
    if (target == _target && !_ticker.isActive) return;
    _target = target;
    if (outside) {
      // Hors de l'écran : inutile d'animer.
      _ticker.stop();
      _progress
        ..speed = 0
        ..swing = 0
        ..value = target;
      return;
    }
    if (!_ticker.isActive) {
      _last = Duration.zero;
      // À l'ouverture de la page, ou en entrant dans l'écran, on part de la
      // bonne position.
      if (premiere || (_progress.value - target).abs() > 1.2) {
        _progress.value = target;
      }
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final dt = math.min(.04, (elapsed - _last).inMicroseconds / 1e6);
    _last = elapsed;
    if (dt <= 0) return;
    if (!_progress._advance(_target, dt)) _ticker.stop();
  }

  @override
  Widget build(BuildContext context) => _PinnedSliver(
    length: _reduced ? 0 : widget.length,
    minHeight: widget.minHeight,
    onLayout: _onLayout,
    child: RepaintBoundary(child: widget.builder(context, _progress)),
  );
}

class _PinnedSliver extends SingleChildRenderObjectWidget {
  const _PinnedSliver({
    required this.length,
    required this.minHeight,
    required this.onLayout,
    required super.child,
  });

  final double length;
  final double minHeight;
  final void Function(double start, double screen) onLayout;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderPinnedSliver(length, minHeight, onLayout);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderPinnedSliver renderObject,
  ) => renderObject
    ..length = length
    ..minHeight = minHeight
    ..onLayout = onLayout;
}

class _RenderPinnedSliver extends RenderSliverSingleBoxAdapter {
  _RenderPinnedSliver(this._length, this._minHeight, this.onLayout);

  void Function(double start, double screen) onLayout;

  double _length;
  set length(double value) {
    if (value == _length) return;
    _length = value;
    markNeedsLayout();
  }

  double _minHeight;
  set minHeight(double value) {
    if (value == _minHeight) return;
    _minHeight = value;
    markNeedsLayout();
  }

  double _childTop = 0;

  @override
  void performLayout() {
    final screen = constraints.viewportMainAxisExtent;
    final height = math.max(screen, _minHeight);
    final travel = screen * _length;
    child!.layout(
      constraints.asBoxConstraints(minExtent: height, maxExtent: height),
      parentUsesSize: true,
    );
    onLayout(constraints.precedingScrollExtent, screen);
    final extent = travel + height;
    final painted = calculatePaintOffset(constraints, from: 0, to: extent);
    // Une scène plus haute que l'écran glisse d'abord jusqu'à son bas.
    _childTop = -math.min(
      math.max(0.0, constraints.scrollOffset - travel),
      height - screen,
    );
    geometry = SliverGeometry(
      scrollExtent: extent,
      paintExtent: painted,
      maxPaintExtent: extent,
      cacheExtent: calculateCacheOffset(constraints, from: 0, to: extent),
      hasVisualOverflow: true,
    );
    (child!.parentData! as SliverPhysicalParentData).paintOffset = Offset(
      0,
      _childTop,
    );
  }

  @override
  double childMainAxisPosition(RenderBox child) => _childTop;
}

// -----------------------------------------------------------------------------
// Pièces « cuites »
// -----------------------------------------------------------------------------

/// Une pièce dessinée une seule fois dans une image, puis recopiée à chaque
/// rafraîchissement. Sans cela, chaque ombre floue serait recalculée soixante
/// fois par seconde.
class PaperSprite {
  PaperSprite(this.bounds, this.draw);

  /// Cadre de la pièce, ombres comprises, dans ses propres unités.
  final Rect bounds;
  final void Function(Canvas canvas) draw;

  ui.Image? _image;
  double _scale = 0;

  bool isBaked(double scale) =>
      _image != null && (_scale - scale).abs() / scale < .2;

  void bake(double scale) {
    if (isBaked(scale)) return;
    _image?.dispose();
    // Une texture trop grande coûterait plus cher que ce qu'elle épargne.
    final limit = 2048 / math.max(bounds.width, bounds.height);
    _scale = scale;
    final applied = math.min(scale, limit);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(applied)
      ..translate(-bounds.left, -bounds.top);
    draw(canvas);
    final picture = recorder.endRecording();
    _image = picture.toImageSync(
      math.max(1, (bounds.width * applied).ceil()),
      math.max(1, (bounds.height * applied).ceil()),
    );
    picture.dispose();
  }

  /// Recopie la pièce à l'origine de [canvas]. [light] l'assombrit (moins
  /// de 1), pour une feuille qui se détourne de la lumière.
  void paint(
    Canvas canvas, {
    required double scale,
    double opacity = 1,
    double light = 1,
  }) {
    if (opacity <= 0) return;
    bake(scale);
    final image = _image!;
    final paint = Paint()..filterQuality = FilterQuality.medium;
    if (opacity < 1) paint.color = Color.fromRGBO(0, 0, 0, opacity);
    if (light < .995) {
      // L'ombre tire vers la sauge : un gris neutre salirait le papier.
      final level = light.clamp(0.0, 1.0) * 255;
      paint.colorFilter = ColorFilter.mode(
        Color.fromARGB(
          255,
          (level * (.93 + .07 * light)).round(),
          level.round(),
          (level * (.84 + .16 * light)).round(),
        ),
        BlendMode.modulate,
      );
    }
    canvas.drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      bounds,
      paint,
    );
  }

  void dispose() {
    _image?.dispose();
    _image = null;
  }
}

/// Les pièces d'une scène. Elles sont préparées une à une, quand la page est
/// au repos, pour qu'elle réponde dès son ouverture. Une pièce demandée avant
/// son tour est préparée au moment de la peindre.
class SpriteAtelier {
  final _sprites = <Object, PaperSprite>{};
  Timer? _suivante;

  /// Laisse le temps à l'ouverture de la page de se jouer.
  static const _attente = Duration(milliseconds: 1800);

  /// Entre deux pièces, la page peut répondre à un geste.
  static const _respiration = Duration(milliseconds: 60);

  PaperSprite add(Object key, Rect bounds, void Function(Canvas canvas) draw) =>
      _sprites[key] = PaperSprite(bounds, draw);

  PaperSprite operator [](Object key) => _sprites[key]!;

  /// Prépare petit à petit les pièces retenues par [seulement], puis
  /// [ensuite]. Aucune image de la page n'est redessinée pour cela.
  ///
  /// [presse] : on en a besoin bientôt, on n'attend pas que la page soit au
  /// repos.
  void warmUp(
    double Function(Object key) scaleOf, {
    bool Function(Object key)? seulement,
    Iterable<VoidCallback> ensuite = const [],
    bool presse = false,
  }) {
    final pending = [
      for (final MapEntry(:key, :value) in _sprites.entries)
        if (seulement?.call(key) ?? true) () => value.bake(scaleOf(key)),
      ...ensuite,
    ];
    var index = 0;
    void next() {
      // Une animation est en cours : on ne la fait pas saccader.
      if (presse || SchedulerBinding.instance.transientCallbackCount == 0) {
        pending[index++]();
      }
      if (index < pending.length) _suivante = Timer(_respiration, next);
    }

    _suivante?.cancel();
    if (pending.isNotEmpty) {
      _suivante = Timer(presse ? _respiration : _attente, next);
    }
  }

  void dispose() {
    _suivante?.cancel();
    for (final sprite in _sprites.values) {
      sprite.dispose();
    }
  }
}

/// La voiture prête à rouler : la caisse et les roues sont cuites à part, pour
/// que seules les roues tournent.
class CarSprites {
  CarSprites({this.luggage = true});

  /// Les valises sur le toit.
  final bool luggage;
  final _bodies = <int, PaperSprite>{};
  final _wheel = PaperSprite(
    const Rect.fromLTWH(-28, -28, 60, 60),
    (canvas) => paintWheel(canvas, Offset.zero, 22, 0),
  );

  PaperSprite _body(int passengers) => _bodies[passengers] ??= PaperSprite(
    const Rect.fromLTWH(-140, -156, 290, 176),
    (canvas) => paintCar(
      canvas,
      passengers: passengers,
      luggage: luggage,
      wheels: false,
    ),
  );

  /// Ce qu'il faut préparer d'avance, à confier à un [SpriteAtelier].
  Iterable<VoidCallback> preparations(double scale, {int passengers = 3}) => [
    () => _wheel.bake(scale),
    for (var i = 1; i <= passengers; i++) () => _body(i).bake(scale),
  ];

  void paint(
    Canvas canvas, {
    required double scale,
    double roll = 0,
    double bounce = 0,
    double pitch = 0,
    int passengers = 3,
  }) {
    canvas
      ..save()
      ..translate(0, bounce)
      ..translate(0, -22)
      ..rotate(pitch)
      ..translate(0, 22);
    _body(passengers).paint(canvas, scale: scale);
    canvas.restore();
    for (final x in carWheels) {
      canvas
        ..save()
        ..translate(x, -22)
        ..rotate(roll / 22);
      _wheel.paint(canvas, scale: scale);
      canvas.restore();
    }
  }

  void dispose() {
    _wheel.dispose();
    for (final body in _bodies.values) {
      body.dispose();
    }
  }
}

/// Densité de pixels utile : au-delà de 2, l'œil ne voit plus la différence
/// sur du papier, mais la mémoire la sent.
double spriteRatio(BuildContext context) =>
    math.min(2, MediaQuery.devicePixelRatioOf(context));

/// Relève une feuille couchée, comme une page de livre animé. [lift] va de 0
/// (à plat) à 1 (debout). À appeler avec l'origine au pied de la pièce.
void popUp(Canvas canvas, double lift, VoidCallback draw) {
  if (lift <= .01) return;
  if ((lift - 1).abs() < .002) {
    draw();
    return;
  }
  canvas
    ..save()
    ..transform(
      (Matrix4.identity()
            ..setEntry(3, 2, .0011)
            ..rotateX((1 - lift) * math.pi / 2))
          .storage,
    );
  draw();
  canvas.restore();
}

/// Rebond léger en fin de course.
double spring(double t) {
  final x = t.clamp(0.0, 1.0);
  return 1 - math.pow(2, -9 * x) * math.cos(x * math.pi * 2.6) * (1 - x * .15);
}

// -----------------------------------------------------------------------------
// Barre de défilement
// -----------------------------------------------------------------------------

/// Des ciseaux qui découpent la page à mesure qu'on la lit. On peut les
/// attraper pour se déplacer.
class CutScrollbar extends StatefulWidget {
  const CutScrollbar({super.key, required this.controller, this.top = 0});

  final ScrollController controller;

  /// Hauteur de l'en-tête, que le trait ne doit pas traverser.
  final double top;

  static const width = 30.0;

  @override
  State<CutScrollbar> createState() => _CutScrollbarState();
}

class _CutScrollbarState extends State<CutScrollbar> {
  bool _hovered = false;

  bool get _ready =>
      widget.controller.hasClients &&
      widget.controller.positions.length == 1 &&
      widget.controller.position.hasContentDimensions;

  void _moveTo(double y, double height) {
    if (!_ready) return;
    final position = widget.controller.position;
    final t = ((y - 34) / (height - 68)).clamp(0.0, 1.0);
    position.jumpTo(t * position.maxScrollExtent);
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Padding(
      padding: EdgeInsets.only(top: widget.top),
      child: LayoutBuilder(
        builder: (context, constraints) => MouseRegion(
          cursor: SystemMouseCursors.grab,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragUpdate: (details) =>
                _moveTo(details.localPosition.dy, constraints.maxHeight),
            onTapDown: (details) =>
                _moveTo(details.localPosition.dy, constraints.maxHeight),
            child: CustomPaint(
              size: Size(CutScrollbar.width, constraints.maxHeight),
              painter: PaperPainter(repaint: widget.controller, (canvas, size) {
                if (!_ready) return;
                final position = widget.controller.position;
                if (position.maxScrollExtent < 40) return;
                final t = (position.pixels / position.maxScrollExtent).clamp(
                  0.0,
                  1.0,
                );
                final x = size.width / 2;
                final y = 34 + (size.height - 68) * t;
                canvas.drawLine(
                  Offset(x, 10),
                  Offset(x, y - 10),
                  Paint()
                    ..color = TripsColors.tomato
                    ..strokeWidth = 2.4
                    ..strokeCap = StrokeCap.round,
                );
                paintCutLine(
                  canvas,
                  [Offset(x, y), Offset(x, size.height - 10)],
                  width: 1.6,
                  dash: 7,
                  gap: 6,
                  opacity: .34,
                );
                canvas
                  ..save()
                  ..translate(x, y - 6)
                  ..rotate(math.pi / 2)
                  ..scale(_hovered ? .33 : .27);
                paintScissors(
                  canvas,
                  open: .25 + snip(position.pixels, bite: 150) * .7,
                  lift: 9,
                );
                canvas.restore();
              }),
            ),
          ),
        ),
      ),
    ),
  );
}
