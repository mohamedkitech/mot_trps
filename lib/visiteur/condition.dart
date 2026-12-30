import 'package:material_ui/material_ui.dart';
import 'package:trips/visiteur/legal_page.dart';

class Condition extends StatelessWidget {
  const Condition({super.key});

  @override
  Widget build(BuildContext context) => const LegalPage(
    route: '/condition',
    title: 'Conditions d’utilisation',
    updatedAt: '29 décembre 2026',
    introduction: 'Ces conditions expliquent les règles d’utilisation de YaPlace. Prenez-en connaissance avant de publier ou de réserver un trajet.',
    sections: [
      LegalSection(
        title: 'Acceptation des conditions',
        body: 'L’utilisation de YaPlace implique l’acceptation complète des présentes conditions. Si vous ne les acceptez pas, veuillez ne pas utiliser la plateforme.',
      ),
      LegalSection(
        title: 'Création de compte',
        body: 'Pour utiliser certains services, vous devez créer un compte et le garder à jour. Vous vous engagez à :',
        bullets: [
          'Avoir 18 ans ou plus : votre date de naissance est demandée à l’inscription.',
          'Fournir des informations exactes et à jour.',
          'Vérifier votre adresse e-mail et votre numéro de téléphone lorsque cela est demandé.',
          'Protéger vos identifiants et signaler toute utilisation non autorisée de votre compte.',
        ],
      ),
      LegalSection(
        title: 'Obligations des conducteurs',
        body: 'En publiant un trajet, le conducteur s’engage à :',
        bullets: [
          'Posséder un permis de conduire valide et les assurances requises.',
          'Fournir des informations exactes sur le trajet, le véhicule et les places disponibles.',
          'Respecter le code de la route et maintenir son véhicule en bon état.',
          'Traiter les passagers avec respect et se présenter au lieu et à l’heure convenus.',
        ],
      ),
      LegalSection(
        title: 'Obligations des passagers',
        body: 'En réservant une place, le passager s’engage à :',
        bullets: [
          'Fournir des informations exactes lors de la réservation.',
          'Respecter les horaires et le lieu de départ convenus.',
          'Respecter le conducteur, les autres passagers et le véhicule.',
          'Ne transporter ni proposer de produits interdits ou dangereux.',
        ],
      ),
      LegalSection(
        title: 'Paiements et réservations',
        body: 'YaPlace est gratuit : aucun paiement n’est encaissé sur le site et aucune commission n’est prise. Le prix de chaque place est affiché avant la confirmation ; le passager le règle directement au conducteur. À l’embarquement, le passager donne au conducteur le code à quatre chiffres de son billet : ce code confirme seulement qu’il est monté.',
      ),
      LegalSection(
        title: 'Annulation de trajet',
        body: 'Les conditions et conséquences d’une annulation dépendent du moment de l’annulation et des règles indiquées lors de la réservation.',
        bullets: [
          'Seule l’équipe YaPlace peut annuler un trajet ou une réservation, à la demande du passager ou du conducteur ; tout remboursement applicable suit les conditions affichées.',
          'Le conducteur doit prévenir l’équipe YaPlace et les passagers concernés dès que possible s’il ne peut pas assurer le trajet.',
          'En cas de force majeure, les parties sont invitées à se tenir informées et à contacter le service client pour examiner la situation.',
        ],
      ),
      LegalSection(
        title: 'Comportements interdits',
        body: 'Il est interdit d’utiliser YaPlace pour :',
        bullets: [
          'Commettre une fraude ou fournir une fausse identité.',
          'Harceler, menacer ou discriminer une autre personne.',
          'Publier ou transmettre du contenu illégal.',
          'Contourner les règles, perturber le service ou en faire un usage abusif.',
        ],
      ),
      LegalSection(
        title: 'Suspension ou suppression de compte',
        body: 'YaPlace peut suspendre ou supprimer un compte en cas de violation des présentes règles, de risque pour la communauté ou d’obligation légale. Lorsque cela est possible, l’utilisateur est informé du motif et des moyens de contacter le service client.',
      ),
      LegalSection(
        title: 'Limitation de responsabilité',
        body: 'YaPlace met en relation conducteurs et passagers et facilite la gestion des trajets ; chaque conducteur et passager demeure responsable de ses propres actes et obligations. Dans les limites permises par la loi, YaPlace n’est pas responsable des événements survenant pendant un trajet et échappant à son contrôle. Cette disposition ne limite pas les droits auxquels la loi interdit de renoncer.',
      ),
      LegalSection(
        title: 'Contact',
        body: 'Pour toute question au sujet de ces conditions, contactez notre équipe :',
        bullets: [
          'E-mail : support@trips.ci',
          'Page Contact : le formulaire prépare votre message.',
        ],
      ),
    ],
  );
}
