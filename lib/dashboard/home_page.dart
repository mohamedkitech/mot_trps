import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/espace_membre.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/message_notifier.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/dashboard/app_drawer.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/feuille_coupee.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/papier/scenes.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/visiteur/accueil/recherche.dart';
import 'package:trips/widgets/avis.dart';
import 'package:trips/widgets/billets.dart';
import 'package:trips/widgets/ecrire.dart';
import 'package:trips/widgets/membre.dart';
import 'package:trips/widgets/navigation.dart';
import 'package:trips/widgets/notifications_messages.dart';
import 'package:trips/widgets/reserver.dart';
import 'package:trips/widgets/souhaits.dart';
import 'package:trips/widgets/trips_motion.dart';

/// L'accueil de la personne connectée : son prochain départ, ce qu'elle a à
/// faire, et les trajets qui partent bientôt. Tout est lu en direct.
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  @override
  void initState() {
    super.initState();
    EspaceMembre.instance
      ..ouvrirOffres()
      ..ouvrirVilles()
      ..ouvrirSouhaites();
  }

  void _go(String route) => allerA(context, route);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: TripsSession.instance,
    builder: (context, _) => SuiviEspace(
      builder: (context, espace) {
        final session = TripsSession.instance;
        final next = _ProchainDepart.de(espace);
        final evening = DateTime.now().hour >= 18 || DateTime.now().hour < 4;
        final hello = evening ? 'Bonsoir' : 'Bonjour';
        final wide = MediaQuery.sizeOf(context).width >= 900;
        final toRate = espace.avisADonner;
        final driving = [
          for (final trip in espace.trajets)
            if (trip.actif && trip.id != next?.trajet?.id) trip,
        ];
        final tickets = [
          for (final resa in espace.billets)
            if (resa.active && resa.id != next?.resa?.id) resa,
        ];
        final offers = [
          for (final trip in espace.offres)
            if (trip.conducteurId != espace.uid && trip.placesLibres > 0) trip,
        ];
        return PagePapier(
          route: dashboardRoute,
          nom: 'Accueil',
          espace: 52,
          entete: EnTetePage(
            titre: session.firstName.isEmpty
                ? '$hello.'
                : '$hello ${session.firstName}.',
            decor: Decor.accueil,
            texte: next == null
                ? 'Aucun départ prévu pour l’instant. Où va-t-on ?'
                : next.phrase,
            action: Wrap(
              spacing: 14,
              runSpacing: 12,
              children: [
                PaperButton(
                  label: 'Chercher un trajet',
                  icon: Icons.search_rounded,
                  large: wide,
                  onPressed: () => _go(rechercherRoute),
                ),
                PaperButton(
                  label: 'Publier un trajet',
                  icon: Icons.add_road_rounded,
                  tone: PaperTone.paper,
                  large: wide,
                  onPressed: () => _go(annonceRoute),
                ),
              ],
            ),
          ),
          children: [
            if (next != null) RevealOnScroll(child: _CarteDepart(next)),
            RevealOnScroll(child: _Recherche(espace: espace)),
            if (espace.souhaits.isNotEmpty) const MesSouhaits(),
            _Chiffres(espace: espace, onGo: _go),
            if (toRate.isNotEmpty)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TitreBloc(
                    'Comment s’est passé le voyage ?',
                    texte:
                        'Une note et deux mots suffisent. Ils aident les '
                        'prochains à choisir avec qui partir.',
                    taille: 34,
                  ),
                  const SizedBox(height: 20),
                  Grille(
                    max: 3,
                    children: [
                      for (final (i, avis) in toRate.take(3).indexed)
                        RevealOnScroll(
                          key: ValueKey(avis.cle),
                          delay: FadeSlideIn.stagger(i, stepMs: 110),
                          child: CarteANoter(avis),
                        ),
                    ],
                  ),
                ],
              ),
            if (driving.isNotEmpty || tickets.isNotEmpty)
              _Voyages(driving: driving, tickets: tickets, onGo: _go),
            DeuxColonnes(
              gauche: RevealOnScroll(child: _Messages(onGo: _go)),
              droite: RevealOnScroll(
                delay: const Duration(milliseconds: 120),
                child: _Reputation(espace: espace, onGo: _go),
              ),
            ),
            _Offres(offers: offers, espace: espace, onGo: _go),
            if (espace.souhaites.isNotEmpty)
              const TrajetsDemandes(max: 4, passager: true),
          ],
        );
      },
    ),
  );
}

