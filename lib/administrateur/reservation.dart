import 'package:material_ui/material_ui.dart';
import 'package:trips/administrateur/admin_widgets.dart';
import 'package:trips/administrateur/demandes.dart';
import 'package:trips/administrateur/trajets.dart';
import 'package:trips/administrateur/utilisateurs.dart';
import 'package:trips/controller/admin_service.dart';
import 'package:trips/controller/embarquement_service.dart';
import 'package:trips/controller/espace_admin.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/controller/trajet_service.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/papier/scenes.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/voyageurs.dart';

enum _Filtre { toutes, confirmees, aBord, terminees, annulees, litiges }

/// La couleur d'étiquette d'un état de réservation.
TagTone toneResa(EtatResa etat) => switch (etat) {
  EtatResa.confirmee => TagTone.sage,
  EtatResa.terminee => TagTone.paper,
  EtatResa.annulee => TagTone.tomato,
};

/// Le registre des réservations : d'abord ce qui demande une réponse, puis
/// toutes les places réservées.
class ReservationAdm extends StatefulWidget {
  const ReservationAdm({super.key});

  @override
  State<ReservationAdm> createState() => _ReservationAdmState();
}

class _ReservationAdmState extends State<ReservationAdm> {
  String _query = '';
  _Filtre _filter = _Filtre.toutes;

  static String _summary(EspaceAdmin espace) {
    if (espace.reservations.isEmpty) return 'Personne n’a encore réservé.';
    final cases = espace.litiges.length;
    final now = DateTime.now();
    final aboard = espace.reservations
        .where((resa) => resa.active)
        .fold(0, (sum, resa) => sum + resa.nombreABord);
    final today = espace.reservations.where((resa) {
      final date = resa.faiteLe;
      return date != null && DateUtils.isSameDay(date, now);
    }).length;
    return '${cases == 0 ? 'Aucun dossier à traiter' : pluriel(cases, 'réservation à examiner', plusieurs: 'réservations à examiner')}'
        ', ${today == 0 ? 'aucune réservation' : pluriel(today, 'réservation')} '
        'aujourd’hui'
        '${aboard == 0 ? '' : ', ${pluriel(aboard, 'passager')} à bord en ce moment'}.';
  }

  static bool _matches(_Filtre filter, Resa resa) => switch (filter) {
    _Filtre.toutes => true,
    _Filtre.confirmees => resa.active,
    _Filtre.aBord => resa.active && resa.aBord,
    _Filtre.terminees => resa.terminee,
    _Filtre.annulees => resa.annulee,
    _Filtre.litiges =>
      EspaceAdmin.instance.demandesSur(resa.id).any((item) => item.ouverte),
  };

