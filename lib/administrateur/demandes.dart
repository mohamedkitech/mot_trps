import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/administrateur/admin_widgets.dart';
import 'package:trips/administrateur/reservation.dart';
import 'package:trips/administrateur/trajets.dart';
import 'package:trips/administrateur/utilisateurs.dart';
import 'package:trips/controller/admin_service.dart';
import 'package:trips/controller/espace_admin.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/papier/scenes.dart';
import 'package:trips/theme/trips_theme.dart';

/// Les registres des réclamations, des problèmes et des remboursements. Chaque
/// type a sa page ; elles partagent ce gabarit.

enum _Filtre {
  ouvertes('Ouvertes'),
  aConfirmer('À confirmer'),
  enCours('En traitement'),
  closes('Closes'),
  toutes('Toutes');

  const _Filtre(this.label);

  final String label;

  bool garde(Demande item) => switch (this) {
    ouvertes => item.ouverte,
    aConfirmer => item.etape == EtapeDemande.recue,
    enCours =>
      item.etape == EtapeDemande.confirmee ||
          item.etape == EtapeDemande.enCours,
    closes => item.etape.close,
    toutes => true,
  };
}

/// La page d'un type de demande.
class PageDemandes extends StatefulWidget {
  const PageDemandes(this.type, {super.key});

  final TypeDemande type;

  @override
  State<PageDemandes> createState() => _PageDemandesState();
}

class _PageDemandesState extends State<PageDemandes> {
  String _query = '';
  _Filtre _filter = _Filtre.ouvertes;

  TypeDemande get _type => widget.type;

  String _summary(EspaceAdmin espace) {
    final all = espace.demandesDe(_type);
    if (all.isEmpty) return 'Aucune demande enregistrée pour l’instant.';
    final open = all.where((item) => item.ouverte).length;
    final waiting = all.where((item) => item.etape == EtapeDemande.recue);
    final noun = _type.label.toLowerCase();
    return '${open == 0 ? 'Aucune $noun ouverte' : pluriel(open, '$noun ouverte', plusieurs: '${_type.pluriel.toLowerCase()} ouvertes')}'
        '${waiting.isEmpty ? '' : ', dont ${pluriel(waiting.length, 'plainte à confirmer', plusieurs: 'plaintes à confirmer')}'}.';
  }

