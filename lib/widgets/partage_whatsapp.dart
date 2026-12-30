import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/pieces.dart';
import 'package:url_launcher/url_launcher.dart';

/// L'adresse publique du site, pour les liens envoyés hors de l'appli.
const adresseSite = 'https://convoitrips.vercel.app';

/// Un lien qui ouvre la recherche déjà remplie, et le trajet s'il est nommé.
String lienRecherche({
  String depart = '',
  String arrivee = '',
  DateTime? date,
  String trajetId = '',
}) {
  final query = {
    if (depart.isNotEmpty) 'depart': depart,
    if (arrivee.isNotEmpty) 'arrivee': arrivee,
    if (date != null)
      'date':
          '${date.year}-${'${date.month}'.padLeft(2, '0')}-'
          '${'${date.day}'.padLeft(2, '0')}',
    if (trajetId.isNotEmpty) 'trajet': trajetId,
  };
  final text = [
    for (final MapEntry(:key, :value) in query.entries)
      '$key=${Uri.encodeComponent(value)}',
  ].join('&');
  return '$adresseSite/#/rechercher${text.isEmpty ? '' : '?$text'}';
}

String _jour(DateTime? date) =>
    date == null ? 'date à confirmer' : dateLongue(date);

/// L'annonce d'un trajet, à envoyer à qui cherche une place.
String messageTrajet(Trajet trip) => [
  '🚗 ${trip.route}',
  '${majuscule(_jour(trip.departLe))} à ${trip.heure}',
  'Départ : ${trip.lieuDepart}',
  'Arrivée : ${trip.lieuArrivee}',
  '${montant(trip.prix)} par place, '
      '${pluriel(trip.placesLibres, 'place libre', plusieurs: 'places libres')}',
  '',
  'Réservez sur YaPlace :',
  lienRecherche(
    depart: trip.villeDepart,
    arrivee: trip.villeArrivee,
    date: trip.departLe,
    trajetId: trip.id,
  ),
].join('\n');

/// Le voyage d'un passager, pour un proche. Le code d'embarquement n'y est
/// jamais : il ne se dit qu'au conducteur.
String messageVoyage(Resa resa, {Trajet? trajet, String conducteur = ''}) => [
  'Je voyage avec YaPlace.',
  '🚗 ${resa.route}',
  '${majuscule(_jour(resa.departLe))} à ${resa.heure}',
  'Départ : ${resa.lieuDepart}',
  'Arrivée : ${resa.lieuArrivee}',
  if (conducteur.isNotEmpty) 'Conducteur : $conducteur',
  if (trajet != null)
    'Voiture : ${[trajet.voiture, if (trajet.couleur.isNotEmpty) trajet.couleur.toLowerCase(), if (trajet.immatriculation.isNotEmpty) trajet.immatriculation].join(', ')}',
].join('\n');

/// Un trajet demandé, pour trouver un conducteur.
String messageSouhait({
  required String depart,
  required String arrivee,
  required DateTime? jour,
  required int places,
}) => [
  '🙋 ${pluriel(places, 'place demandée', plusieurs: 'places demandées')} : '
      '$depart → $arrivee',
  majuscule(_jour(jour)),
  '',
  'Vous faites cette route ? Proposez votre trajet sur YaPlace :',
  '$adresseSite/#/annonce',
].join('\n');

/// Ouvre WhatsApp avec [message]. La personne choisit elle-même à qui l'envoyer.
Future<void> partagerSurWhatsApp(BuildContext context, String message) async {
  var opened = false;
  try {
    opened = await launchUrl(
      Uri.parse('https://wa.me/?text=${Uri.encodeComponent(message)}'),
      mode: LaunchMode.externalApplication,
    );
  } on Object {
    // Le message ci-dessous suffit.
  }
  if (!opened && context.mounted) {
    annoncer(context, 'WhatsApp ne s’est pas ouvert.', erreur: true);
  }
}

class BoutonWhatsApp extends StatelessWidget {
  const BoutonWhatsApp({
    super.key,
    required this.message,
    this.label = 'Partager sur WhatsApp',
  });

  /// Écrit au moment du clic : les places ont pu changer.
  final String Function() message;
  final String label;

  @override
  Widget build(BuildContext context) => PaperButton(
    label: label,
    icon: Icons.share_rounded,
    tone: PaperTone.paper,
    onPressed: () => partagerSurWhatsApp(context, message()),
  );
}
