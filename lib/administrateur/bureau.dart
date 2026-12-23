import 'package:material_ui/material_ui.dart';
import 'package:trips/administrateur/admin_widgets.dart';
import 'package:trips/administrateur/croissance_utilisateurs.dart';
import 'package:trips/controller/admin_service.dart';
import 'package:trips/controller/espace_admin.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/controller/suivi_erreurs.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/papier/scenes.dart';
import 'package:trips/theme/trips_theme.dart';

/// Le bureau : ce qui attend une décision, puis l'état de la plateforme.
class BureauAdmin extends StatelessWidget {
  const BureauAdmin({super.key});

  static void _open(OngletAdmin tab) => ongletAdmin.value = tab;

  @override
  Widget build(BuildContext context) {
    final name = TripsSession.instance.firstName;
    return PageAdmin(
      titre: name.isEmpty ? 'Bonjour' : 'Bonjour $name',
      decor: Decor.admin,
      espace: 54,
      flux: const [
        FluxAdmin.comptes,
        FluxAdmin.trajets,
        FluxAdmin.reservations,
        FluxAdmin.avis,
        FluxAdmin.dossiers,
        FluxAdmin.demandes,
      ],
      texte: (espace) {
        final files = espace.dossiersEnAttente.length;
        final cases = espace.litiges.length;
        if (files + cases == 0) return 'Rien n’attend votre décision.';
        return '${[if (files > 0) pluriel(files, 'dossier à vérifier', plusieurs: 'dossiers à vérifier'), if (cases > 0) pluriel(cases, 'réservation à examiner', plusieurs: 'réservations à examiner')].join(' et ')}.';
      },
      builder: (context, espace) {
        final accounts = [
          for (final account in espace.comptes)
            if (!account.archive) account,
        ];
        final drivers = accounts
            .where((account) => account.dossier == EtatDossier.verifie)
            .length;
        final online = espace.trajets.where((trip) => trip.enLigne).length;
        final driving = [
          for (final trip in espace.trajets)
            if (trip.enRoute) trip,
        ];
        return [
          if (espace.dossiersEnAttente.isNotEmpty || espace.litiges.isNotEmpty)
            _ATraiter(espace: espace),
          Grille(
            min: 150,
            children: [
              Statistique(
                valeur: accounts.length,
                label: accounts.length > 1 ? 'comptes' : 'compte',
                icone: Icons.people_alt_outlined,
                seed: 1,
                onTap: () => _open(OngletAdmin.comptes),
              ),
              Statistique(
                valeur: drivers,
                label: drivers > 1
                    ? 'conducteurs vérifiés'
                    : 'conducteur vérifié',
                icone: Icons.verified_outlined,
                seed: 2,
                onTap: () => _open(OngletAdmin.dossiers),
              ),
              Statistique(
                valeur: online,
                label: online > 1 ? 'trajets en ligne' : 'trajet en ligne',
                icone: Icons.route_outlined,
                seed: 3,
                onTap: () => _open(OngletAdmin.trajets),
              ),
              Statistique(
                valeur: espace.reservations.length,
                label: espace.reservations.length > 1
                    ? 'réservations'
                    : 'réservation',
                icone: Icons.confirmation_number_outlined,
                seed: 4,
                onTap: () => _open(OngletAdmin.reservations),
              ),
            ],
          ),
          if (driving.isNotEmpty) _EnRoute(trajets: driving, espace: espace),
          CroissanceUtilisateurs(
            inscriptions: [
              for (final account in espace.comptes) account.depuis,
            ],
          ),
          Grille(
            min: 340,
            max: 2,
            gap: 26,
            children: [
              SemainePapier(
                titre: 'Inscriptions',
                dates: [for (final account in espace.comptes) account.depuis],
                nom: 'nouveau compte',
                noms: 'nouveaux comptes',
                onTap: () => _open(OngletAdmin.comptes),
              ),
              SemainePapier(
                titre: 'Réservations',
                dates: [for (final resa in espace.reservations) resa.faiteLe],
                nom: 'réservation',
                noms: 'réservations',
                couleur: TripsColors.tomato,
                onTap: () => _open(OngletAdmin.reservations),
              ),
            ],
          ),
          if (espace.avis.isNotEmpty) _DerniersAvis(espace: espace),
          const _TestSentry(),
        ];
      },
    );
  }
}

/// Un bouton discret, réservé à l'équipe : il déclenche une erreur volontaire
/// pour vérifier qu'elle arrive bien dans Sentry.
class _TestSentry extends StatelessWidget {
  const _TestSentry();

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      onPressed: erreurDeTestSentry,
      icon: const Icon(Icons.bug_report_outlined),
      label: const Text('Envoyer une erreur de test à Sentry'),
      style: TextButton.styleFrom(foregroundColor: TripsColors.muted),
    ),
  );
}

/// Deux piles côte à côte : les permis à contrôler et les réservations
/// signalées.
class _ATraiter extends StatelessWidget {
  const _ATraiter({required this.espace});

  final EspaceAdmin espace;

