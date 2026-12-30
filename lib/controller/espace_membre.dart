import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:trips/controller/avis_service.dart';
import 'package:trips/controller/base.dart';
import 'package:trips/controller/embarquement_service.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/plafonds.dart';
import 'package:trips/controller/session.dart';

/// Les listes suivies en direct pour le compte connecté.
enum Flux {
  /// Les trajets que je conduis.
  trajets,

  /// Les places que j'ai réservées.
  billets,

  /// Les réservations faites sur mes trajets.
  demandes,

  /// Les avis qu'on m'a laissés.
  avisRecus,

  /// Les avis que j'ai laissés.
  avisDonnes,

  /// Toutes les annonces : la recherche.
  offres,

  /// Mes voitures.
  vehicules,

  /// Les villes desservies et leurs points de rendez-vous.
  villes,

  /// Les réglages publics : le barème des prix maximum.
  parametres,

  /// Les trajets que je souhaite.
  souhaits,

  /// Les places demandées par tous, par trajet et par jour.
  souhaites,
}

/// Tout ce que le compte connecté voit de ses voyages, en direct. Les pages
/// lisent ici plutôt que d'ouvrir chacune leurs propres écoutes : passer de
/// l'une à l'autre est immédiat et les chiffres sont les mêmes partout.
///
/// Un visiteur sans compte y trouve les trajets en ligne, les villes et les
/// prix maximum. Il les lit dans la vitrine : des copies sans donnée
/// personnelle, tenues à jour par `functions/vitrine.js`.
class EspaceMembre extends ChangeNotifier {
  EspaceMembre._() {
    TripsSession.instance.addListener(_onSession);
    _onSession();
  }

  static final EspaceMembre instance = EspaceMembre._();

  final _listeners = <StreamSubscription<Object?>>[];
  final _docs = <Flux, List<DocumentSnapshot<Map<String, dynamic>>>>{};
  final _errors = <Flux, Object>{};
  final _members = <String, Membre>{};
  final _trips = <String, Trajet>{};
  final _watched = <String>{};
  String _uid = '';
  bool _offersOpen = false;
  bool _offersWanted = false;
  bool _citiesOpen = false;
  bool _citiesWanted = false;
  bool _wishesOpen = false;
  bool _wishesWanted = false;
  bool _planned = false;
  Timer? _clock;

  /// Les villes et le barème de la vitrine, pour un visiteur.
  List<Ville>? _publicCities;
  Bareme? _publicBareme;

  String get uid => _uid;

  /// Personne n'est connecté.
  bool get visiteur => _uid.isEmpty;

  /// Ce trajet est celui de la personne connectée.
  bool estLeMien(Trajet trip) => !visiteur && trip.conducteurId == _uid;

  /// On sait qui regarde, et la base répond.
  bool get _ready =>
      !visiteur || (Base.disponible && TripsSession.instance.restauree);

  void _onSession() {
    final uid = TripsSession.instance.uid;
    if (uid != _uid) {
      _uid = uid;
      _close();
      if (uid.isNotEmpty) _open(uid);
      _announce();
    }
    _openWanted();
  }

  /// Ouvre les listes demandées avant de savoir qui regarde.
  void _openWanted() {
    if (_offersWanted) ouvrirOffres();
    if (_citiesWanted) ouvrirVilles();
    if (_wishesWanted) ouvrirSouhaites();
  }

  /// Oublie tout, pour qu'un test ne lise pas la base du précédent.
  @visibleForTesting
  void recommencer() {
    _offersWanted = false;
    _citiesWanted = false;
    _wishesWanted = false;
    _close();
  }

  void _close() {
    for (final listener in _listeners) {
      unawaited(listener.cancel());
    }
    _listeners.clear();
    _clock?.cancel();
    _clock = null;
    _docs.clear();
    _errors.clear();
    _members.clear();
    _trips.clear();
    _watched.clear();
    _cache.clear();
    _publicCities = null;
    _publicBareme = null;
    _offersOpen = false;
    _citiesOpen = false;
    _wishesOpen = false;
    _codes.clear();
  }

  void _open(String uid) {
    final base = Base.firestore;
    void follow(Flux flux, String collection, String field) =>
        _follow(flux, base.collection(collection).where(field, isEqualTo: uid));
    follow(Flux.trajets, 'annonces', 'id_conducteur');
    follow(Flux.billets, 'reservations', 'id_passager');
    follow(Flux.demandes, 'reservations', 'id_conducteur');
    follow(Flux.avisRecus, 'avis', 'cible_id');
    follow(Flux.avisDonnes, 'avis', 'auteur_id');
    follow(Flux.vehicules, 'voitures', 'id_utilisateur');
    follow(Flux.souhaits, 'souhaits', 'id_membre');
    // Un départ passé change l'état d'une annonce sans écriture en base.
    _clock = Timer.periodic(const Duration(seconds: 30), (_) => _announce());
  }

