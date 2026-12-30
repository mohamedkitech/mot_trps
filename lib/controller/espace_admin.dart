import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:trips/controller/admin_service.dart';
import 'package:trips/controller/base.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/plafonds.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/controller/trajet_service.dart';

/// Les listes que l'administration suit en direct.
enum FluxAdmin {
  comptes('users'),
  trajets('annonces'),
  reservations('reservations'),
  avis('avis'),
  villes('villes'),
  dossiers('verifications'),
  voitures('voitures'),
  demandes('demandes'),
  parametres('parametres'),
  souhaits('souhaits');

  const FluxAdmin(this.collection);

  final String collection;
}

/// Tout ce que voit l'équipe, en direct. Les pages de l'administration lisent
/// ici : passer de l'une à l'autre est immédiat, et un compte, un trajet ou une
/// note affichent la même chose partout.
class EspaceAdmin extends ChangeNotifier {
  EspaceAdmin._() {
    TripsSession.instance.addListener(_onSession);
    _onSession();
  }

  static final EspaceAdmin instance = EspaceAdmin._();

  final _listeners = <StreamSubscription<Object?>>[];
  final _docs = <FluxAdmin, List<DocumentSnapshot<Map<String, dynamic>>>>{};
  final _errors = <FluxAdmin, Object>{};
  final _cache = <Object, Object>{};
  String _uid = '';
  bool _planned = false;

  String get uid => _uid;

  void _onSession() {
    final session = TripsSession.instance;
    final uid = session.isAdmin ? session.uid : '';
    if (uid == _uid) return;
    _uid = uid;
    for (final listener in _listeners) {
      unawaited(listener.cancel());
    }
    _listeners.clear();
    _docs.clear();
    _errors.clear();
    if (uid.isNotEmpty) FluxAdmin.values.forEach(_follow);
    _announce();
  }

