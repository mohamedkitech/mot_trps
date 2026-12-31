import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:trips/controller/base.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/espace_membre.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/papier/champs.dart';

/// L'annonce en cours d'écriture. Le formulaire la remplit, le billet
/// l'imprime.
class Brouillon extends ChangeNotifier {
  Brouillon() {
    for (final field in [nom, plaque, prix, precisionBagage]) {
      field.addListener(notifyListeners);
    }
  }

  /// Choisie à la place d'une voiture enregistrée.
  static const louee = '__voiture_louee__';

  static const comptant = 'Paiement comptant';

  String villeDepart = '';
  String? lieuDepart;
  String villeArrivee = '';
  String? lieuArrivee;
  DateTime? date;
  TimeOfDay? heure;

  /// `null` tant que rien n'est choisi, [louee], ou l'identifiant d'une voiture
  /// enregistrée.
  String? voiture;
  final nom = TextEditingController();
  final plaque = TextEditingController();
  final prix = TextEditingController();
  String couleur = '';
  int capacite = 7;
  int places = 1;

  bool sacVoyage = false;

  /// Les bagages acceptés, sans compter le sac de voyage.
  int bagages = 1;
  static const maxBagages = 20;

  /// Quels bagages : « valise, carton ». Facultatif.
  final precisionBagage = TextEditingController();

  /// Ni bagage, ni sac.
  bool get aucunBagage => bagages == 0 && !sacVoyage;
  bool fumeur = false;
  String retard = '10 min';

  /// Mois ouvert par le calendrier : celui de l'aller, pour un retour.
  DateTime? dateProposee;

  /// Une copie indépendante : ce qu'un visiteur a écrit survit à la page
  /// pendant qu'il se connecte.
  Brouillon copie() => Brouillon()
    ..villeDepart = villeDepart
    ..lieuDepart = lieuDepart
    ..villeArrivee = villeArrivee
    ..lieuArrivee = lieuArrivee
    ..date = date
    ..heure = heure
    ..voiture = voiture
    ..nom.text = nom.text
    ..plaque.text = plaque.text
    ..prix.text = prix.text
    ..couleur = couleur
    ..capacite = capacite
    ..places = places
    ..sacVoyage = sacVoyage
    ..bagages = bagages
    ..precisionBagage.text = precisionBagage.text
    ..fumeur = fumeur
    ..retard = retard
    ..dateProposee = dateProposee;

  void changer(VoidCallback change) {
    change();
    notifyListeners();
  }

  @override
  void dispose() {
    nom.dispose();
    plaque.dispose();
    prix.dispose();
    precisionBagage.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Lectures
  // ---------------------------------------------------------------------------

  static Ville? _ville(String name) {
    if (name.isEmpty) return null;
    final key = sansAccents(name);
    for (final city in EspaceMembre.instance.villes) {
      if (city.cle == key) return city;
    }
    return null;
  }

  /// Ajoute un point de rendez-vous à [ville], dans la table `villes`, puis le
  /// choisit pour le départ ou l'arrivée. Un lieu déjà connu est seulement
  /// choisi.
  Future<void> ajouterLieu(String lieu, {required bool arrivee}) async {
    final name = lieu.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name.length < 2) throw StateError('Écrivez le nom du lieu.');
    final city = _ville(arrivee ? villeArrivee : villeDepart);
    if (city == null) throw StateError('Choisissez d’abord la ville.');
    String? known;
    for (final place in city.lieux) {
      if (sansAccents(place) == sansAccents(name)) known = place;
    }
    if (known == null) {
      await Base.firestore.collection('villes').doc(city.id).update({
        'lieux_ville': FieldValue.arrayUnion([name]),
      });
    }
    changer(() {
      if (arrivee) {
        lieuArrivee = known ?? name;
      } else {
        lieuDepart = known ?? name;
      }
    });
  }

  List<String> get lieuxDepart => _ville(villeDepart)?.lieux ?? const [];
  List<String> get lieuxArrivee => _ville(villeArrivee)?.lieux ?? const [];

  DateTime? get departLe => date == null || heure == null
      ? null
      : DateTime(
          date!.year,
          date!.month,
          date!.day,
          heure!.hour,
          heure!.minute,
        );

  /// Le prix maximum de ce trajet, ou `null` tant qu'il n'est pas connu.
  int? get plafond => EspaceMembre.instance.bareme?.plafond(
    _ville(villeDepart)?.nom ?? villeDepart,
    _ville(villeArrivee)?.nom ?? villeArrivee,
  );

