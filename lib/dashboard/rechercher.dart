import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/apres_connexion.dart';
import 'package:trips/controller/espace_membre.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/recherche_en_attente.dart';
import 'package:trips/dashboard/app_drawer.dart';
import 'package:trips/dashboard/recherche/billet_recherche.dart';
import 'package:trips/dashboard/recherche/detail.dart';
import 'package:trips/dashboard/recherche/ephemeride.dart';
import 'package:trips/dashboard/recherche/filtre.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/defilement.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/papier/scenes.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/billets.dart';
import 'package:trips/widgets/connexion_requise.dart';
import 'package:trips/widgets/membre.dart';
import 'package:trips/widgets/navigation.dart';
import 'package:trips/widgets/reserver.dart';
import 'package:trips/widgets/souhaits.dart';
import 'package:trips/widgets/trips_motion.dart';

/// Chercher un trajet : un billet à remplir, une éphéméride, et les offres qui
/// changent à chaque réponse.
class Rechercher extends StatefulWidget {
  const Rechercher({super.key});

  @override
  State<Rechercher> createState() => _RechercherState();
}

class _RechercherState extends State<Rechercher> {
  static const _page = 12;

  final _scroll = SmoothScrollController();
  final _resultsKey = GlobalKey();
  final _minPrice = TextEditingController();
  final _maxPrice = TextEditingController();

  Filtre _filter = const Filtre();
  bool _drawerOpen = false;
  int _shown = _page;

  /// Le trajet dont la réservation est ouverte.
  String? _booking;

  /// Le trajet choisi avant de se connecter : il se rouvre dès qu'il est lu.
  String? _toOpen;

  @override
  void initState() {
    super.initState();
    EspaceMembre.instance
      ..ouvrirOffres()
      ..ouvrirVilles()
      ..ouvrirSouhaites();
    final resumed = EspaceMembre.instance.visiteur
        ? null
        : ApresConnexion.prendre<RechercheInterrompue>();
    _toOpen = resumed?.trajetId;
    if ((resumed?.recherche ?? RechercheEnAttente.prendre())
        case final asked?) {
      _filter = Filtre.de(asked);
    }
    // Un lien reçu sur WhatsApp ouvre la recherche déjà remplie.
    final link = RechercheEnAttente.duLien(
      WidgetsBinding.instance.platformDispatcher.defaultRouteName,
    );
    if (link != null && !_filter.actif) {
      _filter = Filtre.de(link.recherche);
      _toOpen ??= link.trajetId;
    }
    RechercheEnAttente.signal.addListener(_onAsked);
  }

  @override
  void dispose() {
    RechercheEnAttente.signal.removeListener(_onAsked);
    _scroll.dispose();
    _minPrice.dispose();
    _maxPrice.dispose();
    super.dispose();
  }

  /// Une recherche lancée depuis une autre page alors que celle-ci est ouverte.
  void _onAsked() {
    if (RechercheEnAttente.enAttente == null) return;
    // On ne reprend pas la demande pendant qu'elle prévient ses abonnés.
    scheduleMicrotask(() {
      final asked = RechercheEnAttente.prendre();
      if (asked == null || !mounted) return;
      _minPrice.clear();
      _maxPrice.clear();
      _change(Filtre.de(asked));
    });
  }

  void _change(Filtre filter) => setState(() {
    _filter = filter;
    _shown = _page;
  });

  void _clear() {
    _minPrice.clear();
    _maxPrice.clear();
    _change(Filtre(tri: _filter.tri));
  }

  void _toResults() {
    final target = _resultsKey.currentContext;
    if (target == null) return;
    unawaited(
      Scrollable.ensureVisible(
        target,
        duration: reduceMotion(context)
            ? Duration.zero
            : const Duration(milliseconds: 700),
        curve: Curves.easeInOutCubic,
      ),
    );
  }

  Future<void> _book(Trajet trip, int seats) async {
    setState(() => _booking = trip.id);
    try {
      await reserverTrajet(context, trip, places: seats);
    } finally {
      if (mounted) setState(() => _booking = null);
    }
  }

