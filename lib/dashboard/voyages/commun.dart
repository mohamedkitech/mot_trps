import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/espace_membre.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/defilement.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/papier/villes.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/avis.dart';
import 'package:trips/widgets/navigation.dart';
import 'package:trips/widgets/trips_motion.dart';

// Ce que partagent les voyages du passager et ceux du conducteur : le classeur
// à onglets, l'onglet des avis, la voiture dessinée et la feuille de détail.

// -----------------------------------------------------------------------------
// Classeur
// -----------------------------------------------------------------------------

/// Des onglets de classeur et la feuille qu'ils ouvrent.
class ClasseurVoyages extends StatelessWidget {
  const ClasseurVoyages({
    super.key,
    required this.onglets,
    required this.choisi,
    required this.onChange,
    required this.children,
  });

  final List<PaperTab> onglets;
  final int choisi;
  final ValueChanged<int> onChange;

  /// Le contenu de l'onglet ouvert.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PaperTabs(
          tabs: onglets,
          selected: choisi,
          onChanged: onChange,
          color: TripsColors.sageMist,
        ),
        PaperSheet(
          color: TripsColors.sageMist,
          seed: 4,
          padding: EdgeInsets.fromLTRB(
            compact ? 10 : 28,
            compact ? 18 : 30,
            compact ? 10 : 28,
            compact ? 20 : 34,
          ),
          child: Column(
            key: ValueKey(choisi),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, child) in children.indexed) ...[
                if (i > 0) const SizedBox(height: 26),
                FadeSlideIn(delay: FadeSlideIn.stagger(i), child: child),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Une liste qui peut devenir longue : les premiers, puis la suite à la
/// demande. [bloc] reçoit les éléments affichés.
class ListeVoyages<T> extends StatefulWidget {
  const ListeVoyages({
    super.key,
    required this.elements,
    required this.bloc,
    this.parPage = 8,
  });

  final List<T> elements;
  final Widget Function(List<T> visibles) bloc;
  final int parPage;

  @override
  State<ListeVoyages<T>> createState() => _ListeVoyagesState<T>();
}

class _ListeVoyagesState<T> extends State<ListeVoyages<T>> {
  late int _shown = widget.parPage;

  @override
  Widget build(BuildContext context) {
    final left = widget.elements.length - _shown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        widget.bloc(widget.elements.take(_shown).toList()),
        if (left > 0) ...[
          const SizedBox(height: 24),
          Center(
            child: PaperButton(
              label: 'Afficher la suite ($left)',
              icon: Icons.expand_more_rounded,
              tone: PaperTone.paper,
              onPressed: () => setState(() => _shown += widget.parPage * 2),
            ),
          ),
        ],
      ],
    );
  }
}

/// Des papiers l'un sous l'autre.
class Pile extends StatelessWidget {
  const Pile({super.key, required this.children, this.espace = 22});

  final List<Widget> children;
  final double espace;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, child) in children.indexed) ...[
        if (i > 0) SizedBox(height: espace),
        child,
      ],
    ],
  );
}

/// La réservation telle qu'elle est vraiment : une annonce annulée ou terminée
/// l'emporte sur une réservation qui n'aurait pas été mise à jour.
Resa resaAJour(Resa resa, Trajet? trip) {
  if (trip == null || !resa.active) return resa;
  if (trip.annule) {
    return Resa(resa.id, {
      ...resa.data,
      'statut_reservation': 'annulée',
      'annule_par': trip.data['annule_par'],
      'motif_annulation': trip.data['motif_annulation'],
    });
  }
  if (trip.termine) {
    return Resa(resa.id, {...resa.data, 'statut_reservation': 'terminée'});
  }
  return resa;
}

/// Les listes nécessaires ne sont pas là : on patiente, ou on dit pourquoi.
/// Renvoie `null` quand tout est lu.
Widget? lectureEnCours(EspaceMembre espace, List<Flux> flux, String quoi) {
  if (flux.any((item) => espace.erreur(item) != null)) {
    return EtatErreur(
      '$quoi ne peuvent pas être lus pour le moment. Vérifiez votre '
      'connexion, puis réessayez.',
      reessayer: EspaceMembre.instance.reessayer,
    );
  }
  if (!flux.every(espace.charge)) return const Chargement(hauteur: 190);
  return null;
}

