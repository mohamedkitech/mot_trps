import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/trajet_service.dart';

/// Les documents Firestore, lus une seule fois et de la même façon partout.
/// Les anciennes annonces ont des champs manquants ou écrits autrement : les
/// lectures ci-dessous les tolèrent.

String texteDe(dynamic value) => value?.toString().trim() ?? '';

String texteOu(dynamic value, String fallback) {
  final text = texteDe(value);
  return text.isEmpty ? fallback : text;
}

Map<String, dynamic> carteDe(dynamic value) => value is Map<String, dynamic>
    ? value
    : value is Map
    ? value.map((key, item) => MapEntry(key.toString(), item))
    : const {};

num? nombreDe(dynamic value) =>
    value is num ? value : num.tryParse(texteDe(value));

int entierDe(dynamic value) => nombreDe(value)?.toInt() ?? 0;

DateTime? dateDe(dynamic value) => switch (value) {
  final Timestamp stamp => stamp.toDate(),
  final DateTime date => date,
  final String text => DateTime.tryParse(text),
  _ => null,
};

/// « 14/12/2026 » → date, ou `null` si la date n'existe pas.
DateTime? dateDeChiffres(String text) {
  final parts = [for (final part in text.split('/')) int.tryParse(part)];
  if (parts.length != 3 || parts.contains(null)) return null;
  final [day!, month!, year!] = parts;
  final date = DateTime(year, month, day);
  return date.day == day && date.month == month && date.year == year
      ? date
      : null;
}

DateTime? _departDe(Map<String, dynamic> data) {
  final departure = carteDe(data['ville_depart']);
  final stored = dateDe(departure['depart_at'] ?? data['depart_at']);
  if (stored != null) return stored;
  final date = dateDeChiffres(texteDe(departure['date_depart']));
  final time = texteDe(departure['heure_depart']).split(':');
  if (date == null || time.length < 2) return null;
  final hour = int.tryParse(time[0]);
  final minute = int.tryParse(time[1]);
  if (hour == null || minute == null || hour > 23 || minute > 59) return null;
  return DateTime(date.year, date.month, date.day, hour, minute);
}

// -----------------------------------------------------------------------------
// Trajet
// -----------------------------------------------------------------------------

enum EtatTrajet {
  ouvert('Places libres'),
  complet('Complet'),

  /// Le conducteur part avec les passagers qu'il a déjà : plus de réservation.
  cloture('Clôturé'),
  enRoute('En route'),
  termine('Terminé'),
  suspendu('Suspendu'),
  annule('Annulé');

  const EtatTrajet(this.label);

  final String label;
}

/// Ce qui est commun à un trajet et à une réservation : d'où, vers où, quand.
mixin _Itineraire {
  Map<String, dynamic> get data;

  Map<String, dynamic> get _depart => carteDe(data['ville_depart']);
  Map<String, dynamic> get _arrivee => carteDe(data['ville_arrivee']);

  String get villeDepart => texteOu(_depart['nom_ville_dep'], 'Départ');
  String get lieuDepart => texteOu(_depart['lieu_depart'], 'Lieu à préciser');
  String get villeArrivee => texteOu(_arrivee['nom_ville_arr'], 'Arrivée');
  String get lieuArrivee =>
      texteOu(_arrivee['lieu_arrivee'], 'Lieu à préciser');
  String get route => '$villeDepart → $villeArrivee';

  DateTime? get departLe => _departDe(data);
  String get heure => texteOu(
    _depart['heure_depart'],
    departLe == null ? '--:--' : heureMinute(departLe!),
  );

  bool get heurePassee =>
      departLe != null && !departLe!.isAfter(DateTime.now());

  /// « demain à 07:30 »
  String get quand => '${jourRelatif(departLe)} à $heure';
}

class Trajet with _Itineraire {
  const Trajet(this.id, this.data);

  factory Trajet.du(DocumentSnapshot<Map<String, dynamic>> document) =>
      Trajet(document.id, document.data() ?? const {});

  final String id;
  @override
  final Map<String, dynamic> data;

  Map<String, dynamic> get _voiture => carteDe(data['voiture']);

  String get conducteurId => texteDe(data['id_conducteur']);
  String get conducteurEmail => texteDe(data['email_conducteur']);
  String get voiture => texteOu(_voiture['nom_voiture'], 'Voiture à préciser');
  String get immatriculation => texteDe(_voiture['immatriculation']);
  String get couleur => texteDe(_voiture['couleur']);
  int get placesLibres => entierDe(_voiture['nb_places']).clamp(0, 99);
  int get placesPrises => entierDe(data['nombre_reservations']).clamp(0, 99);
  int get placesTotal => placesLibres + placesPrises;
  num get prix => nombreDe(_voiture['prix']) ?? 0;