  /// Rouvre le trajet qu'un visiteur allait réserver.
  void _resume(List<Trajet> offers) {
    final id = _toOpen;
    if (id == null) return;
    _toOpen = null;
    final trip = offers.where((trip) => trip.id == id).firstOrNull;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (trip == null) {
        annoncer(
          context,
          'Le trajet que vous aviez choisi n’est plus en ligne.',
          erreur: true,
        );
        return;
      }
      unawaited(montrerDetailTrajet(context, trip, places: _filter.places));
    });
  }

  @override
  Widget build(BuildContext context) => SuiviEspace(
    builder: (context, espace) {
      final offers = espace.offres;
      final error = espace.erreur(Flux.offres);
      final loading = !espace.charge(Flux.offres) && error == null;
      final closed = espace.visiteur && _refused(error);
      if (espace.charge(Flux.offres)) _resume(offers);
      final results = _filter.appliquer(offers);
      final departures = <String, int>{};
      final names = <String, String>{
        for (final city in espace.villes) city.cle: city.nom,
      };
      for (final trip in offers) {
        final key = sansAccents(trip.villeDepart);
        departures[key] = (departures[key] ?? 0) + 1;
        names
          ..putIfAbsent(key, () => trip.villeDepart)
          ..putIfAbsent(
            sansAccents(trip.villeArrivee),
            () => trip.villeArrivee,
          );
      }
      // Une recherche venue d'ailleurs reprend l'orthographe du site.
      String known(String city) => names[sansAccents(city)] ?? city;
      _filter = _filter.avec(
        depart: known(_filter.depart),
        arrivee: known(_filter.arrivee),
      );
      final keys = names.keys.toList()..sort();
      final byDay = <DateTime, int>{};
      for (final trip in offers) {
        final date = trip.departLe;
        if (date == null || !_filter.accepte(trip, toutesDates: true)) continue;
        final day = DateUtils.dateOnly(date);
        byDay[day] = (byDay[day] ?? 0) + 1;
      }
      return PagePapier(
        route: rechercherRoute,
        nom: 'Rechercher',
        publique: true,
        controller: _scroll,
        entete: const EnTetePage(
          titre: 'Où allez-vous ?',
          texte:
              'Choisissez un trajet, réservez votre place et retrouvez '
              'le conducteur au point de départ.',
          decor: Decor.recherche,
        ),
        children: [
          BilletRechercheDirecte(
            filtre: _filter,
            villes: [for (final key in keys) names[key]!],
            departs: departures,
            resultats: loading || closed ? null : results.length,
            onChanged: _change,
            onVoir: _toResults,
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TitreBloc(
                'Choisissez votre jour',
                taille: 26,
                action: _filter.date == null
                    ? null
                    : CutLink(
                        label: 'Voir tous les jours',
                        onTap: () => _change(_filter.avec(date: () => null)),
                      ),
              ),
              const SizedBox(height: 16),
              Ephemeride(
                comptes: byDay,
                choisi: _filter.date == null
                    ? null
                    : DateUtils.dateOnly(_filter.date!),
                onChoisir: (day) => _change(_filter.avec(date: () => day)),
              ),
            ],
          ),
          KeyedSubtree(
            key: _resultsKey,
            child: closed
                ? _closed()
                : _toolbar(loading ? null : results.length),
          ),
          if (closed)
            const SizedBox.shrink()
          else if (error != null)
            EtatErreur(
              'Les trajets ne se chargent pas. Vérifiez votre connexion, puis réessayez.',
              reessayer: EspaceMembre.instance.reessayer,
            )
          else if (loading)
            const Chargement(hauteur: 210, label: 'Recherche des trajets')
          else if (results.isEmpty)
            _nothing(offers)
          else
            _tickets(results),
          if (!closed && results.isNotEmpty)
            CutLink(
              label:
                  'Aucun horaire ne vous va ? Enregistrez un trajet souhaité',
              icon: Icons.bookmark_add_outlined,
              onTap: _wish,
            ),
          if (espace.souhaits.isNotEmpty) const MesSouhaits(),
          if (espace.souhaites.isNotEmpty)
            const TrajetsDemandes(passager: true),
        ],
      );
    },
  );

  /// Garde cette recherche : les conducteurs verront la demande.
  Future<void> _wish() => souhaiterTrajet(
    context,
    depart: _filter.depart,
    arrivee: _filter.arrivee,
    date: _filter.date,
    places: _filter.places,
  );

  static bool _refused(Object? error) =>
      error is FirebaseException && error.code == 'permission-denied';

  /// La base ne montre pas encore les trajets aux visiteurs.
  Widget _closed() => EtatVide(
    titre: 'Connectez-vous pour voir les trajets',
    texte: 'Votre recherche est gardée : vous la retrouvez une fois connecté.',
    action: PaperButton(
      label: 'Continuer',
      onPressed: () => demanderConnexion(
        context,
        titre: 'Connectez-vous pour voir les trajets',
        texte: 'Le compte est gratuit.',
        suite: RechercheInterrompue(
          RechercheEnAttente(
            depart: _filter.depart,
            arrivee: _filter.arrivee,
            date: _filter.date,
            places: _filter.places,
          ),
        ),
      ),
    ),
  );

  Widget _toolbar(int? count) {
    final extra = _filter.enPlus;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 22,
          runSpacing: 16,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(switch (count) {
                null => 'Recherche des trajets',
                0 => 'Aucun trajet trouvé',
                final count => pluriel(
                  count,
                  'trajet trouvé',
                  plusieurs: 'trajets trouvés',
                ),
              }, style: TripsType.display(30, height: 1.05)),
            ),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                PaperChoice(
                  label: 'Par heure',
                  selected: _filter.tri == TriTrajets.heure,
                  onTap: () => _change(_filter.avec(tri: TriTrajets.heure)),
                ),
                PaperChoice(
                  label: 'Par prix',
                  selected: _filter.tri == TriTrajets.prix,
                  onTap: () => _change(_filter.avec(tri: TriTrajets.prix)),
                ),
                PaperChoice(
                  label: 'Filtres',
                  icon: Icons.tune_rounded,
                  selected: _drawerOpen,
                  compte: extra == 0 ? null : extra,
                  onTap: () => setState(() => _drawerOpen = !_drawerOpen),
                ),
                if (_filter.actif)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: CutLink(
                      label: 'Tout effacer',
                      icon: Icons.close_rounded,
                      onTap: _clear,
                    ),
                  ),
              ],
            ),
          ],
        ),
        AnimatedSize(
          duration: reduceMotion(context)
              ? Duration.zero
              : TripsDurations.medium,
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _drawerOpen
              ? Padding(
                  padding: const EdgeInsets.only(top: 18, bottom: 6),
                  child: _filters(),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }

  Widget _filters() {
    Widget price(
      String label,
      TextEditingController controller,
      ValueChanged<num?> onChanged,
    ) => TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(7),
      ],
      decoration: InputDecoration(
        labelText: label,
        suffixText: 'FCFA',
        errorText: _filter.prixImpossible && controller == _maxPrice
            ? 'Plus petit que le minimum'
            : null,
      ),
      onChanged: (text) => onChanged(int.tryParse(text)),
    );
    final prices = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: price(
            'Prix minimum',
            _minPrice,
            (value) => _change(_filter.avec(prixMin: () => value)),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: price(
            'Prix maximum',
            _maxPrice,
            (value) => _change(_filter.avec(prixMax: () => value)),
          ),
        ),
      ],
    );
    const label = TextStyle(
      color: TripsColors.ink,
      fontSize: 16,
      fontWeight: FontWeight.w700,
    );
    return PaperSheet(
      color: TripsColors.paper,
      seed: 12,
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Prix par place', style: label),
          const SizedBox(height: 12),
          prices,
        ],
      ),
    );
  }

  Widget _ticket(Trajet trip, int index, {int? seats}) {
    final asked = seats ?? _filter.places;
    return FadeSlideIn(
      key: ValueKey(trip.id),
      delay: FadeSlideIn.stagger(index, stepMs: 60),
      child: BilletOffre(
        trip,
        places: asked,
        enCours: _booking == trip.id,
        onReserver: _booking != null ? null : () => _book(trip, asked),
        onDetails: () => montrerDetailTrajet(context, trip, places: asked),
      ),
    );
  }

  Widget _tickets(List<Trajet> results) {
    final rest = results.length - _shown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, trip) in results.take(_shown).indexed)
          Padding(
            key: ValueKey(trip.id),
            padding: EdgeInsets.only(top: i == 0 ? 0 : 22),
            child: _ticket(trip, i % _page),
          ),
        if (rest > 0) ...[
          const SizedBox(height: 28),
          Center(
            child: PaperButton(
              label: rest > 1
                  ? 'Voir les $rest autres trajets'
                  : 'Voir le dernier trajet',
              tone: PaperTone.paper,
              onPressed: () => setState(() => _shown += _page),
            ),
          ),
        ],
      ],
    );
  }

  /// Un bouton, et sous lui la personne à qui il s'adresse.
  Widget _forWhom(String who, Widget button) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      button,
      const SizedBox(height: 8),
      Text(
        who,
        style: const TextStyle(
          color: TripsColors.inkSoft,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );

  Widget _nothing(List<Trajet> offers) {
    if (offers.isEmpty) {
      return EtatVide(
        titre: 'Aucun trajet en ligne',
        texte:
            'Personne n’a encore publié de départ. Dites où vous voulez aller : '
            'les conducteurs verront votre demande.',
        action: Wrap(
          spacing: 18,
          runSpacing: 20,
          alignment: WrapAlignment.center,
          children: [
            _forWhom(
              'Vous êtes passager',
              PaperButton(
                label: 'Enregistrer un trajet souhaité',
                icon: Icons.bookmark_add_outlined,
                onPressed: _wish,
              ),
            ),
            _forWhom(
              'Vous êtes conducteur',
              PaperButton(
                label: 'Proposer un trajet',
                icon: Icons.directions_car_outlined,
                tone: PaperTone.paper,
                onPressed: () => allerA(context, annonceRoute),
              ),
            ),
          ],
        ),
      );
    }
    final f = _filter;
    final wanted = [
      if (f.depart.isNotEmpty) deVille(f.depart),
      if (f.arrivee.isNotEmpty) 'vers ${f.arrivee}',
      if (f.date != null) jourRelatif(f.date),
      if (f.places > 1) 'avec ${f.places} places',
    ].join(' ');
    final nearest = f.proches(offers);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EtatVide(
          titre: 'Pas de trajet pour cette recherche',
          texte: [
            if (f.prixImpossible)
              'Le prix maximum est plus petit que le prix minimum.'
            else if (wanted.isEmpty)
              'Aucune offre ne correspond à vos filtres.'
            else
              'Personne ne part $wanted pour le moment.',
            if (nearest.isNotEmpty) 'Voici ce qui s’en approche le plus.',
          ].join(' '),
          action: Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.center,
            children: [
              PaperButton(
                label: 'Enregistrer ce trajet souhaité',
                icon: Icons.bookmark_add_outlined,
                onPressed: _wish,
              ),
              PaperButton(
                label: 'Tout effacer',
                tone: PaperTone.paper,
                onPressed: _clear,
              ),
            ],
          ),
        ),
        for (final group in nearest) ...[
          const SizedBox(height: 34),
          TitreBloc(group.raison, taille: 26),
          const SizedBox(height: 16),
          for (final (i, trip) in group.trajets.indexed)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 20),
              child: _ticket(
                trip,
                i,
                seats: trip.placesLibres < f.places ? 1 : f.places,
              ),
            ),
        ],
      ],
    );
  }
}