  /// Reprend toutes les lectures après une coupure.
  void reessayer() {
    _close();
    if (!visiteur) _open(_uid);
    _openWanted();
    _announce();
  }

  void _follow(Flux flux, Query<Map<String, dynamic>> query) {
    final owner = _uid;
    _listeners.add(
      query.snapshots().listen(
        (snapshot) {
          if (owner != _uid) return;
          _docs[flux] = snapshot.docs;
          _errors.remove(flux);
          // Les listes déjà calculées datent d'avant cette lecture.
          _cache.clear();
          if (flux == Flux.billets) _watchBookedTrips();
          _announce();
        },
        onError: (Object error) {
          if (owner != _uid) return;
          debugPrint('${flux.name} indisponible : $error');
          _errors[flux] = error;
          _announce();
        },
      ),
    );
  }

  /// Un passager a besoin de l'état du trajet lui-même : la voiture, le
  /// conducteur, et s'il est en route.
  void _watchBookedTrips() {
    final owner = _uid;
    for (final resa in billets) {
      final id = resa.trajetId;
      if (id.isEmpty || !_watched.add(id)) continue;
      _listeners.add(
        Base.firestore.collection('annonces').doc(id).snapshots().listen(
          (snapshot) {
            if (owner != _uid || !snapshot.exists) return;
            _trips[id] = Trajet.du(snapshot);
            _announce();
          },
          onError: (Object error) =>
              debugPrint('Trajet $id indisponible : $error'),
        ),
      );
    }
  }

  // Plusieurs listes arrivent souvent dans la même image : une annonce suffit.
  void _announce() {
    _cache.clear();
    if (_planned) return;
    _planned = true;
    scheduleMicrotask(() {
      _planned = false;
      notifyListeners();
    });
  }

  // ---------------------------------------------------------------------------
  // Lectures
  // ---------------------------------------------------------------------------

  final _cache = <Object, Object>{};

  T _memo<T extends Object>(Object key, T Function() read) =>
      (_cache[key] ??= read()) as T;

  List<DocumentSnapshot<Map<String, dynamic>>> _read(Flux flux) =>
      _docs[flux] ?? const [];

  /// La liste est arrivée au moins une fois.
  bool charge(Flux flux) =>
      _docs.containsKey(flux) ||
      (flux == Flux.villes && _publicCities != null) ||
      (flux == Flux.parametres && _publicBareme != null);
  Object? erreur(Flux flux) => _errors[flux];

  static int _byDeparture(DateTime? a, DateTime? b) =>
      (a ?? DateTime(2100)).compareTo(b ?? DateTime(2100));

  List<Trajet> get trajets => _memo(
    Flux.trajets,
    () =>
        [for (final doc in _read(Flux.trajets)) Trajet.du(doc)]
          ..sort((a, b) => _byDeparture(a.departLe, b.departLe)),
  );

  List<Resa> get billets => _memo(
    Flux.billets,
    () =>
        [for (final doc in _read(Flux.billets)) Resa.du(doc)]
          ..sort((a, b) => _byDeparture(a.departLe, b.departLe)),
  );

  List<Resa> get demandes => _memo(
    Flux.demandes,
    () => [for (final doc in _read(Flux.demandes)) Resa.du(doc)]
      ..sort(
        (a, b) => (b.faiteLe ?? DateTime.now()).compareTo(
          a.faiteLe ?? DateTime.now(),
        ),
      ),
  );

  List<Avis> get avisRecus =>
      _memo(Flux.avisRecus, () => _reviews(Flux.avisRecus));

  List<Avis> get avisDonnes =>
      _memo(Flux.avisDonnes, () => _reviews(Flux.avisDonnes));

  List<Avis> _reviews(Flux flux) => [
    for (final doc in _read(flux)) Avis.du(doc),
  ]..sort((a, b) => (b.le ?? DateTime.now()).compareTo(a.le ?? DateTime.now()));

  List<Vehicule> get vehicules => _memo(
    Flux.vehicules,
    () => [for (final doc in _read(Flux.vehicules)) Vehicule.du(doc)],
  );

  /// Commence à suivre toutes les annonces. À appeler par les pages qui
  /// montrent la recherche.
  void ouvrirOffres() {
    // Retenu si la session n'est pas encore là : la page peut s'afficher
    // avant que Firebase ait retrouvé la personne connectée.
    _offersWanted = true;
    if (_offersOpen || !_ready) return;
    _offersOpen = true;
    // Seuls les départs à venir : sans ce filtre, chaque visite téléchargerait
    // tout l'historique des annonces, qui grossit chaque jour.
    _follow(
      Flux.offres,
      Base.firestore
          .collection(visiteur ? 'offres_publiques' : 'annonces')
          .where('ville_depart.depart_at', isGreaterThan: Timestamp.now()),
    );
  }