  DateTime? get publieLe => dateDe(data['date_creation']);

  dynamic get _statut => data['statut_annonce'];
  bool get annule => trajetEstAnnule(_statut);
  bool get termine => trajetEstTermine(_statut);
  bool get suspendu => trajetEstSuspendu(_statut);
  bool get cloture => trajetEstCloture(_statut);
  bool get enRoute => etat == EtatTrajet.enRoute;

  /// Pas encore parti, ni annulé, ni suspendu : le conducteur peut le
  /// commencer à l'heure du départ.
  bool get enAttenteDeDepart =>
      etat == EtatTrajet.ouvert ||
      etat == EtatTrajet.complet ||
      etat == EtatTrajet.cloture;

  EtatTrajet get etat => annule
      ? EtatTrajet.annule
      : termine
      ? EtatTrajet.termine
      : trajetEstCommence(_statut)
      ? EtatTrajet.enRoute
      : suspendu
      ? EtatTrajet.suspendu
      : placesLibres <= 0
      ? EtatTrajet.complet
      : cloture
      ? EtatTrajet.cloture
      : EtatTrajet.ouvert;

  /// À venir ou en cours, du point de vue du conducteur.
  bool get actif => !annule && !termine;

  /// L'annonce est visible dans la recherche.
  bool get enLigne {
    if (annule || termine || suspendu || cloture) return false;
    final status = _statut;
    final active = status == null
        ? true
        : status is Map
        ? (status['active'] ?? status['activer']) == true
        : texteDe(status).toLowerCase() == 'active';
    return active && !heurePassee;
  }

  /// Les bagages acceptés : leur nombre et ce que le conducteur en précise.
  /// Les deux sont rangés dans `plus_bagage`, que la vitrine recopie déjà pour
  /// les visiteurs.
  Map<String, dynamic> get _bagages =>
      carteDe(carteDe(data['references'])['plus_bagage']);
  int get nombreBagages => entierDe(_bagages['nombre']);
  String get precisionBagage => texteDe(_bagages['precision']);

  List<String> get preferences {
    final references = carteDe(data['references']);
    final retard = texteDe(references['retard']);
    return [
      if (references['aucun_bagage'] == true) 'Sans bagage',
      if (references['sac_voyage'] == true) 'Un sac de voyage',
      // « oui », sans nombre, sur les annonces d'avant.
      if (references['plus_bagage'] == true)
        'Plusieurs bagages'
      else if (nombreBagages > 0)
        [
          pluriel(nombreBagages, 'bagage'),
          if (precisionBagage.isNotEmpty) precisionBagage,
        ].join(' : '),
      if (references['espace_fumeur'] == true) 'Fumeur accepté',
      if (retard.isNotEmpty && retard != '0')
        'Attend ${int.tryParse(retard) == null ? retard : '$retard min'}',
    ];
  }
}

// -----------------------------------------------------------------------------
// Réservation
// -----------------------------------------------------------------------------

enum EtatResa {
  confirmee('Confirmée'),
  terminee('Terminée'),
  annulee('Annulée');

  const EtatResa(this.label);

  final String label;
}

/// Qui occupe une place : le conducteur s'organise d'après cela.
enum CategorieVoyageur {
  adulte('Adulte', 'Adulte', 'adultes'),
  enceinte('Femme enceinte', 'Femme enceinte', 'femmes enceintes'),
  mineur('Mineur', 'Mineur, 12 à 17 ans', 'mineurs'),
  enfant('Enfant', 'Enfant, moins de 12 ans', 'enfants');

  const CategorieVoyageur(this.label, this.precision, this.plusieurs);

  final String label;
  final String precision;
  final String plusieurs;

  /// Peut accompagner un enfant ou un mineur.
  bool get majeur => this == adulte || this == enceinte;
}

class Voyageur {
  const Voyageur({this.prenom = '', this.categorie = CategorieVoyageur.adulte});

  factory Voyageur.du(dynamic value) {
    final data = carteDe(value);
    return Voyageur(
      prenom: texteDe(data['prenom']),
      categorie:
          CategorieVoyageur.values.asNameMap()[texteDe(data['categorie'])] ??
          CategorieVoyageur.adulte,
    );
  }

  final String prenom;
  final CategorieVoyageur categorie;

  /// « Awa », ou « Passager 2 » quand le prénom manque.
  String nom(int rang) => prenom.isEmpty ? 'Passager ${rang + 1}' : prenom;

