import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/recherche_en_attente.dart';

/// « de Bouaké », « d’Abidjan ».
String deVille(String ville) =>
    ville.isNotEmpty && 'aeiouy'.contains(sansAccents(ville)[0])
    ? 'd’$ville'
    : 'de $ville';

enum TriTrajets { heure, prix }

/// Ce que cherche la personne. Les villes se comparent sans accents ni
/// majuscules : les anciennes annonces les écrivent de plusieurs façons.
class Filtre {
  const Filtre({
    this.depart = '',
    this.arrivee = '',
    this.date,
    this.places = 1,
    this.prixMin,
    this.prixMax,
    this.enLigne,
    this.tri = TriTrajets.heure,
  });

  factory Filtre.de(RechercheEnAttente recherche) => Filtre(
    depart: recherche.depart,
    arrivee: recherche.arrivee,
    date: recherche.date,
    places: recherche.places.clamp(1, maxPlaces),
  );

  static const maxPlaces = 8;

  /// Vides : toutes les villes.
  final String depart;
  final String arrivee;
  final DateTime? date;
  final int places;
  final num? prixMin;
  final num? prixMax;

  /// `null` : les deux moyens de paiement.
  final bool? enLigne;
  final TriTrajets tri;

  Filtre avec({
    String? depart,
    String? arrivee,
    DateTime? Function()? date,
    int? places,
    num? Function()? prixMin,
    num? Function()? prixMax,
    bool? Function()? enLigne,
    TriTrajets? tri,
  }) => Filtre(
    depart: depart ?? this.depart,
    arrivee: arrivee ?? this.arrivee,
    date: date == null ? this.date : date(),
    places: places ?? this.places,
    prixMin: prixMin == null ? this.prixMin : prixMin(),
    prixMax: prixMax == null ? this.prixMax : prixMax(),
    enLigne: enLigne == null ? this.enLigne : enLigne(),
    tri: tri ?? this.tri,
  );

  Filtre get inverse => avec(depart: arrivee, arrivee: depart);

  /// Les filtres rangés dans le volet, sans le billet de recherche.
  int get enPlus =>
      (prixMin == null ? 0 : 1) +
      (prixMax == null ? 0 : 1) +
      (enLigne == null ? 0 : 1);

  bool get actif =>
      depart.isNotEmpty ||
      arrivee.isNotEmpty ||
      date != null ||
      places > 1 ||
      enPlus > 0;

  bool get prixImpossible =>
      prixMin != null && prixMax != null && prixMin! > prixMax!;

  static bool memeVille(String a, String b) => sansAccents(a) == sansAccents(b);

  static bool memeJour(DateTime? a, DateTime? b) =>
      a != null &&
      b != null &&
      a.year == b.year &&
      a.month == b.month &&
      a.day == b.day;

  bool _partDe(Trajet trip) =>
      depart.isEmpty || memeVille(trip.villeDepart, depart);

  bool _vaVers(Trajet trip) =>
      arrivee.isEmpty || memeVille(trip.villeArrivee, arrivee);

  /// [toutesDates] sert à compter les trajets de chaque jour.
  bool accepte(Trajet trip, {bool toutesDates = false}) =>
      _partDe(trip) &&
      _vaVers(trip) &&
      (toutesDates || date == null || memeJour(trip.departLe, date)) &&
      trip.placesLibres >= places &&
      (prixMin == null || trip.prix >= prixMin!) &&
      (prixMax == null || trip.prix <= prixMax!) &&
      (enLigne == null || trip.paiementEnLigne == enLigne);

  List<Trajet> appliquer(List<Trajet> offres) {
    final found = [
      for (final trip in offres)
        if (accepte(trip)) trip,
    ];
    // Les offres arrivent déjà dans l'ordre des départs.
    if (tri == TriTrajets.prix) {
      final order = {for (final (i, trip) in found.indexed) trip.id: i};
      found.sort((a, b) {
        final byPrice = a.prix.compareTo(b.prix);
        return byPrice != 0 ? byPrice : order[a.id]!.compareTo(order[b.id]!);
      });
    }
    return found;
  }

  /// Quand rien ne correspond : ce qui s'en approche le plus, et pourquoi.
  List<({String raison, List<Trajet> trajets})> proches(
    List<Trajet> offres, {
    int max = 3,
  }) {
    final taken = <String>{};
    List<Trajet> pick(bool Function(Trajet trip) test) {
      final found = [
        for (final trip in offres)
          if (trip.placesLibres > 0 && !taken.contains(trip.id) && test(trip))
            trip,
      ];
      if (date case final date?) {
        int away(Trajet trip) =>
            (trip.departLe ?? date.add(const Duration(days: 999)))
                .difference(date.add(const Duration(hours: 12)))
                .inMinutes
                .abs();
        found.sort((a, b) => away(a).compareTo(away(b)));
      }
      final kept = found.take(max).toList();
      taken.addAll(kept.map((trip) => trip.id));
      return kept;
    }

    final hasRoute = depart.isNotEmpty || arrivee.isNotEmpty;
    final groups = [
      if (hasRoute && date != null)
        (
          raison: 'Le même trajet, un autre jour',
          trajets: pick(
            (trip) =>
                _partDe(trip) &&
                _vaVers(trip) &&
                !memeJour(trip.departLe, date),
          ),
        ),
      if (hasRoute)
        (
          raison: 'Le même trajet, hors de vos filtres',
          trajets: pick((trip) => _partDe(trip) && _vaVers(trip)),
        ),
      if (depart.isNotEmpty)
        (
          raison: 'Au départ ${deVille(depart)}',
          trajets: pick((trip) => _partDe(trip)),
        ),
      if (arrivee.isNotEmpty)
        (
          raison: 'Pour arriver à $arrivee',
          trajets: pick((trip) => _vaVers(trip)),
        ),
      if (!hasRoute)
        (raison: 'Les départs les plus proches', trajets: pick((_) => true)),
    ];
    return [
      for (final group in groups)
        if (group.trajets.isNotEmpty) group,
    ].take(2).toList();
  }
}