// -----------------------------------------------------------------------------
// Prochain départ
// -----------------------------------------------------------------------------

/// Le premier voyage à venir, au volant ou en passager.
class _ProchainDepart {
  const _ProchainDepart._({this.trajet, this.resa, required this.enRoute});

  static _ProchainDepart? de(EspaceMembre espace) {
    final all = <_ProchainDepart>[
      for (final trip in espace.trajets)
        if (trip.actif && !trip.suspendu)
          _ProchainDepart._(trajet: trip, enRoute: trip.enRoute),
      for (final resa in espace.billets)
        if (resa.active)
          _ProchainDepart._(
            resa: resa,
            enRoute: espace.trajetDe(resa.trajetId)?.enRoute ?? false,
          ),
    ];
    // Un trajet en route passe devant ; sinon, le départ le plus proche. Un
    // vieux départ jamais commencé ne doit pas masquer le suivant.
    final now = DateTime.now().subtract(const Duration(hours: 12));
    final live =
        [
          for (final item in all)
            if (item.enRoute || (item.le != null && item.le!.isAfter(now)))
              item,
        ]..sort((a, b) {
          if (a.enRoute != b.enRoute) return a.enRoute ? -1 : 1;
          return (a.le ?? DateTime(2100)).compareTo(b.le ?? DateTime(2100));
        });
    return live.firstOrNull;
  }

  final Trajet? trajet;
  final Resa? resa;
  final bool enRoute;

  bool get conduit => trajet != null;
  DateTime? get le => trajet?.departLe ?? resa?.departLe;
  String get depart => trajet?.villeDepart ?? resa!.villeDepart;
  String get arrivee => trajet?.villeArrivee ?? resa!.villeArrivee;
  String get lieuDepart => trajet?.lieuDepart ?? resa!.lieuDepart;
  String get lieuArrivee => trajet?.lieuArrivee ?? resa!.lieuArrivee;
  String get quand => trajet?.quand ?? resa!.quand;

  String get phrase => enRoute
      ? 'Vous êtes en route vers $arrivee.'
      : '${conduit ? 'Vous conduisez' : 'Vous partez'} $quand, '
            'de $depart à $arrivee.';

  /// Où en sont les ciseaux : 0 deux jours avant, 1 à l'heure du départ.
  double get avancee {
    final at = le;
    if (enRoute) return 1;
    if (at == null) return 0;
    final left = at.difference(DateTime.now()).inMinutes;
    return (1 - left / (48 * 60)).clamp(.04, 1);
  }
}

/// Le temps qui reste avant le départ : une bande qu'on est en train de couper.
class _CarteDepart extends StatefulWidget {
  const _CarteDepart(this.depart);

  final _ProchainDepart depart;

  @override
  State<_CarteDepart> createState() => _CarteDepartState();
}