// -----------------------------------------------------------------------------
// Avis
// -----------------------------------------------------------------------------

/// Les avis d'un rôle : ceux qu'il reste à donner, ceux qu'on a reçus et ceux
/// qu'on a donnés. Le passager et le conducteur ont exactement le même onglet.
List<Widget> blocsAvis(
  BuildContext context,
  EspaceMembre espace, {
  required bool passager,
  required String autreRoute,
}) {
  final wait = lectureEnCours(espace, const [
    Flux.avisRecus,
    Flux.avisDonnes,
  ], 'Vos avis');
  if (wait != null) return [wait];
  final toRate = [
    for (final avis in espace.avisADonner)
      if (avis.cibleConduisait == passager) avis,
  ];
  // Un avis reçu comme passager a été écrit par un conducteur.
  final received = [
    for (final avis in espace.avisRecus)
      if (avis.parConducteur == passager) avis,
  ];
  final given = [
    for (final avis in espace.avisDonnes)
      if (avis.parConducteur != passager) avis,
  ];
  final other = passager ? 'conducteur' : 'passager';
  final elsewhere = espace.avisRecus.length - received.length;
  return [
    if (toRate.isNotEmpty)
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TitreBloc(
            toRate.length == 1
                ? 'Un $other attend votre avis'
                : '${toRate.length} ${other}s attendent votre avis',
            texte: passager
                ? 'Votre avis aide les prochains passagers à choisir leur '
                      'conducteur.'
                : 'Votre avis aide les autres conducteurs à savoir qui monte '
                      'à bord.',
          ),
          const SizedBox(height: 24),
          if (toRate.length == 1)
            Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: SizedBox(
                  width: double.infinity,
                  child: CarteANoter(toRate.single),
                ),
              ),
            )
          else
            Grille(
              min: 290,
              max: 3,
              children: [for (final avis in toRate) CarteANoter(avis)],
            ),
          const SizedBox(height: 12),
        ],
      ),
    if (toRate.isEmpty && received.isEmpty && given.isEmpty)
      EtatVide(
        titre: 'Pas encore d’avis',
        texte:
            'À la fin de chaque voyage, vous notez vos ${other}s et ils vous '
            'notent aussi. Tout se retrouve ici.',
      )
    else
      DeuxColonnes(
        flexGauche: 1,
        flexDroite: 1,
        sous: 820,
        gauche: _ColonneAvis(
          titre: 'Ce que vos ${other}s disent de vous',
          vide: 'Aucun $other ne vous a encore noté.',
          avis: received,
          recus: true,
        ),
        droite: _ColonneAvis(
          titre: 'Ce que vous avez dit d’eux',
          vide: 'Vous n’avez encore noté aucun $other.',
          avis: given,
        ),
      ),
    if (elsewhere > 0)
      Align(
        alignment: Alignment.centerLeft,
        child: CutLink(
          label:
              'Vous avez aussi reçu '
              '${pluriel(elsewhere, 'avis', plusieurs: 'avis')} comme '
              '${passager ? 'conducteur' : 'passager'}',
          size: 16,
          onTap: () => allerA(context, autreRoute),
        ),
      ),
  ];
}

class _ColonneAvis extends StatelessWidget {
  const _ColonneAvis({
    required this.titre,
    required this.vide,
    required this.avis,
    this.recus = false,
  });

  final String titre;
  final String vide;
  final List<Avis> avis;
  final bool recus;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TitreBloc(titre, taille: 25),
      const SizedBox(height: 18),
      if (avis.isEmpty)
        Text(
          vide,
          style: const TextStyle(color: TripsColors.inkSoft, fontSize: 16),
        )
      else ...[
        if (recus) ...[
          PaperSheet(
            seed: 6,
            padding: const EdgeInsets.all(20),
            child: BilanAvis(avis, compact: true),
          ),
          const SizedBox(height: 18),
        ],
        ListeVoyages<Avis>(
          elements: avis,
          parPage: 5,
          bloc: (shown) => Pile(
            espace: 16,
            children: [
              for (final item in shown) CarteAvis(item, versMoi: recus),
            ],
          ),
        ),
      ],
    ],
  );
}

