import 'package:material_ui/material_ui.dart';
import 'package:trips/visiteur/legal_page.dart';

class Politique extends StatelessWidget {
  const Politique({super.key});

  @override
  Widget build(BuildContext context) => const LegalPage(
    route: '/politique',
    title: 'Confidentialité',
    updatedAt: '29 décembre 2026',
    introduction: 'YaPlace respecte votre vie privée. Cette page présente les données personnelles susceptibles d’être utilisées, pourquoi elles le sont et les choix qui s’offrent à vous.',
    sections: [
      LegalSection(
        title: 'Introduction',
        body: 'YaPlace s’engage à protéger les données personnelles de ses utilisateurs et à les traiter avec transparence, conformément aux règles applicables en matière de protection des données.',
      ),
      LegalSection(
        title: 'Données collectées',
        body: 'Selon les fonctionnalités que vous utilisez, YaPlace peut traiter les catégories d’informations suivantes :',
        bullets: [
          'Informations personnelles : nom, prénom, date de naissance, adresse e-mail, numéro de téléphone et photo de profil. La date de naissance sert à vérifier que vous avez 18 ans ou plus ; seules vous et l’équipe YaPlace pouvez la consulter.',
          'Informations de compte : historique des trajets, réservations, avis et notes.',
          'Informations de réservation : le prénom de chaque voyageur et sa catégorie (adulte, femme enceinte, mineur ou enfant). Le conducteur du trajet et l’équipe YaPlace les voient.',
          'Trajets souhaités : villes, jour et nombre de places. Seul un total par trajet est public, sans aucun nom.',
          'Données techniques : adresse IP, navigateur, appareil utilisé et journaux de connexion.',
        ],
      ),
      LegalSection(
        title: 'Utilisation des données',
        body: 'Ces informations peuvent être utilisées pour :',
        bullets: [
          'Créer et administrer votre compte utilisateur.',
          'Gérer les trajets, les réservations et les échanges nécessaires entre participants.',
          'Sécuriser la plateforme et prévenir les fraudes ou les usages abusifs.',
          'Améliorer les services et comprendre leur fonctionnement.',
          'Vous envoyer des notifications liées au compte ou à vos trajets.',
        ],
      ),
      LegalSection(
        title: 'Partage des données',
        body: 'YaPlace ne vend jamais vos données personnelles. Certaines informations utiles peuvent être communiquées de manière limitée :',
        bullets: [
          'Aux conducteurs concernés, pour organiser une réservation.',
          'Aux passagers concernés, pour préparer le trajet réservé.',
          'Aux visiteurs du site, même sans compte, pour les trajets en ligne : villes, lieux de rendez-vous, date, prix, places, modèle et couleur de la voiture. Le nom, les coordonnées du conducteur et la plaque de sa voiture n’y figurent pas.',
          'Aux autorités compétentes lorsqu’une obligation légale l’exige.',
        ],
      ),
      LegalSection(
        title: 'Sécurité',
        body: 'YaPlace applique des mesures de protection adaptées pour limiter les accès non autorisés et protéger les informations traitées, notamment :',
        bullets: [
          'Chiffrement des données lorsque les services et protocoles utilisés le permettent.',
          'Sécurisation de l’authentification, notamment via Firebase Authentication lorsque ce service est utilisé.',
          'Hébergement auprès de fournisseurs disposant de mesures de sécurité adaptées.',
          'Contrôles d’accès destinés à limiter les données consultables aux personnes autorisées.',
        ],
      ),
      LegalSection(
        title: 'Vos droits',
        body: 'Sous réserve des règles applicables, vous pouvez demander à :',
        bullets: [
          'Consulter les données personnelles associées à votre compte.',
          'Faire corriger les informations inexactes ou incomplètes.',
          'Obtenir une copie de vos données dans un format accessible.',
          'Demander la suppression de votre compte et de vos données, sous réserve des obligations légales de conservation.',
        ],
      ),
      LegalSection(
        title: 'Cookies',
        body: 'Sur l’interface web, des cookies ou technologies similaires peuvent être utilisés pour maintenir la connexion, mémoriser vos préférences et mesurer l’audience. Vous pouvez gérer les cookies depuis les réglages de votre navigateur ; certains choix peuvent affecter le fonctionnement de certaines fonctionnalités.',
      ),
      LegalSection(
        title: 'Mesure d’audience et suivi des erreurs',
        body: 'Pour comprendre l’usage de YaPlace et corriger ses problèmes, nous faisons appel à deux prestataires, dont les serveurs sont situés aux États-Unis :',
        bullets: [
          'PostHog, pour les statistiques d’usage : pages consultées, actions effectuées dans l’application et le site. Avant la connexion, ces données sont anonymes. Une fois connecté, elles sont rattachées à l’identifiant technique de votre compte, à votre rôle, à votre date d’inscription et à l’état de vos vérifications. Ni votre nom, ni votre e-mail, ni votre numéro de téléphone ne sont transmis.',
          'Sentry, pour le suivi des erreurs : lorsqu’une erreur survient, une description technique (type d’appareil, version de l’application, pages ouvertes juste avant) est envoyée, sans donnée personnelle.',
          'Vous pouvez demander la suppression des données de mesure associées à votre compte en nous écrivant à l’adresse ci-dessous.',
        ],
      ),
      LegalSection(
        title: 'Contact relatif à la confidentialité',
        body: 'Pour toute question ou demande relative à vos données personnelles, écrivez-nous à privacy@trips.ci. Pour une demande générale ou une question sur votre compte, vous pouvez aussi contacter support@trips.ci.',
      ),
    ],
  );
}