  Map<String, Object> get valeur => {
    'prenom': prenom.trim(),
    'categorie': categorie.name,
  };
}

/// « 2 adultes, 1 enfant »
String resumeVoyageurs(List<Voyageur> group) => [
  for (final kind in CategorieVoyageur.values)
    if (group.where((item) => item.categorie == kind).length case final count
        when count > 0)
      pluriel(count, kind.label.toLowerCase(), plusieurs: kind.plusieurs),
].join(', ');

class Resa with _Itineraire {
  const Resa(this.id, this.data);

  factory Resa.du(DocumentSnapshot<Map<String, dynamic>> document) =>
      Resa(document.id, document.data() ?? const {});

  final String id;
  @override
  final Map<String, dynamic> data;

  String get trajetId => texteDe(data['id_annonce']);
  String get conducteurId => texteDe(data['id_conducteur']);
  String get passagerId => texteDe(data['id_passager']);
  String get passagerEmail => texteDe(data['email_passager']);
  String get conducteurEmail => texteDe(data['email_conducteur']);
  int get places => entierDe(data['nombre_places']).clamp(0, 99);
  num get total => nombreDe(data['prix_total']) ?? 0;
  DateTime? get faiteLe => dateDe(data['date_reservation']);

  /// Une personne par place. Vide sur les anciennes réservations.
  List<Voyageur> get voyageurs => [
    if (data['voyageurs'] case final List<dynamic> group)
      for (final item in group) Voyageur.du(item),
  ];

  /// Le conducteur a saisi le bon code : le groupe est monté.
  DateTime? get embarqueLe => dateDe(data['embarque_le']);
  bool get aBord => embarqueLe != null;
  int get nombreABord => aBord
      ? entierDe(data['nombre_a_bord']).clamp(1, places < 1 ? 1 : places)
      : 0;

  /// L'embarquement ouvre deux heures avant le départ.
  DateTime? get embarquementDes => departLe?.subtract(const Duration(hours: 2));
  bool get embarquementOuvert =>
      active && !(embarquementDes?.isAfter(DateTime.now()) ?? false);

  /// « À bord », ou « 1 sur 2 à bord » si quelqu'un manque.
  String get labelABord =>
      nombreABord < places ? '$nombreABord sur $places à bord' : 'À bord';

  String get _statut => texteDe(data['statut_reservation']).toLowerCase();
  EtatResa get etat => reservationEstActive(data['statut_reservation'])
      ? EtatResa.confirmee
      : _statut.contains('termin') || _statut.contains('finish')
      ? EtatResa.terminee
      : EtatResa.annulee;
  bool get active => etat == EtatResa.confirmee;
  bool get terminee => etat == EtatResa.terminee;
  bool get annulee => etat == EtatResa.annulee;

  /// Le numéro imprimé sur le billet : court, lisible au téléphone.
  String get numero => id.length <= 6
      ? id.toUpperCase()
      : '${id.substring(0, 3)}-${id.substring(3, 6)}'.toUpperCase();

  String get motifAnnulation =>
      texteDe(data['adminCancellationReason'] ?? data['motif_annulation']);

  String get annulePar {
    final source = texteDe(
      data['annulation_par'] ?? data['annule_par'] ?? data['cancelled_by'],
    ).toLowerCase();
    return switch (source) {
      'administrateur' || 'admin' => 'Annulé par l’équipe YaPlace',
      'conducteur' || 'driver' => 'Annulé par le conducteur',
      'passager' || 'passenger' => 'Annulé par le passager',
      'automatique' || 'system' || 'automatic' => 'Annulé automatiquement',
      _ => 'Annulé',
    };
  }
}

// -----------------------------------------------------------------------------
// Trajets souhaités
// -----------------------------------------------------------------------------

/// Un jour, sans heure ni fuseau : les règles le vérifient à minuit UTC, qui
/// est aussi l'heure d'Abidjan.
DateTime jourUtc(DateTime day) => DateTime.utc(day.year, day.month, day.day);

DateTime? _jourLu(dynamic value) {
  final date = dateDe(value)?.toUtc();
  return date == null ? null : DateTime(date.year, date.month, date.day);
}

/// Un trajet et un jour : `Abidjan|Man|2027-1-5`, comme dans les règles.
String cleSouhait(String depart, String arrivee, DateTime day) =>
    '$depart|$arrivee|${day.year}-${day.month}-${day.day}';