  @override
  Widget build(BuildContext context) => PageAdmin(
    titre: 'Réservations',
    decor: Decor.adminReservations,
    flux: const [
      FluxAdmin.reservations,
      FluxAdmin.comptes,
      FluxAdmin.trajets,
      FluxAdmin.avis,
      FluxAdmin.demandes,
    ],
    texte: _summary,
    builder: (context, espace) {
      final found = [
        for (final resa in espace.reservations)
          if (trouve(_query, [
            espace.nomDe(resa.passagerId, secours: resa.passagerEmail),
            espace.nomDe(resa.conducteurId, secours: resa.conducteurEmail),
            resa.villeDepart,
            resa.villeArrivee,
            resa.numero,
            resa.id,
          ]))
            resa,
      ];
      return [
        if (espace.litiges.isNotEmpty) const _Renvoi(),
        OutilsAdmin<_Filtre>(
          indice: 'Passager, conducteur, ville ou numéro',
          onRecherche: (text) => setState(() => _query = text),
          filtre: _filter,
          onFiltre: (value) => setState(() => _filter = value),
          filtres: [
            for (final (filter, label) in const [
              (_Filtre.toutes, 'Toutes'),
              (_Filtre.confirmees, 'Confirmées'),
              (_Filtre.aBord, 'À bord'),
              (_Filtre.terminees, 'Terminées'),
              (_Filtre.annulees, 'Annulées'),
              (_Filtre.litiges, 'À examiner'),
            ])
              (
                filter,
                label,
                found.where((resa) => _matches(filter, resa)).length,
              ),
          ],
        ),
        ValueListenableBuilder(
          valueListenable: adminOccupe,
          builder: (context, busy, _) => Registre<Resa>(
            key: ValueKey((_query, _filter)),
            elements: [
              for (final resa in found)
                if (_matches(_filter, resa)) resa,
            ],
            nom: 'réservation',
            sous: 720,
            colonnes: const [
              ('Passager', 6),
              ('Conducteur', 5),
              ('Trajet', 7),
              ('Montant', 4),
              ('État', 5),
            ],
            cellules: (resa) => [
              CelluleCompte(
                resa.passagerId,
                secours: texteOu(resa.passagerEmail, 'Passager inconnu'),
                detail: 'N° ${resa.numero}',
              ),
              CelluleTexte(
                espace.nomDe(
                  resa.conducteurId,
                  secours: texteOu(resa.conducteurEmail, 'Conducteur inconnu'),
                ),
              ),
              CelluleTexte(resa.route, detail: majuscule(resa.quand)),
              CelluleTexte(
                montant(resa.total),
                detail: pluriel(resa.places, 'place'),
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  PaperTag(
                    resa.etat.label,
                    tone: toneResa(resa.etat),
                    hole: false,
                  ),
                  if (resa.aBord && !resa.annulee) EtiquetteABord(resa),
                  for (final item in espace.demandesSur(resa.id))
                    if (item.ouverte)
                      PaperTag(
                        item.type.label,
                        tone: TagTone.kraft,
                        hole: false,
                      ),
                ],
              ),
            ],
            occupe: (resa) => busy == resa.id,
            actions: (resa) => [
              ActionLigne(
                Icons.description_outlined,
                'Ouvrir la fiche',
                () => ouvrirReservation(context, resa.id),
              ),
              ..._profils(context, resa),
              ..._actions(context, resa),
            ],
            onOuvrir: (resa) => ouvrirReservation(context, resa.id),
            vide: espace.reservations.isEmpty
                ? const EtatVide(
                    titre: 'Aucune réservation',
                    texte:
                        'Les places réservées par les passagers apparaîtront '
                        'ici.',
                  )
                : _query.isEmpty && _filter == _Filtre.litiges
                ? const EtatVide(
                    titre: 'Rien à examiner',
                    texte: 'Aucune réservation n’a de demande ouverte.',
                  )
                : const EtatVide(
                    titre: 'Aucune réservation trouvée',
                    texte:
                        'Essayez un autre nom, une autre ville, ou choisissez '
                        'un autre état.',
                  ),
          ),
        ),
      ];
    },
  );
}

// -----------------------------------------------------------------------------
// Demandes
// -----------------------------------------------------------------------------

/// Les demandes ont leurs pages : ici, un simple renvoi vers elles.
class _Renvoi extends StatelessWidget {
  const _Renvoi();

