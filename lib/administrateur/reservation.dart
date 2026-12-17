import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/administrateur/admin_widgets.dart';
import 'package:trips/administrateur/trajets.dart';
import 'package:trips/controller/base.dart';
import 'package:trips/controller/espace_admin.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/controller/trajet_service.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/papier/scenes.dart';
import 'package:trips/theme/trips_theme.dart';

/// Un dossier ouvert sur une réservation.
typedef _Cas = ({String champ, String label, String commentaire, DateTime? le});

enum _Filtre { toutes, confirmees, terminees, annulees, litiges }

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
    final today = espace.reservations.where((resa) {
      final date = resa.faiteLe;
      return date != null && DateUtils.isSameDay(date, now);
    }).length;
    return '${cases == 0 ? 'Aucun dossier à traiter' : pluriel(cases, 'réservation à examiner', plusieurs: 'réservations à examiner')}'
        ', ${today == 0 ? 'aucune réservation' : pluriel(today, 'réservation')} '
        'aujourd’hui.';
  }

  static bool _matches(_Filtre filter, Resa resa) => switch (filter) {
    _Filtre.toutes => true,
    _Filtre.confirmees => resa.active,
    _Filtre.terminees => resa.terminee,
    _Filtre.annulees => resa.annulee,
    _Filtre.litiges => casOuverts(resa).isNotEmpty,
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
        if (espace.litiges.isNotEmpty) _Litiges(espace.litiges),
        OutilsAdmin<_Filtre>(
          indice: 'Passager, conducteur, ville ou numéro',
          onRecherche: (text) => setState(() => _query = text),
          filtre: _filter,
          onFiltre: (value) => setState(() => _filter = value),
          filtres: [
            for (final (filter, label) in const [
              (_Filtre.toutes, 'Toutes'),
              (_Filtre.confirmees, 'Confirmées'),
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
                  if (casOuverts(resa).isNotEmpty)
                    const PaperTag(
                      'À examiner',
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
                    texte: 'Tous les dossiers ouverts ont été traités.',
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
// Dossiers ouverts
// -----------------------------------------------------------------------------

/// Les papiers kraft épinglés en haut de la page : un par dossier.
class _Litiges extends StatefulWidget {
  const _Litiges(this.reservations);

  final List<Resa> reservations;

  @override
  State<_Litiges> createState() => _LitigesState();
}

class _LitigesState extends State<_Litiges> {
  static const _first = 4;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final cases = [
      for (final resa in widget.reservations)
        for (final item in casOuverts(resa)) (resa, item),
    ];
    final shown = _all ? cases : cases.take(_first).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const TitreBloc('À examiner', taille: 34),
        const SizedBox(height: 22),
        Grille(
          min: 380,
          max: 2,
          gap: 26,
          children: [
            for (final (i, (resa, item)) in shown.indexed)
              _Epingle(resa, item, seed: 20 + i, seule: shown.length == 1),
          ],
        ),
        if (cases.length > shown.length) ...[
          const SizedBox(height: 20),
          PaperButton(
            label: 'Afficher les ${cases.length} dossiers',
            icon: Icons.expand_more_rounded,
            tone: PaperTone.paper,
            onPressed: () => setState(() => _all = true),
          ),
        ],
        const SizedBox(height: 22),
      ],
    );
  }
}

class _Epingle extends StatelessWidget {
  const _Epingle(
    this.resa,
    this.cas, {
    required this.seed,
    required this.seule,
  });

  final Resa resa;
  final _Cas cas;
  final int seed;

  /// Seule sur la ligne, la feuille a toute la largeur.
  final bool seule;

  @override
  Widget build(BuildContext context) {
    final espace = EspaceAdmin.instance;
    final passenger = espace.nomDe(
      resa.passagerId,
      secours: texteOu(resa.passagerEmail, 'un passager'),
    );
    final driver = espace.nomDe(
      resa.conducteurId,
      secours: texteOu(resa.conducteurEmail, 'un conducteur'),
    );
    final story = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(cas.label, style: TripsType.display(27, height: 1.05)),
        const SizedBox(height: 5),
        Text(
          cas.le == null ? 'Non daté' : 'Ouvert le ${horodate(cas.le)}',
          style: const TextStyle(color: TripsColors.inkSoft, fontSize: 14.5),
        ),
        const SizedBox(height: 14),
        Text(
          cas.commentaire.isEmpty
              ? 'Aucune précision n’a été écrite.'
              : insecable('« ${cas.commentaire} »'),
          style: const TextStyle(fontSize: 17, height: 1.5),
        ),
      ],
    );
    final facts = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CelluleTexte(
          resa.route,
          detail: '${majuscule(resa.quand)}, n° ${resa.numero}',
        ),
        const SizedBox(height: 12),
        CelluleTexte(
          '$passenger avec $driver',
          detail:
              '${pluriel(resa.places, 'place')}, ${montant(resa.total)}, '
              '${resa.etat.label.toLowerCase()}',
        ),
      ],
    );
    return PaperSheet(
      color: TripsColors.kraftSoft,
      pin: true,
      seed: seed,
      angle: seule ? 0 : (seed.isEven ? -.006 : .006),
      padding: const EdgeInsets.fromLTRB(26, 32, 26, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DeuxColonnes(sous: 640, gap: 18, gauche: story, droite: facts),
          const SizedBox(height: 20),
          ValueListenableBuilder(
            valueListenable: adminOccupe,
            builder: (context, busy, _) => Wrap(
              spacing: 18,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                PaperButton(
                  label: 'Marquer comme traité',
                  icon: Icons.check_rounded,
                  tone: PaperTone.forest,
                  loading: busy == resa.id,
                  onPressed: busy.isEmpty
                      ? () => _traiter(context, resa, cas)
                      : null,
                ),
                CutLink(
                  label: 'Ouvrir la réservation',
                  onTap: () => ouvrirReservation(context, resa.id),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Décisions
// -----------------------------------------------------------------------------

/// Les dossiers que l'équipe peut ouvrir : le champ, l'action gardée dans
/// l'historique, et les mots de chacun.
const _ouvertures = [
  (
    champ: 'signalement',
    action: 'signal',
    icone: Icons.flag_outlined,
    label: 'Signaler un problème',
    titre: 'Signaler un problème ?',
    texte: 'La réservation rejoint les dossiers à examiner.',
    fait: 'Signalement enregistré.',
  ),
  (
    champ: 'reclamation',
    action: 'claim',
    icone: Icons.forum_outlined,
    label: 'Enregistrer une réclamation',
    titre: 'Enregistrer une réclamation ?',
    texte:
        'Notez ce que la personne demande. La réservation rejoint les '
        'dossiers à examiner.',
    fait: 'Réclamation enregistrée.',
  ),
  (
    champ: 'refundRequest',
    action: 'refund',
    icone: Icons.undo_rounded,
    label: 'Demander un remboursement',
    titre: 'Demander un remboursement ?',
    texte:
        'Trips n’encaisse aucun paiement : cette demande est une trace à '
        'suivre, elle ne transfère pas d’argent.',
    fait: 'Demande de remboursement enregistrée.',
  ),
];

List<ActionLigne> _actions(BuildContext context, Resa resa) {
  final open = {for (final item in casOuverts(resa)) item.champ};
  return [
    for (final item in casOuverts(resa))
      ActionLigne(
        Icons.check_rounded,
        'Traité : ${item.label.toLowerCase()}',
        () => _traiter(context, resa, item),
      ),
    for (final item in _ouvertures)
      if (!open.contains(item.champ))
        ActionLigne(item.icone, item.label, () async {
          final comment = await demanderMotif(
            context,
            titre: item.titre,
            texte: item.texte,
            action: 'Enregistrer',
            label: 'Précision',
            facultatif: true,
            danger: false,
          );
          if (comment == null || !context.mounted) return;
          await executerSur(context, resa.id, () {
            final now = Timestamp.now();
            final uid = TripsSession.instance.uid;
            return _document(resa).update({
              item.champ: {
                'statut': 'a_traiter',
                'commentaire': comment,
                'createdAt': now,
                'adminUid': uid,
              },
              'adminHistory': FieldValue.arrayUnion([
                {
                  'action': item.action,
                  'date': now,
                  'adminUid': uid,
                  'commentaire': comment,
                },
              ]),
            });
          }, succes: item.fait);
        }),
    if (resa.active)
      ActionLigne(
        Icons.event_busy_outlined,
        'Annuler la réservation',
        () => _annuler(context, resa),
        danger: true,
      ),
  ];
}

DocumentReference<Map<String, dynamic>> _document(Resa resa) =>
    Base.firestore.collection('reservations').doc(resa.id);

Future<void> _traiter(BuildContext context, Resa resa, _Cas cas) async {
  final comment = await demanderMotif(
    context,
    titre: 'Classer ce dossier ?',
    texte:
        '${cas.label}, ${resa.route}. Il quitte les dossiers à examiner et '
        'reste dans l’historique de la réservation.',
    action: 'Marquer comme traité',
    label: 'Ce qui a été fait',
    facultatif: true,
    danger: false,
  );
  if (comment == null || !context.mounted) return;
  await executerSur(
    context,
    resa.id,
    () => _document(resa).update({
      '${cas.champ}.statut': 'traite',
      'adminHistory': FieldValue.arrayUnion([
        {
          'action': 'traite',
          'cas': cas.champ,
          'date': Timestamp.now(),
          'adminUid': TripsSession.instance.uid,
          'commentaire': comment,
        },
      ]),
    }),
    succes: 'Dossier traité.',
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
  await executerSur(
    context,
    resa.id,
    () => TrajetService().annulerReservation(
      reservationId: resa.id,
      adminId: TripsSession.instance.uid,
      motif: reason,
    ),
    succes: 'Réservation annulée.',
  );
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
    'signalement': 'Signalement traité',
    'reclamation': 'Réclamation traitée',
    'refundRequest': 'Demande de remboursement traitée',
  };

  static String _action(Map<String, dynamic> entry) =>
      switch (texteDe(entry['action'])) {
        'cancel' => 'Réservation annulée',
        'refund' => 'Remboursement demandé',
        'signal' => 'Problème signalé',
        'claim' => 'Réclamation enregistrée',
        'traite' => _noms[entry['cas']] ?? 'Dossier traité',
        final other => texteOu(majuscule(other), 'Décision'),
      };

  List<Evenement> _history(String passenger) {
    final data = resa.data;
    final decisions = decisionsDe(data, _action);
    final cancelled = decisions.any(
      (item) => item.titre == 'Réservation annulée',
    );
    return [
      ...decisions,
      if (resa.faiteLe case final date?)
        (le: date, titre: 'Réservation faite', par: passenger, texte: ''),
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
    final cases = casOuverts(resa);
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
        for (final action in _actions(page, resa))
          PaperButton(
            label: action.label,
            icon: action.icone,
            tone: action.danger ? PaperTone.tomato : PaperTone.paper,
            loading: busy && action.danger,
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
            ton: NoteTon.attente,
            ruban: false,
            icone: Icons.flag_outlined,
            titre: '${item.label}, à examiner',
            texte: texteOu(
              item.commentaire,
              'Aucune précision n’a été écrite.',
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
                '${resa.places > 1 && trip != null ? ' à ${montant(trip.prix)}' : ''}'
                '${trip == null ? '' : ', ${trip.paiement.toLowerCase()}'}',
                style: const TextStyle(
                  color: TripsColors.inkSoft,
                  fontSize: 15.5,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              PaperTag(resa.etat.label, tone: toneResa(resa.etat), hole: false),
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
        Historique(_history(passenger)),
      ],
    );
  }
}