// -----------------------------------------------------------------------------
// Voiture
// -----------------------------------------------------------------------------

/// La couleur de papier la plus proche de celle de la voiture.
Color couleurVoiture(String name) {
  final text = sansAccents(name);
  bool has(List<String> words) => words.any(text.contains);
  if (has(['blanc'])) return const Color(0xFFF4F1E6);
  if (has(['noir'])) return const Color(0xFF3A3F33);
  if (has(['gris', 'argent'])) return const Color(0xFFA7ABA0);
  if (has(['bleu'])) return const Color(0xFF4A7391);
  if (has(['vert'])) return TripsColors.moss;
  if (has(['jaune', 'dore', 'orange'])) return const Color(0xFFE0B23C);
  if (has(['marron', 'beige'])) return const Color(0xFFA8845A);
  return TripsColors.tomato;
}

enum GesteVoiture { garee, part, arrive }

/// La voiture du trajet, à sa couleur, devant sa ville. Elle est garée,
/// démarre ou arrive selon [geste].
class SceneVoiture extends StatefulWidget {
  const SceneVoiture({
    super.key,
    required this.couleur,
    required this.ville,
    this.geste = GesteVoiture.garee,
    this.passagers = 0,
    this.hauteur = 178,
  });

  final String couleur;
  final String ville;
  final GesteVoiture geste;

  /// Passagers à bord, en plus du conducteur.
  final int passagers;
  final double hauteur;

  @override
  State<SceneVoiture> createState() => _SceneVoitureState();
}