  @override
  Widget build(BuildContext context) {
    final espace = EspaceAdmin.instance;
    final open = [
      for (final (type, tab) in const [
        (TypeDemande.reclamation, OngletAdmin.reclamations),
        (TypeDemande.probleme, OngletAdmin.problemes),
        (TypeDemande.remboursement, OngletAdmin.remboursements),
      ])
        if (espace.ouvertes(type) case final count when count > 0)
          (type, tab, count),
    ];
    return NoteScotchee(
      ton: NoteTon.attente,
      ruban: false,
      icone: Icons.flag_outlined,
      titre: 'Des demandes attendent une réponse',
      texte: open
          .map(
            (item) => pluriel(
              item.$3,
              item.$1.label.toLowerCase(),
              plusieurs: item.$1.pluriel.toLowerCase(),
            ),
          )
          .join(', '),
      action: Wrap(
        spacing: 16,
        runSpacing: 8,
        children: [
          for (final (type, tab, _) in open)
            CutLink(
              label: 'Ouvrir les ${type.pluriel.toLowerCase()}',
              onTap: () => ongletAdmin.value = tab,
            ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Décisions
// -----------------------------------------------------------------------------

/// Voir le profil du passager et du conducteur.
List<ActionLigne> _profils(BuildContext context, Resa resa) {
  final espace = EspaceAdmin.instance;
  return [
    if (espace.compte(resa.passagerId) != null)
      ActionLigne(
        Icons.person_outline_rounded,
        'Voir le profil du passager',
        () => ouvrirCompte(context, resa.passagerId),
      ),
    if (espace.compte(resa.conducteurId) != null)
      ActionLigne(
        Icons.badge_outlined,
        'Voir le profil du conducteur',
        () => ouvrirCompte(context, resa.conducteurId),
      ),
  ];
}

List<ActionLigne> _actions(BuildContext context, Resa resa) => [
  if (resa.active)
    ActionLigne(
      Icons.forward_to_inbox_outlined,
      'Envoyer un rappel par e-mail',
      () => _rappeler(context, resa),
    ),
  for (final type in TypeDemande.values)
    ActionLigne(
      switch (type) {
        TypeDemande.reclamation => Icons.forum_outlined,
        TypeDemande.probleme => Icons.report_problem_outlined,
        TypeDemande.remboursement => Icons.undo_rounded,
      },
      switch (type) {
        TypeDemande.reclamation => 'Enregistrer une réclamation',
        TypeDemande.probleme => 'Signaler un problème',
        TypeDemande.remboursement => 'Demander un remboursement',
      },
      () => nouvelleDemande(context, type, resa: resa),
    ),
  if (resa.active && resa.places > 1)
    ActionLigne(
      Icons.person_remove_outlined,
      'Annuler une place',
      () => _annulerPlace(context, resa),
    ),
  if (resa.active)
    ActionLigne(
      Icons.event_busy_outlined,
      'Annuler la réservation',
      () => _annuler(context, resa),
      danger: true,
    ),
];

/// Rappelle leur voyage au passager et au conducteur, par e-mail.
Future<void> _rappeler(BuildContext context, Resa resa) async {
  final espace = EspaceAdmin.instance;
  final passenger = espace.nomDe(resa.passagerId, secours: '');
  final driver = espace.nomDe(resa.conducteurId, secours: '');
  final to = [
    if (resa.passagerEmail.isNotEmpty) resa.passagerEmail,
    if (resa.conducteurEmail.isNotEmpty) resa.conducteurEmail,
  ];
  final last = dateDe(resa.data['rappel_envoye_le']);
  final sure = await confirmer(
    context,
    titre: 'Envoyer un rappel ?',
    texte: to.isEmpty
        ? 'Aucune adresse e-mail n’est connue pour cette réservation.'
        : 'Un e-mail rappelant le voyage ${resa.route}, ${resa.quand}, part '
              'à ${to.join(' et ')}.'
              '${last == null ? '' : ' Un rappel a déjà été envoyé le ${horodate(last)}.'}',
    action: 'Envoyer le rappel',
  );
  if (!sure || to.isEmpty || !context.mounted) return;
  await executerSur(
    context,
    resa.id,
    () => AdminService().rappelerVoyage(
      resa: resa,
      adminId: TripsSession.instance.uid,
      passager: passenger,
      conducteur: driver,
      trajet: espace.trajetDe(resa.trajetId),
    ),
    succes: 'Rappel envoyé à ${to.join(' et ')}.',
  );
}

Future<void> _annuler(BuildContext context, Resa resa) async {
  final reason = await demanderMotif(
    context,
    titre: 'Annuler cette réservation ?',
    texte:
        '${resa.route}, ${resa.quand}. '
        '${resa.places > 1 ? 'Ses ${resa.places} places redeviennent libres' : 'Sa place redevient libre'}. '
        'Le passager et le conducteur liront ce motif. Une annulation est '
        'définitive.',
    action: 'Annuler la réservation',
    label: 'Motif de l’annulation',
    suggestions: const [
      'Demande du passager',
      'Demande du conducteur',
      'Réservation en double',
    ],
  );
  if (reason == null || !context.mounted) return;
  final done = await executerSur(
    context,
    resa.id,
    () => TrajetService().annulerReservation(
      reservationId: resa.id,
      adminId: TripsSession.instance.uid,
      motif: reason,
    ),
    succes: 'Réservation annulée.',
  );
  if (!done) return;
  await _prevenir(
    resa,
    sujet: 'Réservation annulée : ${resa.route}',
    texte:
        'Bonjour,\n\nLa réservation n° ${resa.numero} pour le voyage '
        '${resa.route} (${resa.quand}) a été annulée par l’équipe YaPlace.'
        '\n\nMotif : $reason',
  );
}

/// Retire une seule personne d'un groupe. Les autres gardent leur place et le
/// même code d'embarquement.
Future<void> _annulerPlace(BuildContext context, Resa resa) async {
  final group = resa.voyageurs;
  // Les anciennes réservations n'ont pas de noms : une place est une place.
  final rank = group.isEmpty
      ? 0
      : await montrerFeuille<int>(
          context,
          label: 'le choix de la place',
          largeur: 480,
          builder: (sheet) => CorpsFeuille(
            titre: 'Quelle place annuler ?',
            texte:
                '${resa.route}, ${resa.quand}. Touchez la personne qui ne '
                'voyage plus.',
            children: [
              for (final (i, item) in group.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: PaperButton(
                    label:
                        '${item.nom(i)}, ${item.categorie.label.toLowerCase()}',
                    icon: Icons.person_outline_rounded,
                    tone: PaperTone.paper,
                    expanded: true,
                    onPressed: () => Navigator.of(sheet).pop(i),
                  ),
                ),
            ],
          ),
        );
  if (rank == null || !context.mounted) return;
  final who = group.isEmpty
      ? 'une place'
      : 'la place de ${group[rank].nom(rank)}';
  final left = [
    for (final (i, item) in group.indexed)
      if (i != rank) item,
  ];
  final alone = left.isNotEmpty && !left.any((item) => item.categorie.majeur);
  final reason = await demanderMotif(
    context,
    titre: 'Annuler $who ?',
    texte:
        'Il restera ${pluriel(resa.places - 1, 'place')} sur cette '
        'réservation, et la place annulée redevient libre.'
        '${alone ? ' Attention : il ne resterait aucun adulte dans ce groupe.' : ''} '
        'Le passager et le conducteur liront ce motif.',
    action: 'Annuler cette place',
    label: 'Motif de l’annulation',
    suggestions: const [
      'Demande du passager',
      'Demande du conducteur',
      'Place réservée par erreur',
    ],
  );
  if (reason == null || !context.mounted) return;
  final done = await executerSur(
    context,
    resa.id,
    () => TrajetService().annulerPlace(
      reservationId: resa.id,
      adminId: TripsSession.instance.uid,
      rang: rank,
      placesLues: resa.places,
      motif: reason,
    ),
    succes: 'Place annulée. Les autres places sont gardées.',
  );
  if (!done) return;
  await _prevenir(
    resa,
    sujet: 'Une place annulée : ${resa.route}',
    texte:
        'Bonjour,\n\nSur la réservation n° ${resa.numero} pour le voyage '
        '${resa.route} (${resa.quand}), l’équipe YaPlace a annulé $who. '
        'Il reste ${pluriel(resa.places - 1, 'place')}. Le code '
        'd’embarquement ne change pas.\n\nMotif : $reason',
  );
}

/// Écrit au passager et au conducteur. Un e-mail qui ne part pas n'annule pas
/// la décision.
Future<void> _prevenir(
  Resa resa, {
  required String sujet,
  required String texte,
}) async {
  final to = [
    if (resa.passagerEmail.isNotEmpty) resa.passagerEmail,
    if (resa.conducteurEmail.isNotEmpty) resa.conducteurEmail,
  ];
  if (to.isEmpty) return;
  try {
    await AdminService().envoyerEmail(
      a: to,
      sujet: sujet,
      texte: texte,
      contexte: {'type': 'annulation', 'id_reservation': resa.id},
    );
  } on Object catch (error) {
    debugPrint('E-mail d’annulation non déposé : $error');
  }
}

// -----------------------------------------------------------------------------
// Fiche
// -----------------------------------------------------------------------------

/// Ouvre la fiche d'une réservation. Elle suit la base en direct.
Future<void> ouvrirReservation(BuildContext context, String id) =>
    montrerFeuille<void>(
      context,
      label: 'la fiche de la réservation',
      largeur: 860,
      builder: (_) => ListenableBuilder(
        listenable: Listenable.merge([EspaceAdmin.instance, adminOccupe]),
        builder: (_, _) {
          for (final resa in EspaceAdmin.instance.reservations) {
            if (resa.id == id) return _Fiche(resa, page: context);
          }
          return const CorpsFeuille(
            titre: 'Réservation introuvable',
            texte: 'Cette réservation n’existe plus.',
          );
        },
      ),
    );

class _Fiche extends StatelessWidget {
  const _Fiche(this.resa, {required this.page});

  final Resa resa;

  /// La page sous la fiche, pour en ouvrir une autre à sa place.
  final BuildContext page;

  static const _noms = {
    'signalement': 'Problème traité',
    'reclamation': 'Réclamation traitée',
    'refundRequest': 'Demande de remboursement traitée',
  };

  static String _action(Map<String, dynamic> entry) =>
      switch (texteDe(entry['action'])) {
        'cancel' => 'Réservation annulée',
        'cancel_seat' => 'Une place annulée',
        'refund' => 'Remboursement demandé',
        'signal' => 'Problème signalé',
        'claim' => 'Réclamation enregistrée',
        'traite' => _noms[entry['cas']] ?? 'Dossier traité',
        'reminder' => 'Rappel envoyé par e-mail',
        'demande_reclamation' => 'Réclamation enregistrée',
        'demande_probleme' => 'Problème signalé',
        'demande_remboursement' => 'Remboursement demandé',
        final other => texteOu(majuscule(other), 'Décision'),
      };

  List<Evenement> _history(String passenger, String driver) {
    final data = resa.data;
    final decisions = decisionsDe(data, _action);
    final cancelled = decisions.any(
      (item) => item.titre == 'Réservation annulée',
    );
    return [
      ...decisions,
      if (resa.faiteLe case final date?)
        (le: date, titre: 'Réservation faite', par: passenger, texte: ''),
      if (resa.embarqueLe case final date?)
        (
          le: date,
          titre: 'Passager embarqué, code vérifié',
          par: driver,
          texte: '${resa.nombreABord} sur ${resa.places} à bord.',
        ),
      if (dateDe(data['terminee_le']) case final date?)
        (le: date, titre: 'Trajet terminé', par: '', texte: ''),
      if (dateDe(data['annule_le']) case final date? when !cancelled)
        (le: date, titre: 'Réservation annulée', par: '', texte: ''),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final espace = EspaceAdmin.instance;
    final trip = espace.trajetDe(resa.trajetId);
    final cases = espace.demandesSur(resa.id);
    final passenger = espace.nomDe(
      resa.passagerId,
      secours: texteOu(resa.passagerEmail, 'le passager'),
    );
    // Les avis que ces deux personnes se sont donnés pour ce trajet.
    final reviews = [
      for (final review in espace.avis)
        if (review.trajetId == resa.trajetId &&
            {
              review.auteurId,
              review.cibleId,
            }.containsAll({resa.passagerId, resa.conducteurId}))
          review,
    ];
    final busy = adminOccupe.value == resa.id;
    return CorpsFeuille(
      titre: 'Réservation ${resa.numero}',
      actions: [
        for (final action in [..._profils(page, resa), ..._actions(page, resa)])
          PaperButton(
            label: action.label,
            icon: action.icone,
            tone: action.danger ? PaperTone.tomato : PaperTone.paper,
            loading: busy && action.danger,
            // Les feuilles suivantes s'ouvrent par-dessus celle-ci.
            onPressed: busy ? null : action.onTap,
          ),
      ],
      children: [
        if (resa.annulee) ...[
          NoteScotchee(
            ton: NoteTon.alerte,
            ruban: false,
            icone: Icons.event_busy_outlined,
            titre: resa.annulePar,
            texte: texteOu(resa.motifAnnulation, 'Aucun motif n’a été noté.'),
          ),
          const SizedBox(height: 22),
        ],
        for (final item in cases) ...[
          NoteScotchee(
            ton: item.ouverte ? NoteTon.attente : NoteTon.info,
            ruban: false,
            icone: Icons.flag_outlined,
            titre: '${item.type.label} : ${item.etape.label.toLowerCase()}',
            texte: texteOu(
              item.commentaire,
              'Aucune précision n’a été écrite.',
            ),
            action: CutLink(
              label: 'Ouvrir le suivi',
              onTap: () {
                Navigator.of(context).pop();
                ouvrirDemande(page, item.id);
              },
            ),
          ),
          const SizedBox(height: 22),
        ],
        DeuxColonnes(
          sous: 640,
          flexGauche: 1,
          flexDroite: 1,
          gauche: RouteThread(
            from: resa.villeDepart,
            to: resa.villeArrivee,
            fromDetail: resa.lieuDepart,
            toDetail: resa.lieuArrivee,
            size: 25,
          ),
          droite: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                montant(resa.total),
                style: TripsType.display(38, height: 1),
              ),
              const SizedBox(height: 8),
              Text(
                '${pluriel(resa.places, 'place')}'
                '${resa.places > 1 && trip != null ? ' à ${montant(trip.prix)}' : ''}',
                style: const TextStyle(
                  color: TripsColors.inkSoft,
                  fontSize: 15.5,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  PaperTag(
                    resa.etat.label,
                    tone: toneResa(resa.etat),
                    hole: false,
                  ),
                  if (resa.aBord && !resa.annulee) EtiquetteABord(resa),
                ],
              ),
            ],
          ),
        ),
        SectionFiche(
          'Le voyage',
          children: [
            Donnee(label: 'Départ', valeur: horodate(resa.departLe)),
            Donnee(label: 'Réservation faite', valeur: horodate(resa.faiteLe)),
            Donnee(
              label: 'État du trajet',
              valeur: trip?.etat.label ?? 'Annonce introuvable',
            ),
            if (trip != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: CutLink(
                    label: 'Ouvrir la fiche du trajet',
                    onTap: () {
                      Navigator.of(context).pop();
                      ouvrirTrajet(page, trip.id);
                    },
                  ),
                ),
              ),
          ],
        ),
        SectionFiche(
          'Embarquement',
          children: [
            Donnee(
              label: 'État',
              icone: resa.aBord
                  ? Icons.check_circle_outline_rounded
                  : Icons.schedule_rounded,
              valeur: resa.aBord
                  ? '${resa.labelABord}, le ${horodate(resa.embarqueLe)}'
                  : resa.active
                  ? 'Pas encore à bord'
                  : 'Aucun embarquement noté',
            ),
            if (resa.active && !resa.aBord) _CodeAdmin(resa.id),
            for (final (i, item) in resa.voyageurs.indexed)
              Donnee(
                label: 'Place ${i + 1}',
                icone: Icons.person_outline_rounded,
                valeur:
                    '${item.nom(i)}, ${item.categorie.precision.toLowerCase()}',
              ),
          ],
        ),
        FicheMembre(
          titre: 'Le passager',
          id: resa.passagerId,
          email: resa.passagerEmail,
          conducteur: false,
        ),
        FicheMembre(
          titre: 'Le conducteur',
          id: resa.conducteurId,
          email: resa.conducteurEmail,
          conducteur: true,
        ),
        SectionFiche(
          'Leurs avis sur ce trajet',
          min: 260,
          children: [
            if (reviews.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  resa.terminee
                      ? 'Ni le passager ni le conducteur n’a laissé d’avis.'
                      : 'Les avis s’ouvrent quand le trajet est terminé.',
                  style: const TextStyle(fontSize: 16, height: 1.5),
                ),
              ),
            for (final review in reviews) AvisLu(review),
          ],
        ),
        Historique(
          _history(
            passenger,
            espace.nomDe(resa.conducteurId, secours: 'le conducteur'),
          ),
        ),
      ],
    );
  }
}

/// Le code du passager, quand il a perdu son téléphone. L'équipe ne le lit que
/// si elle le demande.
class _CodeAdmin extends StatefulWidget {
  const _CodeAdmin(this.resaId);

  final String resaId;

  @override
  State<_CodeAdmin> createState() => _CodeAdminState();
}

class _CodeAdminState extends State<_CodeAdmin> {
  String? _text;

  Future<void> _read() async {
    String text;
    try {
      text =
          await EmbarquementService().lire(widget.resaId) ??
          'Pas encore créé : le passager doit ouvrir son billet.';
    } on Object {
      text = 'Il ne se charge pas. Réessayez.';
    }
    if (mounted) setState(() => _text = text);
  }

  @override
  Widget build(BuildContext context) => Donnee(
    label: 'Code d’embarquement',
    icone: Icons.pin_outlined,
    valeur: _text ?? '••••',
    action: _text == null ? CutLink(label: 'Afficher', onTap: _read) : null,
  );
}