  @override
  Widget build(BuildContext context) => PageAdmin(
    titre: _type.pluriel,
    decor: Decor.adminReservations,
    flux: const [
      FluxAdmin.demandes,
      FluxAdmin.reservations,
      FluxAdmin.comptes,
      FluxAdmin.trajets,
    ],
    texte: _summary,
    action: PaperButton(
      label: switch (_type) {
        TypeDemande.reclamation => 'Nouvelle réclamation',
        TypeDemande.probleme => 'Signaler un problème',
        TypeDemande.remboursement => 'Nouvelle demande',
      },
      icon: Icons.add_rounded,
      onPressed: () => nouvelleDemande(context, _type),
    ),
    builder: (context, espace) {
      final found = [
        for (final item in espace.demandesDe(_type))
          if (trouve(_query, [
            espace.nomDe(item.passagerId, secours: item.passagerEmail),
            espace.nomDe(item.conducteurId, secours: item.conducteurEmail),
            texteDe(item.data['route']),
            espace.trajetDe(item.trajetId)?.route ?? '',
            item.commentaire,
            item.id,
          ]))
            item,
      ];
      return [
        OutilsAdmin<_Filtre>(
          indice: 'Passager, conducteur, ville ou texte',
          onRecherche: (text) => setState(() => _query = text),
          filtre: _filter,
          onFiltre: (value) => setState(() => _filter = value),
          filtres: [
            for (final filter in _Filtre.values)
              (filter, filter.label, found.where(filter.garde).length),
          ],
        ),
        ValueListenableBuilder(
          valueListenable: adminOccupe,
          builder: (context, busy, _) => Registre<Demande>(
            key: ValueKey((_query, _filter)),
            elements: [
              for (final item in found)
                if (_filter.garde(item)) item,
            ],
            nom: _type.label.toLowerCase(),
            noms: _type.pluriel.toLowerCase(),
            sous: 820,
            colonnes: const [
              ('Plaignant', 5),
              ('Trajet', 5),
              ('Demande', 6),
              ('Suivi', 9),
            ],
            cellules: (item) {
              final resa = _resaDe(espace, item);
              return [
                CelluleCompte(
                  item.plaignantId,
                  secours: texteOu(item.plaignantEmail, 'Membre inconnu'),
                  detail:
                      '${item.parConducteur ? 'Conducteur' : 'Passager'}, '
                      '${item.le == null ? 'non datée' : dateCourte(item.le)}',
                ),
                CelluleTexte(
                  resa?.route ?? texteOu(item.data['route'], 'Trajet inconnu'),
                  detail: resa == null
                      ? null
                      : 'N° ${resa.numero}, ${resa.quand}',
                ),
                CelluleTexte(
                  texteOu(item.commentaire, 'Aucune précision écrite.'),
                  detail: item.montant == null
                      ? null
                      : 'Montant : ${montant(item.montant!)}',
                ),
                SuiviDemande(item),
              ];
            },
            occupe: (item) => busy == item.id,
            actions: (item) => actionsDemande(context, item),
            onOuvrir: (item) => ouvrirDemande(context, item.id),
            vide: espace.demandesDe(_type).isEmpty
                ? EtatVide(
                    titre: 'Aucune ${_type.label.toLowerCase()}',
                    texte:
                        'Ajoutez-en une avec le bouton du haut, ou depuis la '
                        'fiche d’une réservation. Elle s’affichera ici avec '
                        'son suivi.',
                  )
                : const EtatVide(
                    titre: 'Rien ici',
                    texte:
                        'Aucune demande ne correspond. Essayez un autre nom ou '
                        'un autre filtre.',
                  ),
          ),
        ),
      ];
    },
  );
}

Resa? _resaDe(EspaceAdmin espace, Demande item) {
  for (final resa in espace.reservations) {
    if (resa.id == item.resaId) return resa;
  }
  return null;
}

// -----------------------------------------------------------------------------
// Suivi
// -----------------------------------------------------------------------------

/// Le suivi d'une demande, collé à sa ligne : quatre étapes sur un fil.
class SuiviDemande extends StatelessWidget {
  const SuiviDemande(this.demande, {super.key, this.grand = false});

  final Demande demande;

  /// Sur la fiche : les dates sous chaque étape.
  final bool grand;

