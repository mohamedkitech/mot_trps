import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/defilement.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/papier/scenes.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/navigation.dart';

class Propos extends StatelessWidget {
  const Propos({super.key});

  @override
  Widget build(BuildContext context) => PagePapier(
    route: '/propos',
    nom: 'À propos',
    publique: true,
    espace: 92,
    entete: const EnTetePage(
      titre: 'Quatre sièges, une route, une idée simple.',
      texte:
          'YaPlace relie des conducteurs qui ont de la place et des passagers '
          'qui vont au même endroit.',
      decor: Decor.propos,
    ),
    children: [
      const _Mission(),
      const _Valeurs(),
      const _Etapes(),
      const _Equipe(),
      _Depart(
        onSearch: () => allerA(context, '/rechercher'),
        onPublish: () => allerA(context, '/annonce'),
      ),
    ],
  );
}

/// Le constat : une voiture vue de dessus dont les sièges se remplissent
/// avec le défilement.
class _Mission extends StatelessWidget {
  const _Mission();

  @override
  Widget build(BuildContext context) => GrandeFeuille(
    tape: true,
    child: DeuxColonnes(
      gap: 50,
      gauche: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Une voiture qui part à moitié vide paie la route au prix fort.',
            style: TripsType.display(
              MediaQuery.sizeOf(context).width < 600 ? 34 : 50,
              height: 1.02,
            ),
          ),
          const SizedBox(height: 22),
          const Text(
            'Le carburant et le péage coûtent la même chose, que l’on soit '
            'seul ou à quatre. En partageant la voiture, on partage la note. '
            'Le conducteur allège ses frais, les passagers voyagent à un prix '
            'connu d’avance, et il y a moins de voitures sur la route.',
            style: TextStyle(fontSize: 18.5, height: 1.6),
          ),
          const SizedBox(height: 16),
          const Text(
            'Nous avons découpé YaPlace pour les routes de Côte d’Ivoire : '
            'Abidjan, Bouaké, Korhogo, San-Pédro et toutes les villes entre '
            'elles.',
            style: TextStyle(fontSize: 18.5, height: 1.6),
          ),
        ],
      ),
      droite: const SizedBox(height: 380, child: _Sieges()),
    ),
  );
}

class _Sieges extends StatefulWidget {
  const _Sieges();

  @override
  State<_Sieges> createState() => _SiegesState();
}

class _SiegesState extends State<_Sieges> {
  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'Une voiture vue de dessus, dont les sièges se remplissent.',
    child: CustomPaint(
      painter: PaperPainter((canvas, size) {
        final position = Scrollable.maybeOf(context)?.position;
        var filled = 1.0;
        final box = this.context.findRenderObject();
        if (!reduceMotion(context) && position != null && box is RenderBox) {
          final middle = box.localToGlobal(size.center(Offset.zero)).dy;
          filled = 1 - interval(middle / position.viewportDimension, .42, .86);
        }
        final scale = math.min(size.height / 330, size.width / 230);
        canvas
          ..translate(size.width / 2, size.height / 2)
          ..rotate(.16)
          ..scale(scale);
        paintCarFromAbove(canvas, filled: filled);
      }, repaint: Scrollable.maybeOf(context)?.position),
    ),
  );
}

const _valeurs = [
  (
    'Dire les choses',
    'Le prix, le véhicule et le nombre de places sont écrits avant la '
        'réservation.',
    0,
  ),
  (
    'Savoir avec qui l’on part',
    'L’équipe vérifie le permis des conducteurs. Chacun note l’autre après le '
        'trajet.',
    1,
  ),
  (
    'Partager, pas profiter',
    'Le covoiturage couvre les frais de route. Ce n’est pas un taxi.',
    2,
  ),
  (
    'Aller partout',
    'Les grandes villes comme les petites : si quelqu’un y va, le trajet '
        'existe.',
    3,
  ),
];