class _CarteDepartState extends State<_CarteDepart> {
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final depart = widget.depart;
    final compact = MediaQuery.sizeOf(context).width < 760;
    final at = depart.le;
    final countdown = depart.enRoute
        ? 'En route'
        : at == null
        ? 'Bientôt'
        : majuscule(dansCombien(at));
    const paper = TripsColors.paper;
    final time = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${depart.enRoute ? 'En ce moment' : 'Prochain départ'}, '
          '${depart.conduit ? 'au volant' : 'en passager'}',
          style: const TextStyle(
            color: TripsColors.sageLight,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            countdown,
            maxLines: 1,
            style: TripsType.display(
              compact ? 46 : 74,
              color: paper,
              height: .98,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          majuscule(depart.quand),
          style: const TextStyle(color: paper, fontSize: 17, height: 1.35),
        ),
      ],
    );
    final route = RouteThread(
      from: depart.depart,
      to: depart.arrivee,
      fromDetail: depart.lieuDepart,
      toDetail: depart.lieuArrivee,
      size: compact ? 24 : 30,
      ink: paper,
      mutedInk: TripsColors.sageLight,
    );
    return PaperSheet(
      color: TripsColors.forest,
      shadows: TripsShadows.lifted,
      seed: 11,
      padding: EdgeInsets.fromLTRB(
        compact ? 22 : 40,
        compact ? 26 : 38,
        compact ? 22 : 40,
        compact ? 22 : 30,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (compact) ...[
            time,
            const SizedBox(height: 24),
            route,
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(flex: 6, child: time),
                const SizedBox(width: 30),
                Expanded(flex: 5, child: route),
              ],
            ),
          SizedBox(height: compact ? 18 : 22),
          if (depart.enRoute)
            ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: ColoredBox(
                color: TripsColors.sageMist,
                child: RouteVivante(
                  hauteur: compact ? 62 : 78,
                  passagers: math.max(1, depart.trajet?.placesPrises ?? 1),
                ),
              ),
            )
          else
            _BandeCoupee(avancee: depart.avancee),
          SizedBox(height: compact ? 18 : 22),
          Wrap(
            spacing: 14,
            runSpacing: 12,
            children: [
              PaperButton(
                label: depart.conduit ? 'Ouvrir le trajet' : 'Voir mon billet',
                onPressed: () => allerA(
                  context,
                  depart.conduit ? trajetsRoute : reservationRoute,
                ),
              ),
              if (depart.resa case final resa?)
                PaperButton(
                  label: 'Écrire au conducteur',
                  icon: Icons.chat_bubble_outline_rounded,
                  tone: PaperTone.paper,
                  onPressed: () => unawaited(ecrire(context, resa)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// La bande de papier que les ciseaux coupent jusqu'à l'heure du départ. La
/// partie déjà coupée s'écarte.
class _BandeCoupee extends StatelessWidget {
  const _BandeCoupee({required this.avancee});

  final double avancee;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: 74,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: avancee),
        duration: reduceMotion(context)
            ? Duration.zero
            : const Duration(milliseconds: 2400),
        curve: Curves.easeInOutCubic,
        builder: (context, t, _) => CustomPaint(
          painter: PaperPainter((canvas, size) {
            final pen = PaperPen(canvas);
            final y = size.height / 2;
            final x = 26 + (size.width - 60) * t;
            const half = 17.0;
            // Les deux lèvres de la coupe s'ouvrent vers la gauche.
            Path lip(double side) => Path()
              ..moveTo(x, y)
              ..quadraticBezierTo(x * .5, y + side * 2, 0, y + side * 9)
              ..lineTo(0, y + side * (9 + half))
              ..quadraticBezierTo(
                x * .5,
                y + side * (half + 3),
                x,
                y + side * half,
              )
              ..close();
            pen
              ..piece(lip(-1), TripsColors.sageLight, lift: 3)
              ..piece(lip(1), TripsColors.sageLight, lift: 3)
              ..piece(
                cutPaperPath(
                  Rect.fromLTRB(x - .5, y - half, size.width, y + half),
                  seed: 4,
                  wobble: 1.2,
                ),
                TripsColors.sageLight,
                lift: 3,
              );
            paintCutLine(canvas, [
              Offset(x + 34, y),
              Offset(size.width - 12, y),
            ], opacity: .6);
            paintTravellingScissors(
              canvas,
              x: x,
              y: y,
              scale: .44,
              open: .1 + .55 * snip(x, bite: 52),
            );
          }, signature: t),
        ),
      ),
    ),
  );
}

// -----------------------------------------------------------------------------
// Recherche
// -----------------------------------------------------------------------------

class _Recherche extends StatelessWidget {
  const _Recherche({required this.espace});