  @override
  Widget build(BuildContext context) {
    final current = demande.etape;
    final rejected = current == EtapeDemande.rejetee;
    final steps = [
      ...EtapeDemande.parcours.take(3),
      rejected ? EtapeDemande.rejetee : EtapeDemande.resolue,
    ];
    final reached = rejected
        ? 3
        : EtapeDemande.parcours.indexOf(current).clamp(0, 3);
    final dot = grand ? 16.0 : 12.0;
    return Semantics(
      label: 'Suivi : ${current.label}',
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, step) in steps.indexed)
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: dot,
                    child: Row(
                      children: [
                        Container(
                          width: dot,
                          height: dot,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: i > reached
                                ? TripsColors.paper
                                : step == EtapeDemande.rejetee
                                ? TripsColors.tomato
                                : i == reached && !current.close
                                ? TripsColors.kraft
                                : TripsColors.moss,
                            border: Border.all(
                              color: i > reached
                                  ? TripsColors.sageMid
                                  : Colors.transparent,
                              width: 2,
                            ),
                          ),
                          child: i < reached || (i == reached && current.close)
                              ? Icon(
                                  step == EtapeDemande.rejetee
                                      ? Icons.close_rounded
                                      : Icons.check_rounded,
                                  size: dot - 3,
                                  color: TripsColors.card,
                                )
                              : null,
                        ),
                        if (i < steps.length - 1)
                          Expanded(
                            child: Container(
                              height: 2.4,
                              color: i < reached
                                  ? TripsColors.moss
                                  : TripsColors.lineSoft,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 5),
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Text(
                      step.label,
                      maxLines: 2,
                      style: TextStyle(
                        color: i <= reached
                            ? TripsColors.ink
                            : TripsColors.muted,
                        fontSize: grand ? 14 : 12,
                        height: 1.2,
                        fontWeight: i == reached
                            ? FontWeight.w800
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                  if (grand && i <= reached)
                    if (demande.atteinteLe(step) case final date?)
                      Text(
                        dateCourte(date),
                        style: const TextStyle(
                          color: TripsColors.muted,
                          fontSize: 12.5,
                        ),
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

/// Ce que l'équipe peut faire d'une demande à son étape.
List<ActionLigne> actionsDemande(BuildContext context, Demande item) {
  final espace = EspaceAdmin.instance;
  return [
    ActionLigne(
      Icons.description_outlined,
      'Ouvrir le suivi',
      () => ouvrirDemande(context, item.id),
    ),
    if (item.etape == EtapeDemande.recue)
      ActionLigne(
        Icons.mark_email_read_outlined,
        'Confirmer la plainte',
        () => _avancer(context, item, EtapeDemande.confirmee),
      ),
    if (item.etape == EtapeDemande.confirmee)
      ActionLigne(
        Icons.pending_actions_outlined,
        'Passer en traitement',
        () => _avancer(context, item, EtapeDemande.enCours),
      ),
    if (item.ouverte) ...[
      ActionLigne(
        Icons.task_alt_rounded,
        item.type == TypeDemande.remboursement
            ? 'Remboursement effectué'
            : 'Marquer comme résolue',
        () => _avancer(context, item, EtapeDemande.resolue),
      ),
      ActionLigne(
        Icons.block_rounded,
        'Rejeter la demande',
        () => _avancer(context, item, EtapeDemande.rejetee),
        danger: true,
      ),
    ],
    if (item.resaId.isNotEmpty)
      ActionLigne(
        Icons.confirmation_number_outlined,
        'Voir la réservation',
        () => ouvrirReservation(context, item.resaId),
      ),
    if (item.plaignantId.isNotEmpty && espace.compte(item.plaignantId) != null)
      ActionLigne(
        Icons.person_outline_rounded,
        'Voir le profil du plaignant',
        () => ouvrirCompte(context, item.plaignantId),
      ),
  ];
}

Future<void> _avancer(
  BuildContext context,
  Demande item,
  EtapeDemande vers,
) async {
  final noun = item.type.label.toLowerCase();
  final who = EspaceAdmin.instance.nomDe(
    item.plaignantId,
    secours: texteOu(item.plaignantEmail, 'la personne'),
  );
  final mail = item.plaignantEmail.isEmpty
      ? ' Aucune adresse e-mail n’est connue : personne ne sera prévenu.'
      : ' $who en sera informé par e-mail (${item.plaignantEmail}).';
  final comment = await demanderMotif(
    context,
    titre: switch (vers) {
      EtapeDemande.confirmee => 'Confirmer la plainte ?',
      EtapeDemande.enCours => 'Passer en traitement ?',
      EtapeDemande.resolue =>
        item.type == TypeDemande.remboursement
            ? 'Remboursement effectué ?'
            : 'Marquer comme résolue ?',
      EtapeDemande.rejetee => 'Rejeter la demande ?',
      EtapeDemande.recue => 'Rouvrir la demande ?',
    },
    texte: switch (vers) {
      EtapeDemande.confirmee =>
        'Vous confirmez avoir reçu et enregistré cette $noun.$mail',
      EtapeDemande.enCours =>
        'L’équipe s’occupe de cette $noun. Le suivi l’indique.$mail',
      EtapeDemande.resolue =>
        'La $noun est close et quitte les demandes ouvertes.$mail',
      EtapeDemande.rejetee =>
        'La $noun est close sans suite. Expliquez pourquoi.$mail',
      EtapeDemande.recue => '',
    },
    action: switch (vers) {
      EtapeDemande.confirmee => 'Confirmer la plainte',
      EtapeDemande.enCours => 'Passer en traitement',
      EtapeDemande.resolue => 'Clore la demande',
      EtapeDemande.rejetee => 'Rejeter',
      EtapeDemande.recue => 'Rouvrir',
    },
    label: vers == EtapeDemande.rejetee
        ? 'Motif du rejet'
        : 'Message joint à l’e-mail',
    facultatif: vers != EtapeDemande.rejetee,
    danger: vers == EtapeDemande.rejetee,
  );
  if (comment == null || !context.mounted) return;
  await executerSur(
    context,
    item.id,
    () => AdminService().avancerDemande(
      demande: item,
      vers: vers,
      adminId: TripsSession.instance.uid,
      commentaire: comment,
      prevenir: true,
    ),
    succes: vers == EtapeDemande.confirmee
        ? 'Plainte confirmée${item.plaignantEmail.isEmpty ? '' : ', e-mail de confirmation envoyé'}.'
        : 'Demande : ${vers.label.toLowerCase()}.',
  );
}

// -----------------------------------------------------------------------------
// Nouvelle demande
// -----------------------------------------------------------------------------

/// Choisit une réservation, puis ouvre une demande dessus.
Future<void> nouvelleDemande(
  BuildContext context,
  TypeDemande type, {
  Resa? resa,
}) async {
  final chosen =
      resa ??
      await montrerFeuille<Resa>(
        context,
        label: 'le choix de la réservation',
        largeur: 640,
        builder: (_) => const _ChoixReservation(),
      );
  if (chosen == null || !context.mounted) return;
  final done = await montrerFeuille<bool>(
    context,
    label: 'la nouvelle demande',
    largeur: 560,
    builder: (_) => _NouvelleDemande(type, chosen),
  );
  if ((done ?? false) && context.mounted) {
    annoncer(
      context,
      '${type.label} enregistrée. Confirmez la plainte pour prévenir la '
      'personne.',
    );
  }
}

class _ChoixReservation extends StatefulWidget {
  const _ChoixReservation();

  @override
  State<_ChoixReservation> createState() => _ChoixReservationState();
}

class _ChoixReservationState extends State<_ChoixReservation> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final espace = EspaceAdmin.instance;
    final found = [
      for (final resa in espace.reservations)
        if (trouve(_query, [
          espace.nomDe(resa.passagerId, secours: resa.passagerEmail),
          espace.nomDe(resa.conducteurId, secours: resa.conducteurEmail),
          resa.route,
          resa.numero,
        ]))
          resa,
    ].take(12).toList();
    return CorpsFeuille(
      titre: 'Sur quelle réservation ?',
      texte: 'Chaque demande est liée à une réservation.',
      children: [
        TextField(
          autofocus: true,
          onChanged: (text) => setState(() => _query = text.trim()),
          decoration: const InputDecoration(
            labelText: 'Rechercher',
            hintText: 'Passager, conducteur, ville ou numéro',
            prefixIcon: Icon(Icons.search_rounded),
          ),
        ),
        const SizedBox(height: 12),
        if (found.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text('Aucune réservation ne correspond.'),
          ),
        for (final resa in found)
          InkWell(
            borderRadius: BorderRadius.circular(TripsRadii.md),
            hoverColor: TripsColors.greenTint,
            onTap: () => Navigator.of(context).pop(resa),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
              child: Row(
                children: [
                  Expanded(
                    child: CelluleCompte(
                      resa.passagerId,
                      secours: texteOu(resa.passagerEmail, 'Passager inconnu'),
                      detail:
                          '${resa.route}, ${resa.quand} · N° ${resa.numero}',
                    ),
                  ),
                  PaperTag(
                    resa.etat.label,
                    tone: toneResa(resa.etat),
                    hole: false,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _NouvelleDemande extends StatefulWidget {
  const _NouvelleDemande(this.type, this.resa);

  final TypeDemande type;
  final Resa resa;

  @override
  State<_NouvelleDemande> createState() => _NouvelleDemandeState();
}

class _NouvelleDemandeState extends State<_NouvelleDemande> {
  final _comment = TextEditingController();
  late final _amount = TextEditingController(
    text: widget.type == TypeDemande.remboursement && widget.resa.total > 0
        ? nombre(widget.resa.total).replaceAll(RegExp(r'\s'), '')
        : '',
  );
  bool _driver = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _comment.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final text = _comment.text.trim();
    if (text.isEmpty) {
      setState(() => _error = 'Décrivez ce que la personne signale.');
      return;
    }
    num? amount;
    if (widget.type == TypeDemande.remboursement &&
        _amount.text.trim().isNotEmpty) {
      amount = num.tryParse(
        _amount.text.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.'),
      );
      if (amount == null || amount <= 0) {
        setState(() => _error = 'Le montant doit être un nombre positif.');
        return;
      }
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final done = await executer(
      context,
      () => AdminService().ouvrirDemande(
        type: widget.type,
        resa: widget.resa,
        adminId: TripsSession.instance.uid,
        commentaire: text,
        parConducteur: _driver,
        montant: amount,
      ),
      succes: '${widget.type.label} enregistrée.',
    );
    if (!mounted) return;
    if (done) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final resa = widget.resa;
    final espace = EspaceAdmin.instance;
    return CorpsFeuille(
      titre: switch (widget.type) {
        TypeDemande.reclamation => 'Nouvelle réclamation',
        TypeDemande.probleme => 'Signaler un problème',
        TypeDemande.remboursement => 'Demande de remboursement',
      },
      texte:
          '${resa.route}, ${resa.quand}. Réservation n° ${resa.numero}.'
          '${widget.type == TypeDemande.remboursement ? ' YaPlace n’encaisse aucun paiement : cette demande est une trace à suivre.' : ''}',
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Retour'),
        ),
        PaperButton(
          label: 'Enregistrer',
          tone: PaperTone.forest,
          loading: _busy,
          onPressed: _busy ? null : _save,
        ),
      ],
      children: [
        const Text(
          'Qui se plaint ?',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 9,
          runSpacing: 9,
          children: [
            PaperChoice(
              label:
                  'Le passager, ${espace.nomDe(resa.passagerId, secours: texteOu(resa.passagerEmail, 'inconnu'))}',
              selected: !_driver,
              onTap: () => setState(() => _driver = false),
            ),
            PaperChoice(
              label:
                  'Le conducteur, ${espace.nomDe(resa.conducteurId, secours: texteOu(resa.conducteurEmail, 'inconnu'))}',
              selected: _driver,
              onTap: () => setState(() => _driver = true),
            ),
          ],
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _comment,
          minLines: 3,
          maxLines: 6,
          maxLength: 800,
          enabled: !_busy,
          decoration: const InputDecoration(
            labelText: 'Ce qui est demandé ou signalé',
            alignLabelWithHint: true,
          ),
        ),
        if (widget.type == TypeDemande.remboursement) ...[
          const SizedBox(height: 10),
          TextField(
            controller: _amount,
            enabled: !_busy,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9., ]')),
            ],
            decoration: const InputDecoration(
              labelText: 'Montant demandé (facultatif)',
              suffixText: 'FCFA',
            ),
          ),
        ],
        if (_error case final error?) ...[
          const SizedBox(height: 14),
          NoteScotchee(texte: error, ton: NoteTon.alerte, ruban: false),
        ],
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Fiche
// -----------------------------------------------------------------------------

/// La fiche d'une demande : son suivi complet. Elle suit la base en direct.
Future<void> ouvrirDemande(BuildContext context, String id) =>
    montrerFeuille<void>(
      context,
      label: 'le suivi de la demande',
      largeur: 820,
      builder: (_) => ListenableBuilder(
        listenable: Listenable.merge([EspaceAdmin.instance, adminOccupe]),
        builder: (_, _) {
          for (final item in EspaceAdmin.instance.demandes) {
            if (item.id == id) return _Fiche(item, page: context);
          }
          return const CorpsFeuille(
            titre: 'Demande introuvable',
            texte: 'Cette demande n’existe plus.',
          );
        },
      ),
    );

class _Fiche extends StatelessWidget {
  const _Fiche(this.demande, {required this.page});

  final Demande demande;
  final BuildContext page;

  @override
  Widget build(BuildContext context) {
    final espace = EspaceAdmin.instance;
    final resa = _resaDe(espace, demande);
    final busy = adminOccupe.value == demande.id;
    final actions = actionsDemande(
      page,
      demande,
    ).where((action) => action.label != 'Ouvrir le suivi').toList();
    return CorpsFeuille(
      titre: demande.type.label,
      actions: [
        for (final action in actions)
          PaperButton(
            label: action.label,
            icon: action.icone,
            tone: action.danger
                ? PaperTone.tomato
                : action.label == 'Confirmer la plainte'
                ? PaperTone.forest
                : PaperTone.paper,
            loading: busy && action.danger,
            onPressed: busy
                ? null
                : () {
                    if (action.label.startsWith('Voir')) {
                      Navigator.of(context).pop();
                    }
                    action.onTap();
                  },
          ),
      ],
      children: [
        if (!demande.confirmee) ...[
          NoteScotchee(
            ton: NoteTon.attente,
            ruban: false,
            icone: Icons.mark_email_unread_outlined,
            titre: 'Plainte à confirmer',
            texte: demande.plaignantEmail.isEmpty
                ? 'Confirmez que la demande est bien enregistrée.'
                : 'Confirmez la plainte : ${demande.plaignantEmail} recevra '
                      'un e-mail de confirmation.',
          ),
          const SizedBox(height: 22),
        ],
        SuiviDemande(demande, grand: true),
        const SizedBox(height: 10),
        SectionFiche(
          'La demande',
          children: [
            Donnee(
              label: 'Plaignant',
              valeur:
                  '${espace.nomDe(demande.plaignantId, secours: texteOu(demande.plaignantEmail, 'inconnu'))}, '
                  '${demande.parConducteur ? 'conducteur' : 'passager'}',
            ),
            Donnee(label: 'Ouverte le', valeur: horodate(demande.le)),
            Donnee(
              label: 'Ce qui est demandé',
              valeur: texteOu(demande.commentaire, 'Aucune précision écrite.'),
            ),
            if (demande.montant case final amount?)
              Donnee(label: 'Montant demandé', valeur: montant(amount)),
          ],
        ),
        SectionFiche(
          'La réservation',
          children: [
            if (resa == null)
              const Donnee(label: 'Réservation', valeur: 'Introuvable')
            else ...[
              Donnee(label: 'Trajet', valeur: resa.route),
              Donnee(label: 'Départ', valeur: horodate(resa.departLe)),
              Donnee(
                label: 'Réservation',
                valeur:
                    'N° ${resa.numero}, ${pluriel(resa.places, 'place')}, '
                    '${montant(resa.total)}',
              ),
              Donnee(label: 'État', valeur: resa.etat.label),
            ],
          ],
        ),
        Historique([
          for (final step in demande.suivi)
            (
              le: step.le,
              titre: step.etape.label,
              par: step.adminUid.isEmpty
                  ? ''
                  : espace.nomDe(step.adminUid, secours: 'l’administration'),
              texte: step.commentaire,
            ),
        ]),
        if (resa != null && espace.trajetDe(resa.trajetId) != null) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: CutLink(
              label: 'Ouvrir la fiche du trajet',
              onTap: () {
                Navigator.of(context).pop();
                ouvrirTrajet(page, resa.trajetId);
              },
            ),
          ),
        ],
      ],
    );
  }
}
