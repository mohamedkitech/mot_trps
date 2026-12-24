import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:trips/controller/base.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';

/// Les prix maximum des trajets.
///
/// Entre deux villes : km × [Bareme.prixReference] / [Bareme.kmReference]
/// (4 000 F pour 250 km). Entre deux communes d'Abidjan : un forfait selon
/// qu'elles sont voisines ou très éloignées. Dans une même ville ou commune,
/// d'un lieu à un autre : [Bareme.memeLieu].
///
/// Tout tient dans un seul document, [cheminBareme]. L'administration y range
/// les paramètres, les distances et les plafonds déjà calculés : l'appli et
/// les règles de sécurité lisent les mêmes chiffres.

const cheminBareme = 'parametres/plafonds';

/// Les données de départ : villes, communes, lieux connus et distances.
const fichierBaremeInitial = 'assets/donnees/bareme_initial.json';

class Bareme {
  Bareme({
    this.prixReference = 4000,
    this.kmReference = 250,
    this.memeLieu = 2000,
    this.voisines = 5000,
    this.eloignees = 10000,
    this.seuilKm = 15,
    this.villeCommunes = 'Abidjan',
    this.centreCommunes = 'Plateau',
    List<String>? communes,
    Map<String, int>? kmVilles,
    Map<String, int>? kmCommunes,
    Map<String, int>? plafonds,
    this.misAJourLe,
  }) : communes = communes ?? [],
       kmVilles = kmVilles ?? {},
       kmCommunes = kmCommunes ?? {},
       plafonds = plafonds ?? {};

  factory Bareme.depuis(Map<String, dynamic> data) {
    Map<String, int> distances(dynamic value) => {
      for (final MapEntry(:key, :value) in carteDe(value).entries)
        if (nombreDe(value) case final km? when km >= 0) key: km.round(),
    };
    final defaut = Bareme();
    return Bareme(
      prixReference: nombreDe(data['prix_reference']) ?? defaut.prixReference,
      kmReference: nombreDe(data['km_reference']) ?? defaut.kmReference,
      memeLieu: nombreDe(data['meme_lieu'])?.round() ?? defaut.memeLieu,
      voisines: nombreDe(data['communes_voisines'])?.round() ?? defaut.voisines,
      eloignees:
          nombreDe(data['communes_eloignees'])?.round() ?? defaut.eloignees,
      seuilKm: nombreDe(data['seuil_km']) ?? defaut.seuilKm,
      villeCommunes: texteOu(data['ville_communes'], defaut.villeCommunes),
      centreCommunes: texteOu(data['centre_communes'], defaut.centreCommunes),
      communes: [
        if (data['communes'] case final List<dynamic> names)
          for (final name in names)
            if (texteDe(name) case final text when text.isNotEmpty) text,
      ],
      kmVilles: distances(data['km_villes']),
      kmCommunes: distances(data['km_communes']),
      plafonds: distances(data['plafonds']),
      misAJourLe: dateDe(data['mis_a_jour_le']),
    );
  }

  /// Le prix de [kmReference] km.
  num prixReference;
  num kmReference;

  /// D'un lieu à un autre de la même ville, ou de la même commune.
  int memeLieu;

  /// Entre deux communes à [seuilKm] km de route ou moins.
  int voisines;

  /// Entre deux communes plus éloignées.
  int eloignees;
  num seuilKm;

  /// La ville qui regroupe les [communes] : un trajet d'une commune vers une
  /// autre ville se compte depuis elle.
  String villeCommunes;

  /// La commune qui tient lieu de [villeCommunes] entre communes.
  String centreCommunes;
  List<String> communes;

  /// Les km de route, sous la clé « Ville A|Ville B » (dans un sens ou dans
  /// l'autre).
  Map<String, int> kmVilles;
  Map<String, int> kmCommunes;

  /// Les plafonds calculés lors du dernier enregistrement.
  Map<String, int> plafonds;
  DateTime? misAJourLe;

  // ---------------------------------------------------------------------------
  // Distances
  // ---------------------------------------------------------------------------

  static String cle(String a, String b) => '$a|$b';

  static int? lire(Map<String, int> table, String a, String b) =>
      table[cle(a, b)] ?? table[cle(b, a)];

  /// Range [km] sous une seule clé ; `null` efface la distance.
  static void ecrire(Map<String, int> table, String a, String b, int? km) {
    table
      ..remove(cle(a, b))
      ..remove(cle(b, a));
    if (km != null && a != b) table[cle(a, b)] = km;
  }

  bool get vide => kmVilles.isEmpty && kmCommunes.isEmpty;

