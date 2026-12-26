import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/dashboard/app_drawer.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/defilement.dart';
import 'package:trips/papier/feuille_coupee.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/visiteur/accueil/etapes.dart';
import 'package:trips/visiteur/accueil/monde.dart';
import 'package:trips/visiteur/accueil/recherche.dart';
import 'package:trips/visiteur/entete_visiteur.dart';
import 'package:trips/widgets/navigation.dart';

/// L'ouverture du site. Les ciseaux coupent l'affiche en deux, le pays de
/// papier se dresse derrière, et la voiture monte d'Abidjan à Korhogo en
/// expliquant, ville après ville, comment on voyage avec YaPlace.
class SceneVoyage extends StatefulWidget {
  const SceneVoyage({super.key});

  @override
  State<SceneVoyage> createState() => _SceneVoyageState();
}

class _SceneVoyageState extends State<SceneVoyage>
    with TickerProviderStateMixin {
  final _monde = Monde();
  final _voiture = CarSprites();
  late final _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  /// Les ciseaux au repos claquent deux fois de temps en temps. Entre deux,
  /// rien ne tourne : une animation sans fin redessinerait toute la page
  /// soixante fois par seconde, même immobile, et bloquerait les téléphones.
  late final _repos = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  static const _pause = Duration(seconds: 12);
  Timer? _prochain;
  ScrollPosition? _defilement;

  /// Un téléphone trop lent pour l'ouverture la verrait saccader : on pose
  /// alors l'affiche tout de suite, et les ciseaux restent immobiles.
  bool _lent = false;
  final _chrono = Stopwatch();
  int _images = 0;

  /// Le temps laissé aux quatre premières images : quinze par seconde.
  static const _delai = Duration(milliseconds: 240);

  void _observer() {
    if (_lent || _images > 4) return;
    // La première image, toujours longue, ne compte pas.
    if (_images++ == 0) {
      _chrono.start();
    } else if (_chrono.elapsed > _delai) {
      _lent = true;
      _intro.value = 1;
    }
  }

  @override
  void initState() {
    super.initState();
    _intro.addListener(_observer);
    _intro.addStatusListener((status) {
      if (status == AnimationStatus.completed) _claquer();
    });
    _repos.addStatusListener((status) {
      if (status == AnimationStatus.completed) _patienter();
    });
  }

  void _patienter() {
    _prochain?.cancel();
    if (!mounted || reduceMotion(context)) return;
    _prochain = Timer(_pause, _claquer);
  }

  void _claquer() {
    if (!mounted || _lent || reduceMotion(context)) return;
    // Une fois la coupe commencée, c'est le défilement qui les anime.
    if ((_defilement?.pixels ?? 0) > 4) return _patienter();
    unawaited(_repos.forward(from: 0));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _defilement = Scrollable.of(context).position;
    if (reduceMotion(context)) {
      _prochain?.cancel();
      _intro.value = 1;
      _repos.stop();
    } else if (_intro.value == 0 && !_intro.isAnimating) {
      unawaited(_intro.forward());
    }
  }

  @override
  void dispose() {
    _prochain?.cancel();
    _intro.dispose();
    _repos.dispose();
    _monde.dispose();
    _voiture.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ratio = spriteRatio(context);
    final header = EnteteVisiteur.heightOf(context);
    return PinnedScene(
      length: Voyage.duree,
      minHeight: 560,
      builder: (context, progress) => LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          final affiche = Affiche(size, header);
          final cadre = CadreMonde(size);
          return Stack(
            children: [
              // Le décor, l'affiche et les ciseaux ont chacun leur calque :
              // bouger l'un ne repeint pas les autres.
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: PaperPainter(
                      repaint: progress,
                      (canvas, size) => _monde.peindre(
                        canvas,
                        size,
                        s: math.max(0, progress.value),
                        swing: progress.swing,
                        speed: progress.speed,
                        ratio: ratio,
                        coupeY: affiche.coupe,
                      ),
                    ),
                  ),
                ),
              ),
              PartDeChacun(progress: progress, cadre: cadre),
              for (var i = 0; i < etapes.length; i++)
                CarteEtape(
                  index: i,
                  progress: progress,
                  cadre: cadre,
                  top: header + (cadre.etroit ? 26 : 46),
                ),
              Itineraire(progress: progress),
              Positioned.fill(
                child: _Entree(
                  animation: _intro,
                  child: CutSheet(
                    progress: progress,
                    cutY: affiche.coupe,
                    from: affiche.feuille.left,
                    to: affiche.feuille.right,
                    cut: Voyage.coupe,
                    open: Voyage.envol,
                    child: RepaintBoundary(child: _Feuille(affiche)),
                  ),
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: PaperPainter(
                        repaint: Listenable.merge([progress, _intro, _repos]),
                        (canvas, size) => _outils(
                          canvas,
                          size,
                          affiche,
                          math.max(0, progress.value),
                          ratio,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Les ciseaux, et la voiture qui s'enfuit devant eux.
  void _outils(
    Canvas canvas,
    Size size,
    Affiche affiche,
    double s,
    double ratio,
  ) {
    final envol = Voyage.envol(s);
    if (envol >= 1) return;
    final coupe = Voyage.coupe(s);
    if (affiche.auto > 0) {
      final enter = Curves.easeOutCubic.transform(
        interval(_intro.value, .3, 1),
      );
      final flee = Curves.easeInCubic.transform(interval(s, .03, .8));
      final x =
          affiche.autoX +
          (1 - enter) * size.width * .4 +
          flee * (size.width - affiche.autoX + 220);
      if (x < size.width + 180) {
        canvas
          ..save()
          ..translate(x, affiche.coupe - 3)
          ..scale(affiche.auto);
        _voiture.paint(
          canvas,
          scale: affiche.auto * ratio,
          roll: x / affiche.auto,
          bounce: math.sin(x / 26) * 1.2,
          pitch: -.03 * math.sin(math.pi * interval(s, .02, .3)),
          passengers: 1,
        );
        canvas.restore();
      }
    }
    final from = affiche.feuille.left + affiche.ciseaux * 64;
    final to = size.width + affiche.ciseaux * 150;
    final tip =
        affiche.feuille.left - 30 + (affiche.feuille.width + 70) * coupe;
    final enter = spring(interval(_intro.value, .45, 1));
    final x = math.max(from, tip - affiche.ciseaux * 62);
    // Deux coups dans le vide.
    final idle = math.sin(_repos.value * 2 * math.pi).abs();
    paintTravellingScissors(
      canvas,
      x: math.min(x, to) - (1 - enter) * 320 + envol * size.width * .25,
      y: affiche.coupe,
      scale: affiche.ciseaux,
      open: s < .02
          ? .42 + .4 * idle
          : .12 + .78 * snip(affiche.feuille.width * coupe, bite: 130),
      tilt: s < .02 ? -.05 * idle : 0,
    );
  }
}

/// La feuille tombe sur le tapis à l'ouverture de la page.
class _Entree extends StatelessWidget {
  const _Entree({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    child: child,
    builder: (context, child) {
      final t = interval(animation.value, 0, .62);
      final left = t >= 1 ? 0.0 : 1 - spring(t);
      return Opacity(
        opacity: interval(t, 0, .16),
        child: Transform.translate(
          offset: Offset(0, -90 * left),
          child: Transform.rotate(
            angle: -.05 * left,
            child: Transform.scale(scale: 1 + .12 * left, child: child),
          ),
        ),
      );
    },
  );
}

// -----------------------------------------------------------------------------
// L'affiche
// -----------------------------------------------------------------------------

/// Les mesures de l'affiche pour une taille d'écran. Le titre prend toute la
/// place que le formulaire lui laisse.
class Affiche {
  Affiche(this.size, double header) {
    final margin = etroit ? 12.0 : 26.0;
    feuille = Rect.fromLTRB(
      margin,
      header + (etroit ? 12 : 20),
      size.width - margin,
      size.height - (etroit ? 14 : 46),
    );
    marge = etroit ? 18 : (size.width * .028).clamp(26, 60);
    final inner = feuille.width - marge * 2;
    final lines = haut.length + bas.length;
    final form = etroit ? 222.0 : 84.0;
    final air = etroit ? 100.0 : 128.0;
    final byHeight = (feuille.height - form - air) / lines / _leading;
    final widest = [
      for (final line in [...haut, ...bas]) _measure(line),
    ].reduce(math.max);
    titre = math.max(34, math.min(byHeight, inner / widest));
    final above = haut.length * titre * _leading;
    final below = bas.length * titre * _leading + form;
    // Le blanc restant se partage entre les deux moitiés.
    final slack = math.max(0.0, feuille.height - above - below - air);
    coupe =
        feuille.top +
        (etroit ? 22 : 34) +
        above +
        slack * .42 +
        (etroit ? 14 : 20);
    // La voiture se gare à droite du titre, sans jamais mordre dessus.
    final libre = inner - _measure(haut.last) * titre - 30;
    final place = math.min((titre / 170).clamp(.62, 1.35), libre / 300);
    auto = etroit || place < .42 ? 0 : place;
    autoX = feuille.right - marge - 140 * auto;
  }

  static const _leading = .9;

  final Size size;
  late final Rect feuille;
  late final double marge;
  late final double titre;

  /// Hauteur du trait de coupe.
  late final double coupe;

  /// Échelle et position de la voiture posée sur le trait.
  late final double auto;
  late final double autoX;

  bool get etroit => size.width < 760;
  double get ciseaux => etroit ? .52 : (titre / 190).clamp(.62, 1.05);

  List<String> get haut => const ['Coupez', 'les frais,'];
  List<String> get bas =>
      etroit ? const ['pas', 'la route.'] : const ['pas la route.'];

  TextStyle get style => TripsType.display(titre, height: _leading, width: 82);

  /// Largeur d'une ligne, en multiples de la taille du texte.
  static double _measure(String line) {
    final painter = TextPainter(
      text: TextSpan(
        text: line,
        style: TripsType.display(100, height: _leading, width: 82),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final width = painter.width / 100;
    painter.dispose();
    return width;
  }
}

class _Feuille extends StatelessWidget {
  const _Feuille(this.affiche);

  final Affiche affiche;

  @override
  Widget build(BuildContext context) {
    final a = affiche;
    final left = a.feuille.left + a.marge;
    final right = a.size.width - a.feuille.right + a.marge;
    return CustomPaint(
      painter: PaperPainter((canvas, size) {
        paintPaper(
          canvas,
          cutPaperPath(
            a.feuille,
            borderRadius: BorderRadius.circular(7),
            wobble: 2.4,
            seed: 11,
          ),
          TripsColors.paper,
          shadows: TripsShadows.lifted,
        );
        paintCutLine(
          canvas,
          [
            Offset(a.feuille.left + 6, a.coupe),
            Offset(a.feuille.right - 6, a.coupe),
          ],
          width: a.etroit ? 2 : 3,
          dash: a.etroit ? 11 : 18,
          gap: a.etroit ? 8 : 13,
          opacity: .72,
        );
      }, signature: (a.size, a.coupe)),
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        child: Stack(
          children: [
            Positioned(
              left: left,
              bottom: a.size.height - a.coupe + a.titre * .1,
              child: Semantics(
                header: true,
                label: 'Coupez les frais, pas la route.',
                excludeSemantics: true,
                child: Text(a.haut.join('\n'), style: a.style),
              ),
            ),
            if (!a.etroit)
              Positioned(
                right: right,
                top: a.feuille.top + a.marge * .9,
                width: (a.size.width * .25).clamp(230, 380),
                child: const _Promesse(),
              ),
            Positioned(
              left: left,
              right: right,
              top: a.coupe + (a.etroit ? 12 : 18),
              bottom: a.size.height - a.feuille.bottom + a.marge * .8,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ExcludeSemantics(
                    child: Text(
                      a.bas.join('\n'),
                      style: a.style.copyWith(color: TripsColors.tomato),
                    ),
                  ),
                  const Spacer(),
                  BilletRecherche(stacked: a.etroit),
                ],
              ),
            ),
            if (!a.etroit)
              const Positioned(
                left: 0,
                right: 0,
                bottom: 12,
                child: Center(child: _Indice()),
              ),
          ],
        ),
      ),
    );
  }
}

class _Promesse extends StatelessWidget {
  const _Promesse();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'YaPlace relie les villes de Côte d’Ivoire en covoiturage. Le conducteur '
        'propose ses places libres, chacun paie sa part.',
        style: TextStyle(
          color: TripsColors.inkSoft,
          fontSize: 18.5,
          height: 1.45,
        ),
      ),
      const SizedBox(height: 8),
      CutLink(
        label: 'Proposer un trajet',
        icon: Icons.add_road_rounded,
        size: 17,
        weight: FontWeight.w800,
        onTap: () => allerA(
          context,
          TripsSession.instance.signedIn ? annonceRoute : '/inscription',
        ),
      ),
    ],
  );
}

class _Indice extends StatelessWidget {
  const _Indice();

  @override
  Widget build(BuildContext context) => const Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.mouse_outlined, size: 18, color: TripsColors.ink),
      SizedBox(width: 8),
      Text(
        'Faites défiler : les ciseaux suivent.',
        style: TextStyle(
          color: TripsColors.ink,
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    ],
  );
}

// -----------------------------------------------------------------------------
// Ce qui accompagne le voyage
// -----------------------------------------------------------------------------

/// L'étiquette accrochée à la voiture : plus on est à bord, plus la part de
/// chacun est petite.
class PartDeChacun extends StatelessWidget {
  const PartDeChacun({super.key, required this.progress, required this.cadre});

  final SceneProgress progress;
  final CadreMonde cadre;

  static const total = 20000;

  static String montant(int value) {
    final text = value.toString();
    return text.length <= 3
        ? text
        : '${text.substring(0, text.length - 3)} '
              '${text.substring(text.length - 3)}';
  }

  @override
  Widget build(BuildContext context) {
    final width = cadre.etroit ? 148.0 : 214.0;
    final height = cadre.etroit ? 58.0 : 80.0;
    final roof = cadre.sol + (66 - 112 * cadre.auto) * cadre.k;
    return Positioned(
      left: cadre.autoX - width * .74,
      top: roof - height - (cadre.etroit ? 18 : 34) * cadre.k,
      width: width,
      height: height,
      child: AnimatedBuilder(
        animation: progress,
        builder: (context, _) {
          final s = progress.value;
          final shown = interval(s, 1.75, 2) * (1 - interval(s, 6.2, 6.45));
          if (shown <= 0) return const SizedBox.shrink();
          final count = math.max(1, Voyage.aBord(s));
          return Opacity(
            opacity: shown,
            child: Transform.rotate(
              alignment: const Alignment(.62, 1.5),
              angle: progress.swing * .9 - .03,
              child: CustomPaint(
                painter: PaperPainter((canvas, size) {
                  canvas.drawLine(
                    Offset(size.width * .81, size.height - 6),
                    Offset(size.width * .81, size.height + 34 * cadre.k),
                    Paint()
                      ..color = TripsColors.tomato
                      ..strokeWidth = 2.4,
                  );
                }, signature: 'fil'),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 420),
                  transitionBuilder: (child, animation) => AnimatedBuilder(
                    animation: animation,
                    child: child,
                    builder: (context, child) => Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, .002)
                        ..rotateX((1 - animation.value) * 1.5),
                      child: Opacity(
                        opacity: animation.value > .5 ? 1 : 0,
                        child: child,
                      ),
                    ),
                  ),
                  child: _Part(
                    key: ValueKey(count),
                    count: count,
                    compact: cadre.etroit,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Part extends StatelessWidget {
  const _Part({super.key, required this.count, required this.compact});

  final int count;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final share = (PartDeChacun.total / count).round();
    return Container(
      width: double.infinity,
      height: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: compact ? 11 : 15),
      decoration: const PaperBox(
        color: TripsColors.card,
        borderRadius: BorderRadius.all(Radius.circular(5)),
        boxShadow: TripsShadows.card,
        seed: 3,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            count == 1 ? 'Exemple : seul, on paie' : 'À $count, chacun paie',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: TripsColors.inkSoft,
              fontSize: compact ? 12 : 13.5,
              height: 1.2,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '${PartDeChacun.montant(share)} FCFA',
              style: TripsType.display(
                compact ? 22 : 32,
                height: 1.1,
                color: count == 1 ? TripsColors.ink : TripsColors.tomato,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Le fil du voyage, en bas de l'écran. Chaque punaise mène à sa ville.
class Itineraire extends StatelessWidget {
  const Itineraire({super.key, required this.progress});

  final SceneProgress progress;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context).width;
    final compact = screen < 720;
    final width = compact ? screen - 20 : math.min(screen * .66, 780.0);
    final step = width / 4;
    return Positioned(
      left: (screen - width) / 2,
      width: width,
      bottom: compact ? 8 : 16,
      height: 56,
      child: AnimatedBuilder(
        animation: progress,
        builder: (context, child) {
          final s = progress.value;
          final shown =
              smooth(interval(s, 1.35, 1.8)) * (1 - interval(s, 7.1, 7.5));
          if (shown <= 0) return const SizedBox.shrink();
          final at = (Voyage.camera(s) / Voyage.ville(3)).clamp(0.0, 1.0);
          return Opacity(
            opacity: shown,
            child: CustomPaint(
              painter: PaperPainter((canvas, size) {
                final from = Offset(step / 2, 13);
                final to = Offset(width - step / 2, 13);
                paintCutLine(
                  canvas,
                  [from, to],
                  color: TripsColors.paper,
                  width: 2,
                  dash: 6,
                  gap: 6,
                  opacity: .55,
                );
                canvas.drawLine(
                  from,
                  Offset.lerp(from, to, at)!,
                  Paint()
                    ..color = TripsColors.tomato
                    ..strokeWidth = 3
                    ..strokeCap = StrokeCap.round,
                );
                for (var i = 0; i < 4; i++) {
                  final reached = at >= i / 3 - .03;
                  paintPin(
                    canvas,
                    Offset(step * (i + .5), 13),
                    radius: reached ? 8 : 6,
                    color: reached ? TripsColors.tomato : TripsColors.sageLight,
                  );
                }
              }, signature: at),
              child: child,
            ),
          );
        },
        child: Row(
          children: [
            for (var i = 0; i < 4; i++)
              SizedBox(
                width: step,
                height: 56,
                child: InkWell(
                  onTap: () => progress.seek(Voyage.arrivees[i] + .3),
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        Voyage.villes[i].name,
                        maxLines: 1,
                        style: TextStyle(
                          color: TripsColors.paper,
                          fontSize: compact ? 12.5 : 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