  final EspaceMembre espace;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 860;
    final home = texteDe(TripsSession.instance.profile['city']);
    return PaperSheet(
      tape: true,
      seed: 3,
      padding: EdgeInsets.fromLTRB(
        compact ? 16 : 30,
        compact ? 26 : 30,
        compact ? 16 : 34,
        compact ? 18 : 30,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const TitreBloc('Où allez-vous ?', taille: 34),
          const SizedBox(height: 16),
          BilletRecherche(
            // La ville du profil arrive après le premier affichage.
            key: ValueKey((home, espace.villes.length)),
            stacked: compact,
            depart: home.isEmpty ? null : home,
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Chiffres
// -----------------------------------------------------------------------------

class _Chiffres extends StatelessWidget {
  const _Chiffres({required this.espace, required this.onGo});

  final EspaceMembre espace;
  final ValueChanged<String> onGo;

  @override
  Widget build(BuildContext context) {
    final done = espace.billets.where((resa) => resa.terminee).length;
    final driven = espace.trajets.where((trip) => trip.termine).length;
    final carried = espace.demandes
        .where((resa) => resa.terminee)
        .fold(0, (sum, resa) => sum + resa.places);
    return Grille(
      min: 150,
      gap: 16,
      egales: true,
      children: [
        for (final (i, stat) in [
          Statistique(
            valeur: done,
            label: done > 1 ? 'voyages en passager' : 'voyage en passager',
            icone: Icons.confirmation_number_outlined,
            seed: 3,
            onTap: () => onGo(reservationRoute),
          ),
          Statistique(
            valeur: driven,
            label: driven > 1 ? 'trajets conduits' : 'trajet conduit',
            icone: Icons.route_outlined,
            couleur: TripsColors.sageMist,
            seed: 8,
            onTap: () => onGo(trajetsRoute),
          ),
          Statistique(
            valeur: carried,
            label: carried > 1 ? 'passagers emmenés' : 'passager emmené',
            icone: Icons.group_outlined,
            couleur: TripsColors.kraftSoft,
            seed: 5,
            onTap: () => onGo(trajetsRoute),
          ),
          Statistique(
            valeur: espace.note,
            decimales: 1,
            vide: '–',
            label: espace.avisRecus.isEmpty
                ? 'pas encore d’avis'
                : 'sur 5, d’après ${pluriel(espace.avisRecus.length, 'avis', plusieurs: 'avis')}',
            icone: Icons.star_rounded,
            couleur: TripsColors.tomato,
            encre: TripsColors.card,
            seed: 12,
            onTap: () => onGo(profilRoute),
          ),
        ].indexed)
          RevealOnScroll(
            delay: FadeSlideIn.stagger(i, stepMs: 90),
            child: stat,
          ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Voyages à venir
// -----------------------------------------------------------------------------

class _Voyages extends StatelessWidget {
  const _Voyages({
    required this.driving,
    required this.tickets,
    required this.onGo,
  });

  final List<Trajet> driving;
  final List<Resa> tickets;
  final ValueChanged<String> onGo;

  @override
  Widget build(BuildContext context) {
    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TitreBloc(
          'Au volant',
          action: CutLink(
            label: 'Tous mes trajets',
            onTap: () => onGo(trajetsRoute),
          ),
        ),
        const SizedBox(height: 18),
        for (final (i, trip) in driving.take(2).indexed) ...[
          if (i > 0) const SizedBox(height: 20),
          RevealOnScroll(key: ValueKey(trip.id), child: FeuilleDeRoute(trip)),
        ],
      ],
    );
    final right = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TitreBloc(
          'En passager',
          action: CutLink(
            label: 'Toutes mes réservations',
            onTap: () => onGo(reservationRoute),
          ),
        ),
        const SizedBox(height: 18),
        for (final (i, resa) in tickets.take(2).indexed) ...[
          if (i > 0) const SizedBox(height: 20),
          RevealOnScroll(key: ValueKey(resa.id), child: BilletPassager(resa)),
        ],
      ],
    );
    if (driving.isEmpty) return right;
    if (tickets.isEmpty) return left;
    return DeuxColonnes(
      gauche: left,
      droite: right,
      flexGauche: 1,
      flexDroite: 1,
      gap: 34,
    );
  }
}

// -----------------------------------------------------------------------------
// Messages et réputation
// -----------------------------------------------------------------------------

class _Messages extends StatelessWidget {
  const _Messages({required this.onGo});

  final ValueChanged<String> onGo;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: MessageNotifier.instance,
    builder: (context, _) {
      final notifier = MessageNotifier.instance;
      final items = notifier.conversations.take(4).toList();
      return PaperSheet(
        seed: 6,
        padding: const EdgeInsets.fromLTRB(14, 24, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Text('Messages', style: TripsType.display(30)),
                        if (notifier.unread > 0) ...[
                          const SizedBox(width: 12),
                          PaperCount(notifier.unread),
                        ],
                      ],
                    ),
                  ),
                  if (items.isNotEmpty)
                    CutLink(
                      label: 'Tout voir',
                      onTap: () => onGo(messagesRoute),
                    ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: CutDivider(height: 24),
            ),
            if (notifier.failed)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  'Les conversations ne répondent pas pour l’instant.',
                  style: TextStyle(color: TripsColors.muted, fontSize: 16),
                ),
              )
            else if (!notifier.loaded)
              const Padding(
                padding: EdgeInsets.all(30),
                child: Center(child: PaperLoader()),
              )
            else if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(12, 4, 12, 18),
                child: Text(
                  'Rien pour l’instant. Dès qu’une place est réservée, '
                  'conducteur et passager peuvent s’écrire ici.',
                  style: TextStyle(
                    color: TripsColors.muted,
                    fontSize: 16,
                    height: 1.5,
                  ),
                ),
              )
            else
              for (final item in items)
                ConversationTile(
                  item,
                  onTap: () => unawaited(ouvrirConversation(item)),
                ),
          ],
        ),
      );
    },
  );
}