  /// Les annonces encore réservables, les plus proches d'abord.
  List<Trajet> get offres => _memo(
    Flux.offres,
    () =>
        [
          for (final doc in _read(Flux.offres))
            if (Trajet.du(doc) case final trip when trip.enLigne) trip,
        ]..sort((a, b) {
          final order = _byDeparture(a.departLe, b.departLe);
          return order != 0 ? order : a.prix.compareTo(b.prix);
        }),
  );

  /// Commence à suivre les trajets que les passagers demandent.
  void ouvrirSouhaites() {
    _wishesWanted = true;
    if (_wishesOpen || !_ready) return;
    _wishesOpen = true;
    _follow(
      Flux.souhaites,
      Base.firestore
          .collection('trajets_souhaites')
          .where(
            'le',
            isGreaterThanOrEqualTo: Timestamp.fromDate(jourUtc(DateTime.now())),
          )
          .orderBy('le')
          .limit(200),
    );
  }

  /// Les trajets demandés à partir d'aujourd'hui : les plus attendus d'abord.
  List<TrajetSouhaite> get souhaites => _memo(
    Flux.souhaites,
    () =>
        [
          for (final doc in _read(Flux.souhaites))
            if (TrajetSouhaite.du(doc) case final wish
                when wish.nombre > 0 && !wish.passe)
              wish,
        ]..sort((a, b) {
          final order = b.nombre.compareTo(a.nombre);
          return order != 0 ? order : _byDeparture(a.jour, b.jour);
        }),
  );

  /// Mes trajets souhaités encore à venir, les plus proches d'abord.
  List<Souhait> get souhaits => _memo(
    Flux.souhaits,
    () => [
      for (final doc in _read(Flux.souhaits))
        if (Souhait.du(doc) case final wish when !wish.passe) wish,
    ]..sort((a, b) => _byDeparture(a.jour, b.jour)),
  );

  /// Les annonces qui répondent à un de mes souhaits.
  List<Trajet> offresPour(Souhait wish) => [
    for (final trip in offres)
      if (wish.correspond(trip) &&
          trip.placesLibres >= wish.places &&
          !estLeMien(trip))
        trip,
  ];

  final _codes = <String, Future<String>>{};

  /// Le code d'embarquement d'un de mes billets, lu une fois.
  Future<String> codeDe(String resaId) =>
      _codes[resaId] ??= EmbarquementService()
          .codeDuPassager(resaId)
          .onError<Object>((error, stack) {
            // La prochaine ouverture du billet essaiera de nouveau.
            unawaited(_codes.remove(resaId));
            Error.throwWithStackTrace(error, stack);
          });

  /// Commence à suivre les villes. À appeler par les pages qui les proposent.
  void ouvrirVilles() {
    _citiesWanted = true;
    if (_citiesOpen || !_ready) return;
    _citiesOpen = true;
    if (visiteur) {
      _followShowcase('villes', (data) {
        _publicCities = [
          if (data['villes'] case final List<dynamic> cities)
            for (final city in cities) Ville('', carteDe(city)),
        ];
      });
      _followShowcase('bareme', (data) => _publicBareme = Bareme.depuis(data));
      return;
    }
    _follow(Flux.villes, Base.firestore.collection('villes'));
    _follow(Flux.parametres, Base.firestore.collection('parametres'));
  }

  /// Suit un document de la vitrine. S'il manque ou ne se lit pas, l'appli se
  /// sert des villes et des prix qu'elle transporte.
  void _followShowcase(
    String document,
    void Function(Map<String, dynamic> data) read,
  ) {
    _listeners.add(
      Base.firestore
          .collection('vitrine')
          .doc(document)
          .snapshots()
          .listen(
            (snapshot) {
              if (!visiteur) return;
              final data = snapshot.data();
              if (data == null) {
                unawaited(_useBundled());
                return;
              }
              read(data);
              _announce();
            },
            onError: (Object error) {
              debugPrint('Vitrine $document indisponible : $error');
              unawaited(_useBundled());
            },
          ),
    );
  }

  Future<void> _useBundled() async {
    final start = await DepartBareme.lire();
    if (!visiteur || !_citiesOpen) return;
    _publicCities ??= [
      for (final place in start.lieux)
        Ville('', {'nom_ville': place.nom, 'lieux_ville': place.lieux}),
    ];
    if (_publicBareme == null) {
      final bareme = start.bareme.copie();
      _publicBareme = bareme..plafonds = bareme.toutCalculer();
    }
    _announce();
  }

