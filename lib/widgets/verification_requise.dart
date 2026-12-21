import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/dashboard/profil/etats.dart';
import 'package:trips/dashboard/verification_compte.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';

/// Avant de voyager sur YaPlace, l'équipe vérifie les documents :
/// - pour réserver une place, la carte nationale d'identité ;
/// - pour publier un trajet, la carte d'identité et le permis de conduire.

/// Ce qui manque encore pour réserver (passager) ou publier (conducteur). Une
/// liste vide : tout est vérifié.
List<({String titre, EtatVerif etat, bool permis})> documentsManquants({
  required bool conducteur,
}) {
  final checks = Verifications.de(TripsSession.instance);
  return [
    if (!checks.identite.ok)
      (
        titre: 'Carte nationale d’identité',
        etat: checks.identite,
        permis: false,
      ),
    if (conducteur && !checks.permis.ok)
      (titre: 'Permis de conduire', etat: checks.permis, permis: true),
  ];
}

/// Ouvre la page d'envoi d'une pièce.
Future<void> envoyerPiece(BuildContext context, {required bool permis}) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => VerificationCompte(permis: permis)),
    );

/// Laisse passer si les documents sont vérifiés ; sinon explique ce qui manque
/// et propose de l'envoyer. Renvoie `true` si on peut continuer.
Future<bool> exigerVerification(
  BuildContext context, {
  required bool conducteur,
}) async {
  final missing = documentsManquants(conducteur: conducteur);
  if (missing.isEmpty) return true;
  await montrerFeuille<void>(
    context,
    label: 'la vérification requise',
    largeur: 560,
    builder: (sheet) => CorpsFeuille(
      titre: conducteur
          ? 'Vérifiez vos documents pour publier'
          : 'Vérifiez votre identité pour réserver',
      texte: conducteur
          ? 'Pour la sécurité des passagers, chaque conducteur envoie sa carte '
                'nationale d’identité et son permis de conduire. L’équipe '
                'YaPlace les vérifie avant votre premier trajet.'
          : 'Pour la sécurité de tous, chaque passager envoie une photo de sa '
                'carte nationale d’identité. L’équipe YaPlace la vérifie avant '
                'votre première réservation.',
      actions: [
        TextButton(
          onPressed: () => Navigator.of(sheet).pop(),
          child: const Text('Plus tard'),
        ),
      ],
      children: [
        for (final item in missing)
          _LigneDocument(
            item.titre,
            item.etat,
            onEnvoyer: () {
              Navigator.of(sheet).pop();
              envoyerPiece(context, permis: item.permis);
            },
          ),
      ],
    ),
  );
  return false;
}

/// Le bandeau en haut de la page de publication, tant que les documents du
/// conducteur ne sont pas vérifiés.
class BandeauVerification extends StatelessWidget {
  const BandeauVerification({super.key, required this.conducteur});

  final bool conducteur;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: TripsSession.instance,
    builder: (context, _) {
      final missing = documentsManquants(conducteur: conducteur);
      if (missing.isEmpty) return const SizedBox.shrink();
      final waiting = missing.every((item) => item.etat == EtatVerif.enAttente);
      final next = missing.firstWhere(
        (item) => item.etat != EtatVerif.enAttente,
        orElse: () => missing.first,
      );
      return Padding(
        padding: const EdgeInsets.only(bottom: 26),
        child: NoteScotchee(
          ton: waiting ? NoteTon.info : NoteTon.attente,
          icone: waiting ? Icons.hourglass_top_rounded : Icons.badge_outlined,
          titre: waiting
              ? 'Vos documents sont en cours d’examen'
              : conducteur
              ? 'Documents à envoyer avant de publier'
              : 'Identité à vérifier avant de réserver',
          texte: waiting
              ? 'Vous pourrez ${conducteur ? 'publier' : 'réserver'} dès que '
                    'l’équipe les aura vérifiés.'
              : '${missing.map((item) => '${item.titre} : ${item.etat.label.toLowerCase()}').join(' · ')}.',
          action: waiting
              ? null
              : PaperButton(
                  label: next.permis
                      ? 'Envoyer mon permis'
                      : 'Envoyer ma carte d’identité',
                  icon: Icons.photo_camera_outlined,
                  onPressed: () => envoyerPiece(context, permis: next.permis),
                ),
        ),
      );
    },
  );
}

class _LigneDocument extends StatelessWidget {
  const _LigneDocument(this.titre, this.etat, {required this.onEnvoyer});

  final String titre;
  final EtatVerif etat;
  final VoidCallback onEnvoyer;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      children: [
        Icon(
          etat == EtatVerif.enAttente
              ? Icons.hourglass_top_rounded
              : Icons.badge_outlined,
          color: TripsColors.moss,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                titre,
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                etat == EtatVerif.enAttente
                    ? 'Envoyé, en cours d’examen par l’équipe'
                    : etat.label,
                style: const TextStyle(
                  color: TripsColors.muted,
                  fontSize: 14.5,
                ),
              ),
            ],
          ),
        ),
        if (etat != EtatVerif.enAttente)
          PaperButton(
            label: etat.rendu ? 'Renvoyer' : 'Envoyer',
            icon: Icons.photo_camera_outlined,
            onPressed: onEnvoyer,
          ),
      ],
    ),
  );
}