class _Reputation extends StatelessWidget {
  const _Reputation({required this.espace, required this.onGo});

  final EspaceMembre espace;
  final ValueChanged<String> onGo;

  @override
  Widget build(BuildContext context) {
    final reviews = espace.avisRecus;
    final latest = reviews.where((avis) => avis.commentaire.isNotEmpty);
    return PaperSheet(
      color: TripsColors.sageMist,
      seed: 9,
      pin: true,
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('On dit de vous', style: TripsType.display(30)),
          const SizedBox(height: 18),
          if (reviews.isEmpty)
            const Text(
              'Vos conducteurs et vos passagers pourront vous noter après '
              'chaque voyage. Leurs avis apparaîtront ici.',
              style: TextStyle(
                color: TripsColors.inkSoft,
                fontSize: 16,
                height: 1.5,
              ),
            )
          else ...[
            BilanAvis(reviews, compact: true),
            if (latest.firstOrNull case final avis?) ...[
              const SizedBox(height: 22),
              CarteAvis(avis, plat: true),
            ],
            const SizedBox(height: 18),
            Align(
              alignment: Alignment.centerLeft,
              child: CutLink(
                label: 'Lire tous mes avis',
                onTap: () => onGo(profilRoute),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Offres
// -----------------------------------------------------------------------------

class _Offres extends StatelessWidget {
  const _Offres({
    required this.offers,
    required this.espace,
    required this.onGo,
  });

  final List<Trajet> offers;
  final EspaceMembre espace;
  final ValueChanged<String> onGo;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TitreBloc(
        'Ils partent bientôt',
        texte: offers.isEmpty
            ? null
            : '${pluriel(offers.length, 'trajet', plusieurs: 'trajets')} avec '
                  'des places libres en ce moment.',
        taille: 34,
        action: offers.isEmpty
            ? null
            : PaperButton(
                label: 'Tous les trajets',
                tone: PaperTone.paper,
                trailingIcon: Icons.arrow_forward_rounded,
                onPressed: () => onGo(rechercherRoute),
              ),
      ),
      const SizedBox(height: 22),
      if (espace.erreur(Flux.offres) != null)
        const EtatErreur(
          'Les trajets n’ont pas pu être lus. Vérifiez votre connexion, ils '
          'reviendront tout seuls.',
        )
      else if (!espace.charge(Flux.offres))
        const Chargement(nombre: 2, hauteur: 190)
      else if (offers.isEmpty)
        EtatVide(
          titre: 'La route est libre',
          texte:
              'Aucun trajet n’est publié pour les prochains jours. Vous '
              'partez quelque part ? Emmenez du monde.',
          action: PaperButton(
            label: 'Publier un trajet',
            onPressed: () => onGo(annonceRoute),
          ),
        )
      else
        Grille(
          min: 340,
          max: 3,
          gap: 26,
          children: [
            for (final (i, trip) in offers.take(3).indexed)
              RevealOnScroll(
                key: ValueKey(trip.id),
                delay: FadeSlideIn.stagger(i, stepMs: 110),
                child: BilletOffre(
                  trip,
                  onReserver: () => unawaited(reserverTrajet(context, trip)),
                ),
              ),
          ],
        ),
    ],
  );
}
