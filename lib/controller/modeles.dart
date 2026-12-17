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

  /// Vrai si le prix se règle sur le site, faux s'il se règle en espèces.
  bool get paiementEnLigne =>
      !texteDe(_voiture['systeme_paie']).toLowerCase().contains('comptant');
  String get paiement =>
      paiementEnLigne ? 'Paiement sur le site web' : 'Paiement comptant';

  DateTime? get publieLe => dateDe(data['date_creation']);

  dynamic get _statut => data['statut_annonce'];
  bool get annule => trajetEstAnnule(_statut);
  bool get termine => trajetEstTermine(_statut);
  bool get suspendu => trajetEstSuspendu(_statut);
  bool get enRoute => etat == EtatTrajet.enRoute;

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
      : EtatTrajet.ouvert;

  /// À venir ou en cours, du point de vue du conducteur.
  bool get actif => !annule && !termine;

  /// L'annonce est visible dans la recherche.
  bool get enLigne {
    if (annule || termine || suspendu) return false;
    final status = _statut;
    final active = status == null
        ? true
        : status is Map
        ? (status['active'] ?? status['activer']) == true
        : texteDe(status).toLowerCase() == 'active';
    return active && !heurePassee;
  }

  List<String> get preferences {
    final references = carteDe(data['references']);
    final retard = texteDe(references['retard']);
    return [
      if (references['aucun_bagage'] == true) 'Sans bagage',
      if (references['sac_voyage'] == true) 'Un sac de voyage',
      if (references['plus_bagage'] == true) 'Plusieurs bagages',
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
      'administrateur' || 'admin' => 'Annulé par l’équipe Trips',
      'conducteur' || 'driver' => 'Annulé par le conducteur',
      'passager' || 'passenger' => 'Annulé par le passager',
      'automatique' || 'system' || 'automatic' => 'Annulé automatiquement',
      _ => 'Annulé',
    };
  }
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

  /// L'auteur conduisait : l'avis parle d'un passager.
  bool get parConducteur => texteDe(data['auteur_role']) != 'passager';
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

  String get nom => nomOu('Membre Trips');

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

  /// Places proposables, 7 quand le véhicule n'en précise pas.
  int get places {
    final stored = entierDe(
      data['places'] ?? data['nb_places'] ?? data['nombre_places'],
    );
    return stored < 1 ? 7 : stored.clamp(1, 12);
  }
}