class _Valeurs extends StatelessWidget {
  const _Valeurs();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const TitreBloc('Ce à quoi nous tenons', taille: 44),
      const SizedBox(height: 34),
      Grille(
        min: 250,
        egales: true,
        children: [
          for (final (title, text, drawing) in _valeurs)
            PaperSheet(
              seed: 40 + drawing,
              angle: (drawing.isEven ? -1 : 1) * .012,
              pin: true,
              padding: const EdgeInsets.fromLTRB(24, 30, 24, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: 120,
                    width: double.infinity,
                    child: CustomPaint(
                      painter: PaperPainter(
                        (canvas, size) => _draw(canvas, size, drawing),
                        signature: drawing,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(title, style: TripsType.display(25, height: 1.08)),
                  const SizedBox(height: 10),
                  Text(
                    text,
                    style: const TextStyle(
                      fontSize: 16,
                      height: 1.5,
                      color: TripsColors.inkSoft,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ],
  );

  static void _draw(Canvas canvas, Size size, int drawing) {
    final pen = PaperPen(canvas);
    canvas.translate(size.width / 2, size.height / 2);
    switch (drawing) {
      // Une étiquette de prix au bout de son fil.
      case 0:
        pen
          ..thread(
            const Offset(-62, -58),
            const Offset(-30, -6),
            TripsColors.ink,
          )
          ..poly(
            const [
              Offset(-46, 0),
              Offset(-20, -34),
              Offset(74, -22),
              Offset(66, 42),
              Offset(-26, 30),
            ],
            TripsColors.tomato,
            lift: 5,
          )
          ..circle(const Offset(-24, -3), 6, TripsColors.card, lift: 0)
          ..rect(const Rect.fromLTWH(2, -12, 48, 7), TripsColors.card, lift: 0)
          ..rect(const Rect.fromLTWH(0, 6, 34, 7), TripsColors.card, lift: 0);
      // Deux personnes, une étoile.
      case 1:
        canvas.save();
        canvas
          ..translate(-34, 56)
          ..scale(.72);
        paintPerson(canvas, clothes: TripsColors.moss);
        canvas
          ..restore()
          ..save()
          ..translate(36, 56)
          ..scale(.72);
        paintPerson(canvas, clothes: TripsColors.tomato, style: 1);
        canvas.restore();
        pen.piece(
          starPath(const Offset(0, -38), 19),
          TripsColors.kraft,
          lift: 4,
        );
      // Un disque de quatre parts, l'une d'elles écartée.
      case 2:
        for (var i = 0; i < 4; i++) {
          final start = -math.pi / 2 + i * math.pi / 2;
          final away = Offset.fromDirection(
            start + math.pi / 4,
            i == 0 ? 15 : 3,
          );
          pen.piece(
            Path()
              ..moveTo(away.dx, away.dy)
              ..arcTo(
                Rect.fromCircle(center: away, radius: 50),
                start,
                math.pi / 2,
                false,
              )
              ..close(),
            i == 0 ? TripsColors.tomato : TripsColors.sage,
            lift: i == 0 ? 6 : 3,
          );
        }
      // Une carte pliée, deux épingles et leur fil.
      default:
        for (final (i, color) in const [
          TripsColors.sageLight,
          TripsColors.sageMist,
          TripsColors.sageLight,
        ].indexed) {
          final x = -78.0 + i * 52;
          final dy = i.isEven ? 0.0 : 12.0;
          pen.poly(
            [
              Offset(x, -38 + dy),
              Offset(x + 52, -26 - dy),
              Offset(x + 52, 46 - dy),
              Offset(x, 34 + dy),
            ],
            color,
            lift: 4,
            wobble: .3,
          );
        }
        paintCutLine(canvas, [
          for (var i = 0; i <= 14; i++)
            Offset(-50 + i * 7.2, 18 - i * 2.6 + math.sin(i / 2.2) * 9),
        ], color: TripsColors.tomato);
        paintPin(canvas, const Offset(-50, 18));
        paintPin(canvas, const Offset(51, -14), color: TripsColors.forest);
    }
  }
}

const _etapes = [
  (
    'Chercher ou publier',
    'Le passager cherche sa ville et sa date. Le conducteur publie son '
        'départ, son prix et ses places libres.',
  ),
  (
    'Réserver',
    'La place est retenue tout de suite. Le billet s’ajoute à votre espace '
        'et la messagerie s’ouvre entre vous.',
  ),
  (
    'Rouler',
    'Le conducteur démarre le trajet, puis le termine à l’arrivée. Chacun '
        'suit l’avancée depuis son espace.',
  ),
  (
    'Se noter',
    'Le passager note le conducteur, le conducteur note ses passagers. Les '
        'prochains savent avec qui ils partent.',
  ),
];

/// Les quatre étapes le long d'un pointillé que les ciseaux découpent au
/// rythme du défilement.
class _Etapes extends StatefulWidget {
  const _Etapes();

  @override
  State<_Etapes> createState() => _EtapesState();
}

class _EtapesState extends State<_Etapes> {
  final _rail = GlobalKey();

  double _progress(BuildContext context) {
    final position = Scrollable.maybeOf(context)?.position;
    final box = _rail.currentContext?.findRenderObject();
    if (reduceMotion(context) || position == null || box is! RenderBox) {
      return 1;
    }
    final top = box.localToGlobal(Offset.zero).dy;
    return ((position.viewportDimension * .62 - top) / box.size.height).clamp(
      0.0,
      1.0,
    );
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 760;
    final gutter = compact ? 46.0 : 120.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TitreBloc('De la recherche à l’arrivée', taille: 44),
        const SizedBox(height: 34),
        CustomPaint(
          key: _rail,
          painter: PaperPainter((canvas, size) {
            final x = gutter * .42;
            // Les anneaux ne montent pas sur le titre.
            final cut = math.max(
              compact ? 40.0 : 58.0,
              size.height * _progress(context),
            );
            paintCutLine(canvas, [
              Offset(x, 0),
              Offset(x, size.height),
            ], opacity: .5);
            // Ce qui est déjà coupé laisse une fente sombre.
            canvas.drawLine(
              Offset(x, 0),
              Offset(x, cut),
              Paint()
                ..color = TripsColors.forest
                ..strokeWidth = 5
                ..strokeCap = StrokeCap.round,
            );
            canvas
              ..save()
              ..translate(x, cut)
              ..rotate(math.pi / 2)
              ..scale(compact ? .34 : .5);
            paintScissors(canvas, open: snip(cut));
            canvas.restore();
          }, repaint: Scrollable.maybeOf(context)?.position),
          child: Padding(
            padding: EdgeInsets.only(left: gutter),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, (title, text)) in _etapes.indexed)
                  Padding(
                    padding: EdgeInsets.only(
                      bottom: i == _etapes.length - 1 ? 0 : 26,
                      left: compact || i.isEven ? 0 : 90,
                      right: compact || i.isOdd ? 0 : 90,
                    ),
                    child: PaperSheet(
                      seed: 60 + i,
                      color: i == 1 ? TripsColors.forest : TripsColors.card,
                      padding: EdgeInsets.all(compact ? 22 : 34),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TripsType.display(
                              compact ? 30 : 42,
                              height: 1,
                              color: i == 1
                                  ? TripsColors.paper
                                  : TripsColors.ink,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            text,
                            style: TextStyle(
                              fontSize: 17.5,
                              height: 1.55,
                              color: i == 1
                                  ? TripsColors.sageMist
                                  : TripsColors.inkSoft,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Equipe extends StatelessWidget {
  const _Equipe();

  @override
  Widget build(BuildContext context) => DeuxColonnes(
    flexGauche: 2,
    flexDroite: 3,
    gauche: const TitreBloc(
      'Des personnes derrière le papier',
      taille: 44,
      texte: 'Les vérifications et les réponses ne sont pas automatiques.',
    ),
    droite: Grille(
      min: 240,
      max: 2,
      egales: true,
      children: [
        _Role(
          title: 'L’équipe YaPlace',
          text:
              'Elle contrôle les permis, traite les signalements et annule un '
              'trajet quand il le faut.',
          clothes: TripsColors.forest,
          style: 2,
          link: 'Lire les conditions',
          onTap: () => allerA(context, '/condition'),
        ),
        _Role(
          title: 'Le service client',
          text:
              'Il répond à vos questions de compte, de réservation et '
              'd’objets perdus.',
          clothes: TripsColors.tomato,
          style: 1,
          link: 'Lui écrire',
          onTap: () => allerA(context, '/contact'),
        ),
      ],
    ),
  );
}

class _Role extends StatelessWidget {
  const _Role({
    required this.title,
    required this.text,
    required this.clothes,
    required this.style,
    required this.link,
    required this.onTap,
  });

  final String title;
  final String text;
  final Color clothes;
  final int style;
  final String link;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => PaperSheet(
    seed: 70 + style,
    padding: const EdgeInsets.fromLTRB(26, 22, 26, 26),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 150,
          width: double.infinity,
          child: ClipRect(
            child: CustomPaint(
              painter: PaperPainter((canvas, size) {
                paintPaper(
                  canvas,
                  cutPaperCircle(Offset(size.width / 2, 92), 74, seed: style),
                  TripsColors.sageMist,
                  lift: 1.5,
                );
                canvas
                  ..translate(size.width / 2, size.height - 2)
                  ..scale(.9);
                paintPerson(canvas, clothes: clothes, style: style);
              }, signature: style),
            ),
          ),
        ),
        const SizedBox(height: 18),
        Text(title, style: TripsType.display(27, height: 1.05)),
        const SizedBox(height: 10),
        Text(
          text,
          style: const TextStyle(
            fontSize: 16.5,
            height: 1.5,
            color: TripsColors.inkSoft,
          ),
        ),
        const SizedBox(height: 16),
        CutLink(label: link, onTap: onTap),
      ],
    ),
  );
}

/// Le dernier billet, à détacher.
class _Depart extends StatefulWidget {
  const _Depart({required this.onSearch, required this.onPublish});

  final VoidCallback onSearch;
  final VoidCallback onPublish;

  @override
  State<_Depart> createState() => _DepartState();
}

class _DepartState extends State<_Depart> {
  final _car = CarSprites();

  @override
  void dispose() {
    _car.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 760;
    final ratio = spriteRatio(context);
    return PaperSheet(
      seed: 81,
      color: TripsColors.forest,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              compact ? 24 : 56,
              compact ? 34 : 56,
              compact ? 24 : 56,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Il reste une place pour vous.',
                  style: TripsType.display(
                    compact ? 44 : 84,
                    height: .94,
                    color: TripsColors.paper,
                  ),
                ),
                const SizedBox(height: 28),
                Wrap(
                  spacing: 14,
                  runSpacing: 14,
                  children: [
                    PaperButton(
                      label: 'Chercher un trajet',
                      large: true,
                      onPressed: widget.onSearch,
                    ),
                    PaperButton(
                      label: 'Publier un trajet',
                      tone: PaperTone.paper,
                      large: true,
                      onPressed: widget.onPublish,
                    ),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(
            height: compact ? 150 : 200,
            child: ClipRect(
              child: CustomPaint(
                painter: PaperPainter((canvas, size) {
                  final position = Scrollable.maybeOf(context)?.position;
                  final box = this.context.findRenderObject();
                  var t = .62;
                  if (!reduceMotion(context) &&
                      position != null &&
                      box is RenderBox) {
                    final bottom = box
                        .localToGlobal(Offset(0, box.size.height))
                        .dy;
                    t = 1 - bottom / (position.viewportDimension * 1.35);
                    t = .1 + t.clamp(0.0, 1.0);
                  }
                  final s = compact ? .52 : .78;
                  final ground = size.height - (compact ? 30 : 38);
                  final dash = Paint()
                    ..color = TripsColors.sageMid
                    ..strokeWidth = 3;
                  for (var x = 0.0; x < size.width; x += 46) {
                    canvas.drawLine(
                      Offset(x, ground + 12),
                      Offset(x + 24, ground + 12),
                      dash,
                    );
                  }
                  final x = size.width * t;
                  canvas
                    ..translate(x, ground)
                    ..scale(s);
                  _car.paint(
                    canvas,
                    scale: s * ratio,
                    roll: x / s,
                    bounce: math.sin(x / 30),
                    passengers: 3,
                  );
                }, repaint: Scrollable.maybeOf(context)?.position),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