  /// Comment ce prix maximum est calculé.
  String get calculPlafond =>
      EspaceMembre.instance.bareme?.explication(
        _ville(villeDepart)?.nom ?? villeDepart,
        _ville(villeArrivee)?.nom ?? villeArrivee,
      ) ??
      '';

  /// Les prix qu'on peut choisir au curseur : de 100 en 100, jusqu'au
  /// plafond exact.
  static List<int> paliers(int plafond) => [
    for (var value = pasPrix; value < plafond; value += pasPrix) value,
    plafond,
  ];

  static const pasPrix = 100;

  /// Le prix proposé au départ : les trois quarts du plafond, à la centaine.
  static int prixPropose(int plafond) => plafond <= pasPrix
      ? plafond
      : ((plafond * .75 / pasPrix).round() * pasPrix).clamp(pasPrix, plafond);

  void choisirPrix(int value) {
    if (prixSaisi == value) return;
    prix.text = '$value';
  }

  /// Le prix saisi, entier quand il tombe juste.
  num? get prixSaisi {
    final value = double.tryParse(
      prix.text.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.'),
    );
    if (value == null || !value.isFinite || value <= 0) return null;
    return value == value.roundToDouble() ? value.toInt() : value;
  }

  bool get _trajetPret =>
      lieuxDepart.contains(lieuDepart) &&
      lieuxArrivee.contains(lieuArrivee) &&
      !memeLieu &&
      (departLe?.isAfter(DateTime.now()) ?? false);

  bool get _voiturePrete =>
      voiture != null &&
      nom.text.trim().isNotEmpty &&
      plaque.text.trim().isNotEmpty &&
      (voiture != louee || couleur.isNotEmpty) &&
      places > 0 &&
      prixAccepte;

  /// Le prix est choisi et ne dépasse pas le plafond.
  bool get prixAccepte {
    final (price, cap) = (prixSaisi, plafond);
    return price != null && cap != null && price <= cap;
  }

  bool complete(int etape) => switch (etape) {
    0 => _trajetPret,
    1 => _voiturePrete,
    _ => true,
  };

  bool get memeVille =>
      villeDepart.isNotEmpty &&
      sansAccents(villeDepart) == sansAccents(villeArrivee);

  /// Le départ et l'arrivée au même endroit : un trajet dans la même ville
  /// doit aller d'un lieu à un autre.
  bool get memeLieu =>
      memeVille &&
      lieuDepart != null &&
      sansAccents(lieuDepart!) == sansAccents(lieuArrivee ?? '');

  /// La première étape à reprendre, ou `null` quand tout est prêt.
  int? get etapeIncomplete => !_trajetPret
      ? 0
      : !_voiturePrete
      ? 1
      : null;

  /// Part des réponses déjà données, de 0 à 1.
  double avance(int etape) {
    final answers = [
      villeDepart.isNotEmpty,
      lieuDepart != null,
      villeArrivee.isNotEmpty,
      lieuArrivee != null,
      date != null,
      heure != null,
      voiture != null,
      nom.text.trim().isNotEmpty && plaque.text.trim().isNotEmpty,
      prixAccepte,
      etape > 2,
    ];
    return answers.where((done) => done).length / (answers.length + 1);
  }

  List<String> get preferences =>
      Trajet('', {'references': _references}).preferences;

  Map<String, dynamic> get _references => {
    'aucun_bagage': aucunBagage,
    'sac_voyage': sacVoyage,
    'plus_bagage': {
      'nombre': bagages,
      if (bagages > 0 && precisionBagage.text.trim().isNotEmpty)
        'precision': precisionBagage.text.trim(),
    },
    'espace_fumeur': fumeur,
    'retard': retard,
  };

  /// Le document de la collection `annonces`.
  Map<String, dynamic> document({required String uid, required String email}) {
    final departure = departLe!;
    return {
      'ville_depart': {
        'nom_ville_dep': _ville(villeDepart)?.nom ?? villeDepart,
        'lieu_depart': lieuDepart,
        'heure_depart': PaperHeure.texte(heure!),
        'date_depart': dateChiffres(departure),
        'depart_at': Timestamp.fromDate(departure),
      },
      'ville_arrivee': {
        'nom_ville_arr': _ville(villeArrivee)?.nom ?? villeArrivee,
        'lieu_arrivee': lieuArrivee,
      },
      'voiture': {
        'nom_voiture': nom.text.trim(),
        'nb_places': places,
        'prix': prixSaisi,
        'immatriculation': plaque.text.trim(),
        'couleur': couleur,
        // Le choix du paiement viendra plus tard : le passager règle le
        // conducteur directement.
        'systeme_paie': comptant,
      },
      'references': _references,
      'date_creation': FieldValue.serverTimestamp(),
      'statut_annonce': {'activer': true, 'annuler': false, 'terminer': false},
      'nombre_reservations': 0,
      'email_conducteur': email,
      'id_conducteur': uid,
      if (voiture != louee) 'id_voiture': voiture,
    };
  }