/// Ce qui est commun au souhait d'un membre et au total de tous.
mixin _Souhait {
  Map<String, dynamic> get data;

  String get depart => texteDe(data['depart']);
  String get arrivee => texteDe(data['arrivee']);
  String get route => '$depart → $arrivee';
  DateTime? get jour => _jourLu(data['le']);

  bool get passe {
    final now = DateTime.now();
    return jour?.isBefore(DateTime(now.year, now.month, now.day)) ?? true;
  }

  /// Cette annonce répond au souhait : mêmes villes, même jour.
  bool correspond(Trajet trip) {
    final date = trip.departLe;
    final day = jour;
    return date != null &&
        day != null &&
        date.year == day.year &&
        date.month == day.month &&
        date.day == day.day &&
        sansAccents(trip.villeDepart) == sansAccents(depart) &&
        sansAccents(trip.villeArrivee) == sansAccents(arrivee);
  }
}

/// Le souhait d'un membre. Lui seul et l'équipe le voient.
class Souhait with _Souhait {
  const Souhait(this.id, this.data);

  factory Souhait.du(DocumentSnapshot<Map<String, dynamic>> document) =>
      Souhait(document.id, document.data() ?? const {});

  final String id;
  @override
  final Map<String, dynamic> data;

  String get membreId => texteDe(data['id_membre']);
  String get cle => texteDe(data['cle']);
  int get numero => entierDe(data['numero']);
  int get places => entierDe(data['places']).clamp(1, 8);
}

/// Le total des places demandées pour un trajet et un jour, sans aucun nom.
class TrajetSouhaite with _Souhait {
  const TrajetSouhaite(this.id, this.data);

  factory TrajetSouhaite.du(DocumentSnapshot<Map<String, dynamic>> document) =>
      TrajetSouhaite(document.id, document.data() ?? const {});

  final String id;
  @override
  final Map<String, dynamic> data;

  int get nombre => entierDe(data['nombre']);
}

// -----------------------------------------------------------------------------
// Avis
// -----------------------------------------------------------------------------

class Avis {
  const Avis(this.id, this.data);

  factory Avis.du(DocumentSnapshot<Map<String, dynamic>> document) =>
      Avis(document.id, document.data() ?? const {});

  final String id;
  final Map<String, dynamic> data;

  String get trajetId => texteDe(data['id_trajet']);
  String get auteurId => texteDe(data['auteur_id']);
  String get cibleId => texteDe(data['cible_id']);
  String get passagerId => texteDe(data['id_passager']);

  /// L'avis parle d'un passager : son auteur conduisait, ou l'équipe l'a
  /// écrit sur un passager.
  bool get parConducteur {
    final target = texteDe(data['cible_role']);
    if (target.isNotEmpty) return target != 'conducteur';
    return texteDe(data['auteur_role']) != 'passager';
  }

  /// Écrit par l'équipe, pas par un voyageur.
  bool get parAdmin => texteDe(data['auteur_role']) == 'administrateur';
  int get note => entierDe(data['note_globale']).clamp(0, 5);
  String get commentaire => texteDe(data['commentaire']);
  DateTime? get le => dateDe(data['createdAt']);
  Map<String, int> get criteres => {
    for (final MapEntry(:key, :value) in carteDe(data['criteres']).entries)
      if (nombreDe(value) case final note?) key: note.toInt().clamp(0, 5),
  };
}

double moyenneDe(Iterable<Avis> avis) {
  final notes = [
    for (final item in avis)
      if (item.note > 0) item.note,
  ];
  return notes.isEmpty ? 0 : notes.reduce((a, b) => a + b) / notes.length;
}

// -----------------------------------------------------------------------------
// Membre et véhicule
// -----------------------------------------------------------------------------

class Membre {
  const Membre(this.id, this.data, {this.charge = true});

  /// En attendant la lecture du profil.
  const Membre.inconnu(this.id) : data = const {}, charge = false;

  final String id;
  final Map<String, dynamic> data;

  /// Le profil a été lu.
  final bool charge;

  String get nom => nomOu('Membre YaPlace');

  String nomOu(String fallback) {
    final name = texteDe(data['name']);
    if (name.isNotEmpty) return name;
    final parts = '${texteDe(data['prenom'])} ${texteDe(data['nom'])}'.trim();
    if (parts.isNotEmpty) return parts;
    final email = texteDe(data['email']);
    return email.isEmpty ? fallback : email.split('@').first;
  }

  String get prenom => nom.split(RegExp(r'\s+')).first;
  String get ville => texteDe(data['city']);
  String get bio => texteDe(data['bio']);
  DateTime? get depuis => dateDe(data['createdAt']);
  bool get verifie =>
      data['compteVerifie'] == true || data['identityVerified'] == true;
  bool get permisVerifie => data['licenseVerified'] == true;
}