  /// Les prix maximum, ou `null` tant que l'équipe ne les a pas installés.
  Bareme? get bareme =>
      _publicBareme ??
      _memo<List<Bareme>>(Flux.parametres, () {
        for (final doc in _read(Flux.parametres)) {
          if (doc.reference.path == cheminBareme && doc.data() != null) {
            return [Bareme.depuis(doc.data()!)];
          }
        }
        return const [];
      }).firstOrNull;

  List<Ville> get villes => _memo(
    Flux.villes,
    () => [
      for (final city in _publicCities ?? _read(Flux.villes).map(Ville.du))
        if (city.nom.isNotEmpty) city,
    ]..sort((a, b) => a.cle.compareTo(b.cle)),
  );

  /// Le trajet d'une réservation, dès qu'il est lu.
  Trajet? trajetDe(String tripId) => _memo<Map<String, Trajet>>(
    'trajets par id',
    () => {..._trips, for (final trip in trajets) trip.id: trip},
  )[tripId];

  /// Les réservations en cours ou terminées d'un de mes trajets.
  List<Resa> passagersDe(String tripId) => [
    for (final resa in demandes)
      if (resa.trajetId == tripId && !resa.annulee) resa,
  ];

  // ---------------------------------------------------------------------------
  // Membres
  // ---------------------------------------------------------------------------

  /// Le profil d'un autre membre, sans son e-mail ni son téléphone : c'est la
  /// copie écrite par `functions/vitrine.js`. Il se charge au premier appel ; les pages
  /// sont prévenues quand il arrive.
  Membre membre(String id) {
    if (id.isEmpty) return const Membre('', {});
    final known = _members[id];
    if (known != null) return known;
    _members[id] = Membre.inconnu(id);
    unawaited(_loadMember(id, _uid));
    return _members[id]!;
  }

  Future<void> _loadMember(String id, String owner) async {
    Map<String, dynamic> data = const {};
    try {
      final snapshot = await Base.firestore.collection('profils').doc(id).get();
      data = snapshot.data() ?? const {};
    } on FirebaseException catch (error) {
      debugPrint('Profil $id indisponible : ${error.code}');
    }
    if (owner != _uid) return;
    _members[id] = Membre(id, data);
    _announce();
  }

  final _reviewsOf = <String, Future<List<Avis>>>{};

  /// Les avis reçus par un autre membre, lus une fois par session.
  Future<List<Avis>> avisSur(String memberId) =>
      _reviewsOf['$_uid/$memberId'] ??= () async {
        final snapshot = await Base.firestore
            .collection('avis')
            .where('cible_id', isEqualTo: memberId)
            .get();
        return [for (final doc in snapshot.docs) Avis.du(doc)]..sort(
          (a, b) => (b.le ?? DateTime.now()).compareTo(a.le ?? DateTime.now()),
        );
      }();

  // ---------------------------------------------------------------------------
  // Avis à donner
  // ---------------------------------------------------------------------------

  /// Les personnes avec qui j'ai voyagé et que je n'ai pas encore notées : mes
  /// conducteurs d'abord, puis mes passagers.
  List<AvisAFaire> get avisADonner => _memo('avis à donner', () {
    if (!charge(Flux.avisDonnes)) return <AvisAFaire>[];
    final done = {
      for (final avis in avisDonnes) '${avis.trajetId}-${avis.cibleId}',
    };
    List<AvisAFaire> pending(
      List<Resa> resas, {
      required String Function(Resa resa) target,
      required bool drove,
    }) {
      final groups = <String, List<Resa>>{};
      for (final resa in resas) {
        if (resa.annulee || resa.trajetId.isEmpty || target(resa).isEmpty) {
          continue;
        }
        groups
            .putIfAbsent('${resa.trajetId}-${target(resa)}', () => [])
            .add(resa);
      }
      return [
        for (final MapEntry(:key, value: group) in groups.entries)
          // Le trajet doit être fini lui aussi : c'est ce que vérifient les
          // règles au moment de publier.
          if (!done.contains(key) &&
              group.every((resa) => resa.terminee) &&
              (trajetDe(group.first.trajetId)?.termine ?? false))
            AvisAFaire(
              trajetId: group.first.trajetId,
              cibleId: target(group.first),
              cibleConduisait: drove,
              resas: group,
            ),
      ]..sort((a, b) => _byDeparture(b.le, a.le));
    }

    return [
      ...pending(billets, target: (resa) => resa.conducteurId, drove: true),
      ...pending(demandes, target: (resa) => resa.passagerId, drove: false),
    ];
  });

  double get note => moyenneDe(avisRecus);
}