  // ---------------------------------------------------------------------------
  // Remplissages
  // ---------------------------------------------------------------------------

  // Le départ et l'arrivée peuvent être dans la même ville : un trajet de
  // Riviera 2 à Angré reste dans Cocody.
  void choisirDepart(String city) => changer(() {
    if (city != villeDepart) lieuDepart = null;
    villeDepart = city;
    if (lieuxDepart.length == 1) lieuDepart = lieuxDepart.single;
  });

  void choisirArrivee(String city) => changer(() {
    if (city != villeArrivee) lieuArrivee = null;
    villeArrivee = city;
    if (lieuxArrivee.length == 1) lieuArrivee = lieuxArrivee.single;
  });

  void inverser() => changer(_swap);

  void _swap() {
    final (city, place) = (villeDepart, lieuDepart);
    villeDepart = villeArrivee;
    lieuDepart = lieuArrivee;
    villeArrivee = city;
    lieuArrivee = place;
  }

  void choisirVoiture(Vehicule car) => changer(() {
    voiture = car.id;
    nom.text = car.nom;
    plaque.text = car.immatriculation;
    couleur = car.couleur;
    capacite = car.places;
    places = car.places;
  });

  void choisirLouee() {
    if (voiture == louee) return;
    changer(() {
      voiture = louee;
      nom.clear();
      plaque.clear();
      couleur = '';
      capacite = 7;
      places = 1;
    });
  }

  void vider() => changer(() {
    villeDepart = villeArrivee = '';
    lieuDepart = lieuArrivee = null;
    date = dateProposee = null;
    heure = null;
    voiture = null;
    nom.clear();
    plaque.clear();
    prix.clear();
    couleur = '';
    capacite = 7;
    places = 1;
    sacVoyage = fumeur = false;
    bagages = 1;
    precisionBagage.clear();
    retard = '10 min';
  });

  /// Le chemin inverse, avec la même voiture et le même prix. Il ne reste que
  /// la date et l'heure à donner.
  void retour() => changer(() {
    _swap();
    dateProposee = date;
    date = null;
    heure = null;
  });

  /// Repart d'un trajet déjà publié.
  void reprendre(Trajet trip) {
    vider();
    changer(() {
      villeDepart = _ville(trip.villeDepart)?.nom ?? '';
      villeArrivee = _ville(trip.villeArrivee)?.nom ?? '';
      if (lieuxDepart.contains(trip.lieuDepart)) lieuDepart = trip.lieuDepart;
      if (lieuxArrivee.contains(trip.lieuArrivee)) {
        lieuArrivee = trip.lieuArrivee;
      }
      final id = texteDe(trip.data['id_voiture']);
      final owned = EspaceMembre.instance.vehicules.where(
        (car) => car.id == id,
      );
      if (owned.isNotEmpty) {
        choisirVoiture(owned.first);
      } else {
        choisirLouee();
        nom.text = texteDe(carteDe(trip.data['voiture'])['nom_voiture']);
        plaque.text = trip.immatriculation;
        couleur = trip.couleur;
      }
      places = trip.placesTotal.clamp(1, capacite);
      if (trip.prix > 0) prix.text = '${trip.prix}';
      final references = carteDe(trip.data['references']);
      sacVoyage = references['sac_voyage'] == true;
      final luggage = references['plus_bagage'];
      // Les annonces d'avant disent « plusieurs » sans donner de nombre.
      bagages = luggage is Map
          ? trip.nombreBagages.clamp(0, maxBagages)
          : luggage == true
          ? 2
          : references['aucun_bagage'] == true || sacVoyage
          ? 0
          : 1;
      precisionBagage.text = trip.precisionBagage;
      fumeur = references['espace_fumeur'] == true;
      retard = texteDe(references['retard']).startsWith('20')
          ? '20 min'
          : '10 min';
    });
  }
}