class _SceneVoitureState extends State<SceneVoiture>
    with SingleTickerProviderStateMixin {
  late final _move = AnimationController(
    vsync: this,
    duration: Duration(
      milliseconds: widget.geste == GesteVoiture.garee ? 1300 : 2400,
    ),
  );
  late final _car = PaperSprite(
    const Rect.fromLTWH(-140, -156, 290, 176),
    (canvas) => paintCar(
      canvas,
      body: couleurVoiture(widget.couleur),
      passengers: math.min(4, 1 + widget.passagers),
      wheels: false,
    ),
  );
  final _wheel = PaperSprite(
    const Rect.fromLTWH(-28, -28, 60, 60),
    (canvas) => paintWheel(canvas, Offset.zero, 22, 0),
  );
  PaperCity? _city;
  PaperSprite? _cityArt;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    final city = PaperCity.of(widget.ville);
    if (city == null) return;
    _city = city;
    _cityArt = PaperSprite(
      Rect.fromLTWH(
        -city.width / 2 - 30,
        -city.height - 40,
        city.width + 60,
        city.height + 60,
      ),
      (canvas) {
        final pen = PaperPen(canvas);
        for (final layer in city.layers) {
          layer(pen);
        }
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (reduceMotion(context)) {
      // À la fin du départ la voiture est hors champ : on la montre en route.
      _move.value = widget.geste == GesteVoiture.part ? .6 : 1;
    } else {
      _move.forward();
    }
  }

  @override
  void dispose() {
    _move.dispose();
    _car.dispose();
    _wheel.dispose();
    _cityArt?.dispose();
    super.dispose();
  }

  void _paint(Canvas canvas, Size size, double ratio) {
    final t = _move.value;
    final ground = size.height * .8;
    final s = size.height / 235;
    canvas
      ..save()
      ..drawRect(Offset.zero & size, Paint()..color = TripsColors.sage);

    final rise = spring(interval(t, 0, .42));
    void stand(double x, double scale, VoidCallback draw) {
      canvas
        ..save()
        ..translate(x, ground)
        ..scale(scale);
      popUp(canvas, rise, draw);
      canvas.restore();
    }

    if ((_city, _cityArt) case (final city?, final art?)) {
      final scale = math.min(
        size.width * .6 / city.width,
        ground * .84 / city.height,
      );
      stand(
        size.width * .67,
        scale,
        () => art.paint(canvas, scale: scale * ratio),
      );
    } else {
      stand(size.width * .84, s * .95, () => paintTree(canvas));
      stand(size.width * .68, s * 1.1, () => paintPalm(canvas));
    }
    canvas.drawRect(
      Rect.fromLTRB(0, ground, size.width, size.height),
      Paint()..color = TripsColors.forest,
    );
    final dash = Paint()
      ..color = TripsColors.paper
      ..strokeWidth = 2.6;
    final y = ground + (size.height - ground) * .68;
    for (var x = 8.0; x < size.width; x += 34) {
      canvas.drawLine(Offset(x, y), Offset(x + 17, y), dash);
    }

    final stop = math.max(150 * s, size.width * .27);
    final out = 170 * s;
    final moving = interval(t, .2, 1);
    final x = switch (widget.geste) {
      GesteVoiture.part =>
        stop + (size.width + out - stop) * Curves.easeInCubic.transform(moving),
      _ => -out + (stop + out) * Curves.easeOutCubic.transform(moving),
    };
    // Elle se cabre au démarrage et pique du nez à l'arrêt.
    final pitch = switch (widget.geste) {
      GesteVoiture.part => -.045 * math.sin(math.pi * interval(t, .18, .6)),
      _ => .035 * math.sin(math.pi * interval(t, .66, .98)),
    };
    canvas
      ..translate(x, ground + (size.height - ground) * .34)
      ..scale(s)
      ..save()
      ..translate(0, -22)
      ..rotate(pitch)
      ..translate(0, 22);
    _car.paint(canvas, scale: s * ratio);
    canvas.restore();
    for (final at in carWheels) {
      canvas
        ..save()
        ..translate(at, -22)
        ..rotate(x / s / 22);
      _wheel.paint(canvas, scale: s * ratio);
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  Widget build(BuildContext context) {
    final ratio = spriteRatio(context);
    return Semantics(
      image: true,
      label: 'Voiture ${widget.couleur.toLowerCase()} à ${widget.ville}',
      child: RepaintBoundary(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(TripsRadii.md),
          child: SizedBox(
            height: widget.hauteur,
            width: double.infinity,
            child: CustomPaint(
              painter: PaperPainter(
                repaint: _move,
                (canvas, size) => _paint(canvas, size, ratio),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Détail
// -----------------------------------------------------------------------------

/// La feuille de détail, commune au billet du passager et au trajet du
/// conducteur.
class DetailVoyage extends StatelessWidget {
  const DetailVoyage({
    super.key,
    required this.titre,
    required this.villes,
    required this.lieux,
    required this.donnees,
    this.trajet,
    this.personnes = const [],
    this.note,
    this.actions = const [],
  });

  final String titre;
  final (String, String) villes;
  final (String, String) lieux;

  /// Informations propres au rôle, avant celles de la voiture.
  final List<(IconData, String, String)> donnees;
  final Trajet? trajet;
  final List<Widget> personnes;
  final Widget? note;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final trip = trajet;
    final rows = [
      ...donnees,
      if (trip != null) ...[
        (
          Icons.directions_car_outlined,
          'Voiture',
          [
            trip.voiture,
            if (trip.couleur.isNotEmpty) trip.couleur.toLowerCase(),
          ].join(', '),
        ),
        if (trip.immatriculation.isNotEmpty)
          (Icons.pin_outlined, 'Immatriculation', trip.immatriculation),
        (Icons.payments_outlined, 'Paiement', trip.paiement),
      ],
    ];
    return CorpsFeuille(
      titre: titre,
      actions: actions,
      children: [
        if (trip != null) ...[
          SceneVoiture(
            couleur: trip.couleur,
            ville: villes.$1,
            passagers: trip.placesPrises,
          ),
          const SizedBox(height: 24),
        ],
        RouteThread(
          from: villes.$1,
          to: villes.$2,
          fromDetail: lieux.$1,
          toDetail: lieux.$2,
          size: 26,
        ),
        if (note case final note?) ...[const SizedBox(height: 20), note],
        const CutDivider(height: 40),
        Grille(
          min: 200,
          max: 2,
          gap: 6,
          children: [
            for (final (icon, label, value) in rows)
              Donnee(icone: icon, label: label, valeur: value),
          ],
        ),
        if (trip != null && trip.preferences.isNotEmpty) ...[
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final preference in trip.preferences)
                PaperTag(preference, hole: false),
            ],
          ),
        ],
        if (personnes.isNotEmpty) ...[
          const CutDivider(height: 40),
          Pile(espace: 14, children: personnes),
        ],
      ],
    );
  }
}