  @override
  Widget build(BuildContext context) {
    final files = espace.dossiersEnAttente;
    final cases = espace.litiges;
    return Grille(
      min: 340,
      max: 2,
      gap: 30,
      children: [
        if (files.isNotEmpty)
          _Pile(
            titre: 'Permis à vérifier',
            compte: files.length,
            lien: 'Ouvrir les dossiers',
            onTap: () => BureauAdmin._open(OngletAdmin.dossiers),
            lignes: [
              for (final account in files.take(4))
                _Ligne(
                  avatar: PaperAvatar(account.nomOu(account.email), size: 42),
                  titre: account.nomOu(account.email),
                  texte: account.demandeLe == null
                      ? 'Demande non datée'
                      : 'Demande du ${dateLongue(account.demandeLe!)}',
                ),
            ],
          ),
        if (cases.isNotEmpty)
          _Pile(
            titre: 'Réservations signalées',
            compte: cases.length,
            lien: 'Ouvrir les demandes',
            onTap: () => BureauAdmin._open(switch (espace) {
              _ when espace.ouvertes(TypeDemande.reclamation) > 0 =>
                OngletAdmin.reclamations,
              _ when espace.ouvertes(TypeDemande.probleme) > 0 =>
                OngletAdmin.problemes,
              _ => OngletAdmin.remboursements,
            }),
            lignes: [
              for (final resa in cases.take(4))
                _Ligne(
                  avatar: const Icon(
                    Icons.flag_rounded,
                    color: TripsColors.tomato,
                    size: 28,
                  ),
                  titre: resa.route,
                  texte:
                      '${{for (final item in espace.demandesSur(resa.id))
                        if (item.ouverte) item.type.label}.join(', ')}'
                      ' · ${espace.nomDe(resa.passagerId, secours: resa.passagerEmail)}',
                ),
            ],
          ),
      ],
    );
  }
}

class _Pile extends StatelessWidget {
  const _Pile({
    required this.titre,
    required this.compte,
    required this.lignes,
    required this.lien,
    required this.onTap,
  });

  final String titre;
  final int compte;
  final List<Widget> lignes;
  final String lien;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => PaperSheet(
    seed: titre.length,
    tape: true,
    padding: const EdgeInsets.fromLTRB(26, 30, 26, 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(titre, style: TripsType.display(28, height: 1.05)),
            ),
            PaperCount(compte),
          ],
        ),
        const SizedBox(height: 10),
        for (final (i, line) in lignes.indexed) ...[
          if (i > 0) const Divider(height: 1, color: TripsColors.lineSoft),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 13),
            child: line,
          ),
        ],
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: PaperButton(label: lien, onPressed: onTap),
        ),
      ],
    ),
  );
}

class _Ligne extends StatelessWidget {
  const _Ligne({
    required this.avatar,
    required this.titre,
    required this.texte,
  });

  final Widget avatar;
  final String titre;
  final String texte;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      SizedBox(width: 46, child: Center(child: avatar)),
      const SizedBox(width: 14),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              titre,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            Text(
              texte,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: TripsColors.inkSoft,
                fontSize: 14.5,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

/// Les voitures qui roulent en ce moment.
class _EnRoute extends StatelessWidget {
  const _EnRoute({required this.trajets, required this.espace});

  final List<Trajet> trajets;
  final EspaceAdmin espace;

  @override
  Widget build(BuildContext context) => PaperSheet(
    seed: 33,
    color: TripsColors.forest,
    padding: const EdgeInsets.fromLTRB(28, 28, 28, 28),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Sur la route en ce moment',
          style: TripsType.display(28, height: 1.05, color: TripsColors.paper),
        ),
        const SizedBox(height: 20),
        Grille(
          max: 3,
          children: [
            for (final trip in trajets.take(6))
              RouteThread(
                from: trip.villeDepart,
                to: trip.villeArrivee,
                fromDetail: 'Parti ${trip.quand}',
                toDetail:
                    'Avec ${espace.nomDe(trip.conducteurId, secours: trip.conducteurEmail)}'
                    ' · ${pluriel(trip.placesPrises, 'passager', plusieurs: 'passagers')}',
                ink: TripsColors.paper,
                mutedInk: TripsColors.sageMist,
              ),
          ],
        ),
      ],
    ),
  );
}

/// Les derniers avis, dans les deux sens.
class _DerniersAvis extends StatelessWidget {
  const _DerniersAvis({required this.espace});

  final EspaceAdmin espace;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const TitreBloc(
        'Les derniers avis',
        taille: 34,
        texte: 'Passagers et conducteurs se notent après chaque trajet.',
      ),
      const SizedBox(height: 24),
      Grille(
        max: 3,
        egales: true,
        children: [
          for (final (i, review) in espace.avis.take(3).indexed)
            PaperSheet(
              seed: 50 + i,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PaperStars(review.note.toDouble(), size: 22),
                  const SizedBox(height: 14),
                  Text(
                    '${espace.nomDe(review.auteurId)} à '
                    '${espace.nomDe(review.cibleId)}',
                    style: const TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    review.parConducteur
                        ? 'Le conducteur note son passager'
                        : 'Le passager note son conducteur',
                    style: const TextStyle(
                      color: TripsColors.muted,
                      fontSize: 14,
                    ),
                  ),
                  if (review.commentaire.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      '« ${review.commentaire} »',
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16, height: 1.5),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    ],
  );
}