  bool estCommune(String nom) => communes.contains(nom);

  /// Les villes qui ont au moins une distance, avec la ville des communes.
  List<String> get villes {
    final names = <String>{
      for (final key in kmVilles.keys) ...key.split('|'),
      if (communes.isNotEmpty) villeCommunes,
    };
    return names.toList()
      ..sort((a, b) => sansAccents(a).compareTo(sansAccents(b)));
  }

  /// Toutes les villes et communes que le barème connaît.
  List<String> get lieux => [...villes, ...communes];

  num get prixParKm => kmReference == 0 ? 0 : prixReference / kmReference;

  /// Une commune, ou la ville des communes ramenée à son centre.
  String? _commune(String nom) => estCommune(nom)
      ? nom
      : nom == villeCommunes && communes.isNotEmpty
      ? centreCommunes
      : null;

  String _ville(String nom) => estCommune(nom) ? villeCommunes : nom;

  /// Les km de route qui comptent pour le plafond entre [a] et [b].
  int? kmEntre(String a, String b) {
    if (a == b) return 0;
    final (ca, cb) = (_commune(a), _commune(b));
    if (ca != null && cb != null) {
      return ca == cb ? 0 : lire(kmCommunes, ca, cb);
    }
    final (va, vb) = (_ville(a), _ville(b));
    return va == vb ? 0 : lire(kmVilles, va, vb);
  }

  /// Deux communes d'Abidjan (ou Abidjan et une commune).
  bool entreCommunes(String a, String b) =>
      _commune(a) != null && _commune(b) != null;

  /// Le plafond d'après la formule, sans regarder ce qui est enregistré.
  /// `null` quand une distance manque.
  int? calculer(String a, String b) {
    if (a == b) return memeLieu;
    final km = kmEntre(a, b);
    if (km == null) return null;
    if (entreCommunes(a, b)) {
      return km == 0
          ? memeLieu
          : km <= seuilKm
          ? voisines
          : eloignees;
    }
    return (km * prixParKm).round();
  }

  /// Le plafond en vigueur : celui que vérifient les règles de sécurité.
  int? plafond(String a, String b) => a.isEmpty || b.isEmpty
      ? null
      : a == b
      ? memeLieu
      : lire(plafonds, a, b);

  /// Pourquoi ce plafond, en quelques mots.
  String explication(String a, String b) {
    if (a == b) return 'Dans la même ville, d’un lieu à un autre';
    final km = kmEntre(a, b);
    if (km == null) return 'Distance inconnue';
    if (entreCommunes(a, b)) {
      return km == 0
          ? 'Même commune'
          : km <= seuilKm
          ? 'Communes voisines, $km km'
          : 'Communes très éloignées, $km km';
    }
    return '$km km × ${nombre(prixReference)} F / ${nombre(kmReference)} km';
  }

  /// Tous les plafonds, recalculés d'après la formule.
  Map<String, int> toutCalculer() {
    final names = lieux;
    return {
      for (var i = 0; i < names.length; i++)
        for (var j = i + 1; j < names.length; j++)
          cle(names[i], names[j]): ?calculer(names[i], names[j]),
    };
  }

  /// Le document à écrire : les plafonds y sont recalculés.
  Map<String, dynamic> versDocument({required String auteur}) => {
    'prix_reference': prixReference,
    'km_reference': kmReference,
    'meme_lieu': memeLieu,
    'communes_voisines': voisines,
    'communes_eloignees': eloignees,
    'seuil_km': seuilKm,
    'ville_communes': villeCommunes,
    'centre_communes': centreCommunes,
    'communes': communes,
    'km_villes': kmVilles,
    'km_communes': kmCommunes,
    'plafonds': toutCalculer(),
    'mis_a_jour_le': FieldValue.serverTimestamp(),
    'mis_a_jour_par': auteur,
  };

  Bareme copie() => Bareme(
    prixReference: prixReference,
    kmReference: kmReference,
    memeLieu: memeLieu,
    voisines: voisines,
    eloignees: eloignees,
    seuilKm: seuilKm,
    villeCommunes: villeCommunes,
    centreCommunes: centreCommunes,
    communes: [...communes],
    kmVilles: {...kmVilles},
    kmCommunes: {...kmCommunes},
    plafonds: {...plafonds},
    misAJourLe: misAJourLe,
  );

  /// Mêmes paramètres et mêmes distances.
  bool pareil(Bareme other) =>
      prixReference == other.prixReference &&
      kmReference == other.kmReference &&
      memeLieu == other.memeLieu &&
      voisines == other.voisines &&
      eloignees == other.eloignees &&
      seuilKm == other.seuilKm &&
      villeCommunes == other.villeCommunes &&
      centreCommunes == other.centreCommunes &&
      _memes(communes, other.communes) &&
      _memesKm(kmVilles, other.kmVilles) &&
      _memesKm(kmCommunes, other.kmCommunes);

