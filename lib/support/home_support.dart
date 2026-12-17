import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/dashboard/app_drawer.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/papier/scenes.dart';
import 'package:trips/visiteur/contact.dart';
import 'package:trips/widgets/navigation.dart';

/// L'accueil des comptes « support ». Les demandes arrivent par e-mail : cette
/// page dit où les lire et ce que l'équipe peut faire.
class HomeSupport extends StatelessWidget {
  const HomeSupport({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: TripsSession.instance,
    builder: (context, _) {
      final name = TripsSession.instance.firstName;
      return PagePapier(
        route: supportRoute,
        nom: 'Assistance',
        espace: 40,
        entete: EnTetePage(
          titre: name.isEmpty ? 'Bonjour' : 'Bonjour $name',
          texte: 'Votre espace d’assistance.',
          decor: Decor.contact,
        ),
        children: [
          const NoteScotchee(
            icone: Icons.mail_outline_rounded,
            titre: 'Les demandes arrivent à $adresseAssistance',
            texte:
                'Le formulaire de contact prépare un e-mail avec le sujet, le '
                'nom et le message. Répondez depuis cette boîte.',
          ),
          Grille(
            min: 280,
            max: 3,
            egales: true,
            children: [
              _Aide(
                titre: 'Ce que voient les membres',
                texte: 'La page Contact et ses questions fréquentes.',
                lien: 'Ouvrir la page Contact',
                onTap: () => allerA(context, '/contact'),
              ),
              _Aide(
                titre: 'Les règles à citer',
                texte: 'Obligations, annulations et comportements interdits.',
                lien: 'Ouvrir les conditions',
                onTap: () => allerA(context, '/condition'),
              ),
              _Aide(
                titre: 'Annuler ou suspendre',
                texte:
                    'Seul un compte administrateur peut annuler un trajet, '
                    'une réservation ou suspendre un compte.',
                lien: 'Se déconnecter',
                onTap: () => seDeconnecter(context),
              ),
            ],
          ),
        ],
      );
    },
  );
}

class _Aide extends StatelessWidget {
  const _Aide({
    required this.titre,
    required this.texte,
    required this.lien,
    required this.onTap,
  });

  final String titre;
  final String texte;
  final String lien;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => PaperSheet(
    seed: titre.length,
    padding: const EdgeInsets.all(26),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TitreBloc(titre, taille: 24, texte: texte),
        const SizedBox(height: 18),
        CutLink(label: lien, onTap: onTap),
      ],
    ),
  );
}