  void _follow(FluxAdmin flux) {
    final owner = _uid;
    _listeners.add(
      Base.firestore
          .collection(flux.collection)
          .snapshots()
          .listen(
            (snapshot) {
              if (owner != _uid) return;
              _docs[flux] = snapshot.docs;
              _errors.remove(flux);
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

  /// Relance les lectures qui ont échoué.
  void reessayer() {
    final failed = _errors.keys.toList();
    _errors.clear();
    failed.forEach(_follow);
    _announce();
  }

  void _announce() {
    _cache.clear();
    if (_planned) return;
    _planned = true;
    scheduleMicrotask(() {
      _planned = false;
      notifyListeners();
    });
  }

  bool charge(FluxAdmin flux) => _docs.containsKey(flux);
  Object? erreur(FluxAdmin flux) => _errors[flux];

  T _memo<T extends Object>(Object key, T Function() read) =>
      (_cache[key] ??= read()) as T;

  List<DocumentSnapshot<Map<String, dynamic>>> _read(FluxAdmin flux) =>
      _docs[flux] ?? const [];

  static int _latest(DateTime? a, DateTime? b) =>
      (b ?? DateTime(1970)).compareTo(a ?? DateTime(1970));

  // ---------------------------------------------------------------------------
  // Listes
  // ---------------------------------------------------------------------------

  /// Les comptes, les derniers inscrits d'abord.
  List<Compte> get comptes => _memo(
    FluxAdmin.comptes,
    () => [
      for (final doc in _read(FluxAdmin.comptes))
        Compte(doc.id, doc.data() ?? const {}),
    ]..sort((a, b) => _latest(a.depuis, b.depuis)),
  );

  /// Les annonces, les départs les plus récents d'abord.
  List<Trajet> get trajets => _memo(
    FluxAdmin.trajets,
    () =>
        [for (final doc in _read(FluxAdmin.trajets)) Trajet.du(doc)]
          ..sort((a, b) => _latest(a.departLe, b.departLe)),
  );

  /// Les réservations, les dernières faites d'abord.
  List<Resa> get reservations => _memo(
    FluxAdmin.reservations,
    () =>
        [for (final doc in _read(FluxAdmin.reservations)) Resa.du(doc)]
          ..sort((a, b) => _latest(a.faiteLe, b.faiteLe)),
  );

  List<Avis> get avis => _memo(
    FluxAdmin.avis,
    () =>
        [for (final doc in _read(FluxAdmin.avis)) Avis.du(doc)]
          ..sort((a, b) => _latest(a.le, b.le)),
  );

  /// Les trajets souhaités encore à venir, les plus proches d'abord.
  List<Souhait> get souhaits => _memo(
    FluxAdmin.souhaits,
    () => [
      for (final doc in _read(FluxAdmin.souhaits))
        if (Souhait.du(doc) case final wish when !wish.passe) wish,
    ]..sort((a, b) => _latest(b.jour, a.jour)),
  );

  List<Ville> get villes => _memo(
    FluxAdmin.villes,
    () =>
        [for (final doc in _read(FluxAdmin.villes)) Ville.du(doc)]
          ..sort((a, b) => a.cle.compareTo(b.cle)),
  );

  /// Les prix maximum, ou `null` tant qu'ils ne sont pas installés.
  Bareme? get bareme => _memo<List<Bareme>>(FluxAdmin.parametres, () {
    for (final doc in _read(FluxAdmin.parametres)) {
      if (doc.reference.path == cheminBareme && doc.data() != null) {
        return [Bareme.depuis(doc.data()!)];
      }
    }
    return const [];
  }).firstOrNull;

  /// Les comptes qui ont envoyé un dossier, les demandes récentes d'abord.
  List<Compte> get dossiers => _memo(
    FluxAdmin.dossiers,
    () => [
      for (final compte in comptes)
        if (compte.aUnDossier) compte,
    ]..sort((a, b) => _latest(a.demandeLe, b.demandeLe)),
  );

  List<Compte> get dossiersEnAttente => [
    for (final compte in dossiers)
      if (compte.dossier == EtatDossier.attente) compte,
  ];

  /// Les voitures, les dernières ajoutées d'abord.
  List<Vehicule> get voitures => _memo(
    FluxAdmin.voitures,
    () =>
        [for (final doc in _read(FluxAdmin.voitures)) Vehicule.du(doc)]
          ..sort((a, b) => _latest(a.ajouteeLe, b.ajouteeLe)),
  );

  List<Vehicule> get voituresAVerifier => [
    for (final car in voitures)
      if (car.controle == EtatVoiture.attente) car,
  ];

  /// Toutes les demandes, les plus récentes d'abord : celles de la collection
  /// `demandes`, et les premières, rangées dans leur réservation.
  List<Demande> get demandes => _memo(
    FluxAdmin.demandes,
    () => [
      for (final doc in _read(FluxAdmin.demandes)) Demande.du(doc),
      for (final resa in reservations)
        for (final type in TypeDemande.values) ?Demande.ancienne(resa, type),
    ]..sort((a, b) => _latest(a.le, b.le)),
  );

  List<Demande> demandesDe(TypeDemande type) => [
    for (final item in demandes)
      if (item.type == type) item,
  ];

  /// Les demandes encore ouvertes d'un type.
  int ouvertes(TypeDemande type) =>
      demandesDe(type).where((item) => item.ouverte).length;

  /// Les demandes ouvertes sur une réservation.
  List<Demande> demandesSur(String resaId) => [
    for (final item in demandes)
      if (item.resaId == resaId) item,
  ];

  /// Les réservations qui ont une demande encore ouverte.
  List<Resa> get litiges => _memo('litiges', () {
    final open = {
      for (final item in demandes)
        if (item.ouverte) item.resaId,
    };
    return [
      for (final resa in reservations)
        if (open.contains(resa.id)) resa,
    ];
  });

  /// Les avis, rangés par trajet. Les avis de l'équipe qui ne visent aucun
  /// trajet sont sous la clé vide.
  Map<String, List<Avis>> get avisParTrajet => _memo('avis par trajet', () {
    final groups = <String, List<Avis>>{};
    for (final item in avis) {
      groups.putIfAbsent(item.trajetId, () => []).add(item);
    }
    return groups;
  });

  // ---------------------------------------------------------------------------
  // Recherches
  // ---------------------------------------------------------------------------

  Map<String, Compte> get _byId => _memo(
    'comptes par id',
    () => {for (final compte in comptes) compte.id: compte},
  );

  Compte? compte(String id) => _byId[id];

  /// Le nom d'un compte, ou [secours] (une adresse e-mail, un rôle).
  String nomDe(String id, {String secours = 'Compte inconnu'}) =>
      _byId[id]?.nomOu(secours) ?? secours.split('@').first;

  Trajet? trajetDe(String id) => _memo<Map<String, Trajet>>(
    'trajets par id',
    () => {for (final trip in trajets) trip.id: trip},
  )[id];

  /// Les réservations d'un trajet.
  List<Resa> reservationsDe(String tripId) =>
      _memo<Map<String, List<Resa>>>('réservations par trajet', () {
        final groups = <String, List<Resa>>{};
        for (final resa in reservations) {
          groups.putIfAbsent(resa.trajetId, () => []).add(resa);
        }
        return groups;
      })[tripId] ??
      const [];

  List<Trajet> trajetsDe(String uid) => [
    for (final trip in trajets)
      if (trip.conducteurId == uid) trip,
  ];

  List<Resa> reservationsFaitesPar(String uid) => [
    for (final resa in reservations)
      if (resa.passagerId == uid) resa,
  ];

  /// Les avis reçus par un membre.
  List<Avis> avisSur(String uid) =>
      _memo<Map<String, List<Avis>>>('avis par cible', () {
        final groups = <String, List<Avis>>{};
        for (final item in avis) {
          groups.putIfAbsent(item.cibleId, () => []).add(item);
        }
        return groups;
      })[uid] ??
      const [];

  /// Le contenu privé d'un dossier de vérification.
  Map<String, dynamic>? dossierDe(String uid) =>
      _memo<Map<String, Map<String, dynamic>>>(
        'contenu des dossiers',
        () => {
          for (final doc in _read(FluxAdmin.dossiers))
            doc.id: doc.data() ?? const {},
        },
      )[uid];
}

// -----------------------------------------------------------------------------
// Compte
// -----------------------------------------------------------------------------

enum EtatCompte {
  verifie('Vérifié'),
  nonVerifie('Non vérifié'),
  suspendu('Suspendu'),
  archive('Archivé');

  const EtatCompte(this.label);

  final String label;
}

enum EtatDossier {
  aucun('Aucun dossier'),
  attente('En attente'),
  verifie('Vérifié'),
  incomplet('À compléter'),
  rejete('Rejeté'),
  revoque('Révoqué');

  const EtatDossier(this.label);

  final String label;
}

/// Un compte vu par l'administration.
class Compte extends Membre {
  const Compte(super.id, super.data);

  String get email => texteDe(data['email']);
  String get telephone => texteOu(data['numero'], texteDe(data['telephone']));

  String get role => texteDe(data['role']).toLowerCase();
  bool get admin => roleEstAdmin(data['role']);
  bool get conducteur => role == 'conducteur' || role == 'mixte';
  bool get passager => role == 'passager' || role == 'mixte';
  String get roleLisible => admin
      ? 'Administration'
      : switch (role) {
          'conducteur' => 'Conducteur',
          'passager' => 'Passager',
          'mixte' => 'Conducteur et passager',
          'support' => 'Assistance',
          '' => 'Rôle non précisé',
          _ => majuscule(role),
        };

  String get _statut => texteDe(data['accountStatus']).toLowerCase();
  bool get archive => _statut == 'deleted';
  bool get suspendu =>
      !archive &&
      (data['suspended'] == true ||
          _statut == 'suspended' ||
          _statut == 'suspendu');
  EtatCompte get etat => archive
      ? EtatCompte.archive
      : suspendu
      ? EtatCompte.suspendu
      : verifie
      ? EtatCompte.verifie
      : EtatCompte.nonVerifie;

  bool get telephoneVerifie =>
      data['phoneVerified'] == true || data['telephoneVerifie'] == true;
  bool get emailVerifie =>
      data['emailVerified'] == true || data['emailVerifie'] == true;

  /// Le permis attend une décision.
  bool get permisEnAttente => data['statutPermis'] == 'en_attente';

  EtatDossier get dossier {
    final status = texteOu(
      data['statutVerification'],
      texteDe(data['verificationStatus']),
    ).toLowerCase();
    // Un permis à examiner remet le dossier dans la file, même si l'identité
    // est déjà vérifiée.
    if (permisEnAttente) return EtatDossier.attente;
    if (verifie) return EtatDossier.verifie;
    bool has(List<String> words) => words.any(status.contains);
    if (has(['rejet', 'refus'])) return EtatDossier.rejete;
    if (has(['revo'])) return EtatDossier.revoque;
    if (has(['complet'])) return EtatDossier.incomplet;
    if (has(['verifi', 'valid'])) return EtatDossier.verifie;
    if (data.containsKey('statutVerification') ||
        data.containsKey('verificationStatus')) {
      return EtatDossier.attente;
    }
    return EtatDossier.aucun;
  }

  bool get aUnDossier =>
      dossier != EtatDossier.aucun ||
      const [
        'pieceIdentite',
        'identityDocument',
        'numeroPiece',
      ].any((field) => texteDe(data[field]).isNotEmpty) ||
      dateDe(data['dateDemandeVerification']) != null ||
      dateDe(data['identityRequestedAt']) != null;

  DateTime? get demandeLe =>
      dateDe(data['dateDemandePermis']) ??
      dateDe(data['dateDemandeVerification']) ??
      dateDe(data['identityRequestedAt']) ??
      dateDe(data['verificationDecisionAt']) ??
      depuis;
}