  static bool _memes(List<String> a, List<String> b) =>
      a.length == b.length && a.toSet().containsAll(b);

  static bool _memesKm(Map<String, int> a, Map<String, int> b) {
    if (a.length != b.length) return false;
    for (final MapEntry(:key, :value) in a.entries) {
      final [x, y] = key.split('|');
      if (lire(b, x, y) != value) return false;
    }
    return true;
  }

  /// Une ville renommée : ses distances suivent son nouveau nom.
  void renommer(String avant, String apres) {
    if (avant == apres) return;
    Map<String, int> rekey(Map<String, int> table) => {
      for (final MapEntry(:key, :value) in table.entries)
        key.split('|').map((name) => name == avant ? apres : name).join('|'):
            value,
    };
    kmVilles = rekey(kmVilles);
    kmCommunes = rekey(kmCommunes);
    plafonds = rekey(plafonds);
    communes = [for (final name in communes) name == avant ? apres : name];
    if (villeCommunes == avant) villeCommunes = apres;
    if (centreCommunes == avant) centreCommunes = apres;
  }

  /// Ce barème est-il concerné par ce nom ?
  bool connait(String nom) => lieux.contains(nom);
}

// -----------------------------------------------------------------------------
// Installation
// -----------------------------------------------------------------------------

/// Une ville ou une commune des données de départ.
typedef LieuDepart = ({String nom, List<String> lieux, bool commune});

/// Les données de départ, lues dans l'appli.
class DepartBareme {
  const DepartBareme(this.lieux, this.bareme);

  final List<LieuDepart> lieux;
  final Bareme bareme;

  static Future<DepartBareme> lire() async => DepartBareme.depuis(
    jsonDecode(await rootBundle.loadString(fichierBaremeInitial))
        as Map<String, dynamic>,
  );

  factory DepartBareme.depuis(Map<String, dynamic> json) {
    List<LieuDepart> read(String key, {required bool commune}) => [
      if (json[key] case final List<dynamic> items)
        for (final item in items.whereType<Map<String, dynamic>>())
          (
            nom: texteDe(item['nom']),
            lieux: [
              if (item['lieux'] case final List<dynamic> places)
                for (final place in places) texteDe(place),
            ],
            commune: commune,
          ),
    ];
    final places = [
      ...read('villes', commune: false),
      ...read('communes', commune: true),
    ];
    final bareme = Bareme.depuis({
      ...carteDe(json['parametres']),
      'communes': [
        for (final place in places)
          if (place.commune) place.nom,
      ],
      'km_villes': json['km_villes'],
      'km_communes': json['km_communes'],
    });
    return DepartBareme(places, bareme);
  }
}

/// Ajoute les villes, les communes et leurs lieux connus à la collection
/// `villes`, sans rien retirer, puis enregistre le barème de départ. Une ville
/// déjà là garde son nom et ses lieux ; seuls les lieux qui manquent
/// s'ajoutent. Renvoie le nombre de villes créées.
Future<int> installerBareme({
  required DepartBareme depart,
  required List<Ville> existantes,
  required String auteur,
}) async {
  final db = Base.firestore;
  final batch = db.batch();
  final bareme = depart.bareme.copie();
  var created = 0;
  for (final place in depart.lieux) {
    final key = sansAccents(place.nom);
    final known = existantes.where((city) => city.cle == key).firstOrNull;
    if (known == null) {
      batch.set(db.collection('villes').doc(), {
        'nom_ville': place.nom,
        'lieux_ville': place.lieux,
      });
      created++;
      continue;
    }
    bareme.renommer(place.nom, known.nom);
    final have = {for (final name in known.lieux) sansAccents(name)};
    final missing = [
      for (final name in place.lieux)
        if (!have.contains(sansAccents(name))) name,
    ];
    if (missing.isNotEmpty) {
      batch.update(db.collection('villes').doc(known.id), {
        'lieux_ville': [...known.lieux, ...missing],
      });
    }
  }
  batch.set(db.doc(cheminBareme), bareme.versDocument(auteur: auteur));
  await batch.commit();
  return created;
}

/// Enregistre le barème : paramètres, distances, et tous les plafonds
/// recalculés.
Future<void> enregistrerBareme(Bareme bareme, {required String auteur}) =>
    Base.firestore.doc(cheminBareme).set(bareme.versDocument(auteur: auteur));