class Ville {
  const Ville(this.id, this.data);

  factory Ville.du(DocumentSnapshot<Map<String, dynamic>> document) =>
      Ville(document.id, document.data() ?? const {});

  final String id;
  final Map<String, dynamic> data;

  String get nom => texteDe(data['nom_ville']);

  /// Les points de rendez-vous, sans doublon.
  List<String> get lieux => [
    ...{
      if (data['lieux_ville'] case final List<dynamic> places)
        for (final place in places)
          if (texteDe(place) case final name when name.isNotEmpty) name,
    },
  ];

  /// Pour trier et comparer sans se soucier des accents ni des majuscules.
  String get cle => sansAccents(nom);
}

/// « San-Pédro » et « san pedro » désignent la même ville.
String sansAccents(String text) {
  const from = 'àâäéèêëîïôöùûüç';
  const to = 'aaaeeeeiioouuuc';
  final out = StringBuffer();
  for (final char in text.trim().toLowerCase().split('')) {
    final at = from.indexOf(char);
    out.write(at < 0 ? (char == '-' ? ' ' : char) : to[at]);
  }
  return out.toString();
}

class Vehicule {
  const Vehicule(this.id, this.data);

  factory Vehicule.du(DocumentSnapshot<Map<String, dynamic>> document) =>
      Vehicule(document.id, document.data() ?? const {});

  final String id;
  final Map<String, dynamic> data;

  String get nom => texteOu(
    data['nom'] ?? data['nom_voiture'] ?? data['modele'],
    'Véhicule enregistré',
  );
  String get couleur => texteDe(data['couleur'] ?? data['color']);
  String get immatriculation =>
      texteDe(data['immatriculation'] ?? data['plaque']);
  String get proprietaireId => texteDe(data['id_utilisateur']);

  /// Le type, tel qu'il est rangé : `[nom_type, nbre_place]`.
  TypeVoiture? get type {
    final stored = data['type'];
    if (stored is List && stored.isNotEmpty) {
      return TypeVoiture.nomme(texteDe(stored.first)) ??
          (stored.length > 1 && entierDe(stored[1]) > 0
              ? TypeVoiture(texteDe(stored.first), entierDe(stored[1]))
              : null);
    }
    return TypeVoiture.nomme(texteDe(stored));
  }

  /// Places proposables : celles du type, sinon celles notées, sinon 7.
  int get places {
    if (type case final type?) return type.places;
    final stored = entierDe(
      data['places'] ?? data['nb_places'] ?? data['nombre_places'],
    );
    return stored < 1 ? 7 : stored.clamp(1, 12);
  }

  /// Le contrôle de l'équipe.
  EtatVoiture get controle => switch (texteDe(data['statut_verification'])) {
    'verifiee' => EtatVoiture.verifiee,
    'refusee' => EtatVoiture.refusee,
    _ => EtatVoiture.attente,
  };
  bool get verifiee => controle == EtatVoiture.verifiee;
  String get motifRefus => texteDe(data['motif_verification']);
  DateTime? get ajouteeLe => dateDe(data['createdAt'] ?? data['date_ajout']);
}

enum EtatVoiture {
  attente('À vérifier'),
  verifiee('Vérifiée'),
  refusee('Refusée');

  const EtatVoiture(this.label);

  final String label;
}

/// Les types de voiture. Le nombre de places passagers est fixé par le site,
/// pas par le conducteur.
class TypeVoiture {
  const TypeVoiture(this.nom, this.places);

  final String nom;
  final int places;

  static const tous = [
    TypeVoiture('Berline', 3),
    TypeVoiture('Familiale', 5),
    TypeVoiture('SUV moyen', 4),
    TypeVoiture('Grand SUV', 6),
    TypeVoiture('Minivan', 7),
  ];

  /// « berline », « Mini van » ou « SUV grand » retrouvent leur type.
  static TypeVoiture? nomme(String name) {
    final key = sansAccents(name).replaceAll(' ', '');
    if (key.isEmpty) return null;
    for (final type in tous) {
      if (sansAccents(type.nom).replaceAll(' ', '') == key) return type;
    }
    return switch (key) {
      'famille' || 'familial' => tous[1],
      'suvgrand' || 'grandsuv' => tous[3],
      'suv' || 'suvmoyen' => tous[2],
      'minivan' || 'monospace' => tous[4],
      _ => null,
    };
  }

  /// La valeur rangée dans `voitures.type`.
  List<Object> get valeur => [nom, places];

  @override
  bool operator ==(Object other) => other is TypeVoiture && other.nom == nom;

  @override
  int get hashCode => nom.hashCode;
}
