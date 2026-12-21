import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/administrateur/admin_widgets.dart';
import 'package:trips/administrateur/avis.dart';
import 'package:trips/administrateur/dossier.dart';
import 'package:trips/controller/admin_service.dart';
import 'package:trips/controller/base.dart';
import 'package:trips/controller/espace_admin.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/controller/verification_service.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/papier/scenes.dart';
import 'package:trips/theme/trips_theme.dart';

/// Le registre des comptes : qui est inscrit, ce qu'il fait sur YaPlace, et les
/// décisions prises à son sujet.
class UtilisateursAdm extends StatefulWidget {
  const UtilisateursAdm({super.key});

  @override
  State<UtilisateursAdm> createState() => _UtilisateursAdmState();
}

enum _Filtre {
  tous('Tous'),
  conducteurs('Conducteurs'),
  passagers('Passagers'),
  verifies('Vérifiés'),
  nonVerifies('Non vérifiés'),
  suspendus('Suspendus'),
  archives('Archivés');

  const _Filtre(this.label);

  final String label;

  /// Un compte archivé n'apparaît que sous « Archivés ».
  bool garde(Compte account) => switch (this) {
    archives => account.archive,
    _ when account.archive => false,
    tous => true,
    conducteurs => account.conducteur,
    passagers => account.passager,
    verifies => account.etat == EtatCompte.verifie,
    nonVerifies => account.etat == EtatCompte.nonVerifie,
    suspendus => account.suspendu,
  };
}

class _UtilisateursAdmState extends State<UtilisateursAdm> {
  final _busy = <String>{};
  var _filter = _Filtre.tous;
  var _search = '';
  var _byName = false;

  bool _matches(Compte account) =>
      _search.isEmpty ||
      [
        account.nomOu(''),
        texteDe(account.data['nom']),
        texteDe(account.data['prenom']),
        account.email,
        account.telephone,
      ].any((text) => text.toLowerCase().contains(_search)) ||
      _samePhone(account.telephone);

  /// « 07 01 02 » retrouve « +2250701020304 ».
  bool _samePhone(String phone) {
    if (!RegExp(r'^[\d\s+().-]+$').hasMatch(_search)) return false;
    final digits = _search.replaceAll(RegExp(r'\D'), '');
    return digits.length > 2 &&
        phone.replaceAll(RegExp(r'\D'), '').contains(digits);
  }

  Future<void> _run(Compte account, Future<void> Function() action) async {
    if (!_busy.add(account.id)) return;
    setState(() {});
    try {
      await action();
    } finally {
      _busy.remove(account.id);
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) => PageAdmin(
    titre: 'Comptes',
    decor: Decor.adminMembres,
    flux: const [
      FluxAdmin.comptes,
      FluxAdmin.trajets,
      FluxAdmin.reservations,
      FluxAdmin.avis,
    ],
    texte: (space) {
      final open = space.comptes.where((account) => !account.archive);
      final now = DateTime.now();
      final recent = open.where((account) {
        final date = account.depuis;
        return date != null && date.year == now.year && date.month == now.month;
      }).length;
      final suspended = open.where((account) => account.suspendu).length;
      return '${pluriel(open.length, 'membre inscrit', plusieurs: 'membres inscrits')}'
          '${recent > 0 ? ', dont $recent ce mois-ci' : ''}.'
          '${suspended > 0 ? ' ${pluriel(suspended, 'compte est suspendu', plusieurs: 'comptes sont suspendus')}.' : ''}';
    },
    builder: (context, space) {
      final accounts = [
        for (final account in space.comptes)
          if (_filter.garde(account) && _matches(account)) account,
      ];
      if (_byName) {
        accounts.sort(
          (a, b) => a
              .nomOu(a.email)
              .toLowerCase()
              .compareTo(b.nomOu(b.email).toLowerCase()),
        );
      }
      return [
        OutilsAdmin<_Filtre>(
          indice: 'Nom, e-mail ou téléphone',
          onRecherche: (text) => setState(() => _search = text),
          filtres: [
            for (final filter in _Filtre.values)
              (filter, filter.label, space.comptes.where(filter.garde).length),
          ],
          filtre: _filter,
          onFiltre: (filter) => setState(() => _filter = filter),
        ),
        if (accounts.length > 1)
          Align(
            alignment: Alignment.centerLeft,
            child: CutLink(
              label: _byName
                  ? 'Classer par date d’inscription'
                  : 'Classer par nom',
              icon: Icons.swap_vert_rounded,
              onTap: () => setState(() => _byName = !_byName),
            ),
          ),
        Registre<Compte>(
          // Un autre filtre repart du haut de la liste.
          key: ValueKey((_filter, _byName)),
          elements: accounts,
          nom: 'compte',
          colonnes: const [
            ('Membre', 5),
            ('Contact', 5),
            ('Inscription', 3),
            ('Activité', 3),
            ('Note', 2),
            ('État', 3),
          ],
          cellules: (account) => _cells(space, account),
          occupe: (account) => _busy.contains(account.id),
          onOuvrir: (account) => _open(account.id),
          actions: (account) => _actions(context, account),
          vide: _search.isEmpty
              ? EtatVide(
                  titre: 'Aucun compte ici',
                  texte: switch (_filter) {
                    _Filtre.suspendus => 'Aucun compte n’est suspendu.',
                    _Filtre.archives => 'Aucun compte n’est archivé.',
                    _ => 'Aucun membre ne correspond à ce filtre.',
                  },
                )
              : const EtatVide(
                  titre: 'Aucun compte trouvé',
                  texte:
                      'Essayez une autre partie du nom, de l’adresse e-mail ou '
                      'du numéro, ou changez de filtre.',
                ),
        ),
      ];
    },
  );

  List<Widget> _cells(EspaceAdmin space, Compte account) {
    final trips = space.trajetsDe(account.id).length;
    final bookings = space.reservationsFaitesPar(account.id).length;
    final reviews = _avisRecus(space, account.id);
    final rating = moyenneDe(reviews);
    return [
      CelluleCompte(
        account.id,
        secours: 'Compte sans nom',
        detail: _estMoi(account)
            ? '${account.roleLisible}, vous'
            : account.roleLisible,
      ),
      CelluleTexte(
        account.email.isEmpty ? 'E-mail non renseigné' : account.email,
        detail: account.telephone.isEmpty
            ? 'Téléphone non renseigné'
            : account.telephone,
      ),
      Text(
        account.depuis == null
            ? 'Non datée'
            : insecable(dateLongue(account.depuis)),
        style: const TextStyle(fontSize: 15, height: 1.35),
      ),
      Text(
        trips + bookings == 0
            ? 'Aucune'
            : [
                if (trips > 0) pluriel(trips, 'trajet'),
                if (bookings > 0) pluriel(bookings, 'réservation'),
              ].join('\n'),
        style: TextStyle(
          fontSize: 15,
          height: 1.4,
          color: trips + bookings == 0 ? TripsColors.muted : TripsColors.ink,
        ),
      ),
      if (rating == 0)
        const Text(
          'Pas noté',
          style: TextStyle(color: TripsColors.muted, fontSize: 15),
        )
      else
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.star_rounded, color: TripsColors.tomato, size: 20),
            const SizedBox(width: 4),
            Text(noteSur5(rating), style: TripsType.data(16)),
          ],
        ),
      _Etat(account.etat),
    ];
  }

  List<ActionLigne> _actions(BuildContext context, Compte account) => [
    ActionLigne(
      Icons.person_outline_rounded,
      'Voir la fiche',
      () => _open(account.id),
    ),
    ActionLigne(
      Icons.edit_outlined,
      'Modifier la fiche',
      () => modifierFiche(context, account),
    ),
    ActionLigne(
      Icons.rate_review_outlined,
      'Donner un avis',
      () => donnerAvis(context, cibleId: account.id),
    ),
    if (account.aUnDossier)
      ActionLigne(
        Icons.folder_open_outlined,
        'Examiner le dossier',
        () => ouvrirDossier(context, account.id),
      ),
    for (final action in _DecisionCompte.possibles(account))
      ActionLigne(
        action.icone,
        action.label,
        () => _decide(context, account, action),
        danger: action.danger,
      ),
  ];

  Future<void> _decide(
    BuildContext context,
    Compte account,
    _DecisionCompte action,
  ) => _run(account, () => action.demander(context, account));

  Future<void> _open(String uid) => _ouvrirCompte(
    context,
    uid,
    decider: (context, account, action) => _decide(context, account, action),
  );
}

/// Ouvre la fiche d'un membre, depuis n'importe quelle page de
/// l'administration. Elle suit la base en direct.
Future<void> ouvrirCompte(BuildContext context, String uid) =>
    _ouvrirCompte(context, uid);

Future<void> _ouvrirCompte(
  BuildContext context,
  String uid, {
  Future<void> Function(
    BuildContext context,
    Compte account,
    _DecisionCompte action,
  )?
  decider,
}) => montrerFeuille<void>(
  context,
  label: 'la fiche du membre',
  largeur: 860,
  builder: (_) => ListenableBuilder(
    listenable: EspaceAdmin.instance,
    builder: (sheet, _) {
      final account = EspaceAdmin.instance.compte(uid);
      return account == null
          ? const CorpsFeuille(
              titre: 'Compte introuvable',
              texte: 'Ce compte n’existe plus.',
            )
          : _FicheCompte(
              compte: account,
              decider: (sheet, action) => decider == null
                  ? action.demander(sheet, account)
                  : decider(sheet, account, action),
            );
    },
  ),
);

bool _estMoi(Compte account) => account.id == TripsSession.instance.uid;

/// Les avis reçus. Les plus anciens ne nomment pas leur destinataire : il se
/// déduit alors du rôle de l'auteur.
List<Avis> _avisRecus(EspaceAdmin space, String uid) => [
  ...space.avisSur(uid),
  for (final review in space.avisSur(''))
    if ((review.parConducteur
            ? review.passagerId
            : texteDe(review.data['id_conducteur'])) ==
        uid)
      review,
];

class _Etat extends StatelessWidget {
  const _Etat(this.etat);

  final EtatCompte etat;

  @override
  Widget build(BuildContext context) => PaperTag(
    etat.label,
    tone: switch (etat) {
      EtatCompte.verifie => TagTone.sage,
      EtatCompte.nonVerifie => TagTone.kraft,
      EtatCompte.suspendu => TagTone.tomato,
      EtatCompte.archive => TagTone.paper,
    },
  );
}

// -----------------------------------------------------------------------------
// Décisions sur un compte
// -----------------------------------------------------------------------------

enum _DecisionCompte {
  verifier('verify', 'Vérifier le compte', Icons.verified_user_outlined),
  reactiver('reactivate', 'Réactiver', Icons.restart_alt_rounded),
  suspendre('suspend', 'Suspendre', Icons.block_rounded, danger: true),
  archiver('delete', 'Archiver', Icons.inventory_2_outlined, danger: true);

  const _DecisionCompte(
    this.code,
    this.label,
    this.icone, {
    this.danger = false,
  });

  /// La valeur écrite dans l'historique du compte.
  final String code;
  final String label;
  final IconData icone;
  final bool danger;

  /// Personne ne peut se bloquer soi-même.
  static List<_DecisionCompte> possibles(Compte account) => [
    if (!account.verifie && !account.archive) verifier,
    if (account.suspendu) reactiver,
    if (!_estMoi(account) && !account.archive) ...[
      if (!account.suspendu) suspendre,
      archiver,
    ],
  ];

  Future<void> demander(BuildContext context, Compte account) async {
    final name = account.nomOu('ce membre');
    switch (this) {
      case verifier:
        // Les contrôles automatiques encore ouverts sont dits, sans bloquer :
        // l'équipe peut vérifier un compte qu'elle a contrôlé elle-même.
        final missing = [
          for (final check in VerificationService.controlesIdentite(
            user: account.data,
            dossier: EspaceAdmin.instance.dossierDe(account.id),
            numeroDejaUtilise: false,
            now: DateTime.now(),
          ))
            if (check.bloquant && !check.ok) check.manque,
        ];
        final comment = await demanderMotif(
          context,
          titre: 'Vérifier ce compte ?',
          texte:
              '$name portera la marque des membres vérifiés.'
              '${missing.isEmpty ? ' Tous les contrôles sont remplis.' : ' Contrôles encore ouverts : ${missing.join(', ')}. Vérifiez seulement si vous avez contrôlé ces points vous-même.'}',
          action: 'Vérifier le compte',
          label: 'Ce que vous avez contrôlé',
          facultatif: missing.isEmpty,
          danger: false,
        );
        if (comment == null || !context.mounted) return;
        await executer(
          context,
          () => AdminService().verifierCompte(
            uid: account.id,
            adminId: TripsSession.instance.uid,
            adminName: TripsSession.instance.name,
            commentaire: comment,
          ),
          succes: 'Le compte de $name est vérifié.',
        );
      case reactiver:
        final agreed = await confirmer(
          context,
          titre: 'Réactiver ce compte ?',
          texte: '$name pourra de nouveau se connecter et réserver.',
          action: 'Réactiver',
        );
        if (!agreed || !context.mounted) return;
        var inAuth = true;
        final done = await executer(context, () async {
          inAuth = await AdminService().suspendreDansAuth(
            uid: account.id,
            suspendre: false,
          );
          await _ecrire(account, '');
        }, succes: 'Le compte de $name est réactivé.');
        if (done && !inAuth && context.mounted) _authIndisponible(context);
      case suspendre || archiver:
        final suspends = this == suspendre;
        final reason = await demanderMotif(
          context,
          titre: suspends ? 'Suspendre ce compte ?' : 'Archiver ce compte ?',
          texte: suspends
              ? '$name ne pourra plus se connecter. Vous pourrez réactiver le '
                    'compte à tout moment. Le motif reste dans son historique.'
              : '$name perdra l’accès à son compte. Ses trajets et ses '
                    'réservations sont conservés. Vous ne pourrez pas le '
                    'réactiver d’ici.',
          action: label,
          suggestions: suspends
              ? const [
                  'Signalements répétés',
                  'Comportement dangereux',
                  'Fausses informations',
                  'Absences répétées au départ',
                ]
              : const [
                  'Demande du membre',
                  'Compte en double',
                  'Faux compte',
                  'Fraude',
                ],
        );
        if (reason == null || !context.mounted) return;
        var inAuth = true;
        final done = await executer(
          context,
          () async {
            // D'abord Firebase Auth : la personne est déconnectée et ne peut
            // plus se reconnecter. Puis le profil, que l'interface lit.
            if (_estMoi(account)) {
              throw StateError(
                'Vous ne pouvez pas bloquer votre propre compte.',
              );
            }
            inAuth = await AdminService().suspendreDansAuth(
              uid: account.id,
              suspendre: true,
              motif: reason,
            );
            await _ecrire(account, reason);
          },
          succes: suspends
              ? 'Le compte de $name est suspendu : la connexion est bloquée.'
              : 'Le compte de $name est archivé.',
        );
        if (done && !inAuth && context.mounted) _authIndisponible(context);
    }
  }

  /// La fonction serveur n'est pas déployée : le compte est bloqué dans
  /// YaPlace (la session se ferme d'elle-même), mais pas dans Firebase Auth.
  static void _authIndisponible(BuildContext context) => annoncer(
    context,
    'Décision enregistrée dans YaPlace. La fonction « definirSuspension » '
    'n’est pas déployée : Firebase Auth n’a pas été modifié.',
    erreur: true,
  );

  Future<void> _ecrire(Compte account, String reason) {
    final admin = TripsSession.instance.uid;
    if (danger && _estMoi(account)) {
      throw StateError('Vous ne pouvez pas bloquer votre propre compte.');
    }
    final now = Timestamp.now();
    return Base.firestore.collection('users').doc(account.id).set({
      'accountStatusUpdatedAt': now,
      'accountStatusUpdatedBy': admin,
      'accountStatusHistory': FieldValue.arrayUnion([
        {
          'action': code,
          'date': now,
          'adminUid': admin,
          if (reason.isNotEmpty) 'commentaire': reason,
        },
      ]),
      ...switch (this) {
        suspendre => {
          'accountStatus': 'suspended',
          'suspended': true,
          'suspendedAt': now,
        },
        archiver => {
          'accountStatus': 'deleted',
          'suspended': false,
          'deletedAt': now,
        },
        _ => {
          'accountStatus': 'active',
          'suspended': false,
          'suspendedAt': FieldValue.delete(),
        },
      },
    }, SetOptions(merge: true));
  }
}

// -----------------------------------------------------------------------------
// Fiche d'un membre
// -----------------------------------------------------------------------------

typedef _Sanction = ({String titre, String motif, String admin, DateTime? le});

List<_Sanction> _sanctions(Compte account) {
  final history = account.data['accountStatusHistory'];
  return [
    if (history is List)
      for (final item in history)
        if (carteDe(item) case final entry when entry.isNotEmpty)
          (
            titre: switch (texteDe(entry['action'])) {
              'verify' => 'Compte vérifié',
              'edit' => 'Fiche modifiée',
              'suspend' => 'Compte suspendu',
              'reactivate' => 'Compte réactivé',
              'delete' => 'Compte archivé',
              _ => 'Compte modifié',
            },
            motif: texteDe(entry['commentaire']),
            admin: texteDe(entry['adminUid']),
            le: dateDe(entry['date']),
          ),
  ]..sort((a, b) => (b.le ?? DateTime(1970)).compareTo(a.le ?? DateTime(1970)));
}

class _FicheCompte extends StatelessWidget {
  const _FicheCompte({required this.compte, required this.decider});

  final Compte compte;
  final void Function(BuildContext context, _DecisionCompte action) decider;

  @override
  Widget build(BuildContext context) {
    final space = EspaceAdmin.instance;
    final reviews = _avisRecus(space, compte.id);
    final history = _sanctions(compte);
    final reports = compte.data['messagesSignales'];
    final actions = _DecisionCompte.possibles(compte);
    String rating(bool asDriver) {
      final list = reviews.where((item) => item.parConducteur != asDriver);
      final value = moyenneDe(list);
      return value == 0
          ? 'Pas encore noté'
          : '${noteSur5(value)} sur 5 (${list.length} avis)';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _entete(context),
        if (compte.suspendu || compte.archive) ...[
          const SizedBox(height: 22),
          NoteScotchee(
            ton: NoteTon.alerte,
            icone: compte.archive
                ? Icons.inventory_2_outlined
                : Icons.block_rounded,
            titre: compte.archive ? 'Compte archivé' : 'Compte suspendu',
            texte: switch (history.firstOrNull) {
              final last? when last.motif.isNotEmpty => last.motif,
              _ => 'Ce membre ne peut plus se connecter.',
            },
          ),
        ],
        if (compte.bio.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text(
            insecable('« ${compte.bio} »'),
            style: const TextStyle(
              color: TripsColors.inkSoft,
              fontSize: 16.5,
              height: 1.5,
            ),
          ),
        ],
        SectionFiche(
          'Coordonnées',
          children: [
            Donnee(
              label: 'E-mail',
              valeur: texteOu(compte.email, 'Non renseigné'),
              icone: Icons.mail_outline_rounded,
            ),
            Donnee(
              label: 'Téléphone',
              valeur: texteOu(compte.telephone, 'Non renseigné'),
              icone: Icons.phone_outlined,
            ),
            Donnee(
              label: 'Ville',
              valeur: texteOu(compte.ville, 'Non renseignée'),
              icone: Icons.place_outlined,
            ),
            Donnee(
              label: 'Inscription',
              valeur: compte.depuis == null
                  ? 'Non datée'
                  : dateLongue(compte.depuis),
              icone: Icons.event_outlined,
            ),
          ],
        ),
        SectionFiche(
          'Vérifications',
          children: [
            _Verification(
              'E-mail',
              compte.emailVerifie,
              non: 'Non confirmé',
              oui: 'Confirmé',
            ),
            _Verification(
              'Téléphone',
              compte.telephoneVerifie,
              non: 'Non confirmé',
              oui: 'Confirmé',
            ),
            _Verification(
              'Identité',
              compte.verifie,
              oui: 'Vérifiée',
              non: switch (texteDe(compte.data['statutVerification'])) {
                'en_attente' => 'Demande à examiner',
                'a_completer' => 'À compléter',
                'rejete' => 'Rejetée',
                'revoque' => 'Révoquée',
                _ => 'Non vérifiée',
              },
            ),
            _Verification(
              'Permis de conduire',
              compte.permisVerifie,
              oui: 'Vérifié',
              non: switch (texteDe(compte.data['statutPermis'])) {
                'en_attente' => 'Demande à examiner',
                'a_completer' => 'À compléter',
                'rejete' => 'Rejeté',
                'revoque' => 'Révoqué',
                _ => 'Non vérifié',
              },
            ),
          ],
        ),
        SectionFiche(
          'Activité',
          children: [
            Donnee(
              label: 'Trajets publiés',
              valeur: '${space.trajetsDe(compte.id).length}',
              icone: Icons.route_outlined,
            ),
            Donnee(
              label: 'Réservations faites',
              valeur: '${space.reservationsFaitesPar(compte.id).length}',
              icone: Icons.confirmation_number_outlined,
            ),
            Donnee(
              label: 'Note comme conducteur',
              valeur: rating(true),
              icone: Icons.star_outline_rounded,
            ),
            Donnee(
              label: 'Note comme passager',
              valeur: rating(false),
              icone: Icons.star_outline_rounded,
            ),
            if (reports is List && reports.isNotEmpty)
              Donnee(
                label: 'Messages signalés',
                valeur: '${reports.length}',
                icone: Icons.flag_outlined,
              ),
          ],
        ),
        if (reviews.isNotEmpty) ...[
          const CutDivider(height: 34),
          Text('Derniers avis reçus', style: TripsType.display(22)),
          for (final (i, review) in reviews.take(3).indexed) ...[
            if (i > 0) const Divider(height: 1, color: TripsColors.lineSoft),
            _AvisRecu(review),
          ],
        ],
        const CutDivider(height: 34),
        Text('Historique du compte', style: TripsType.display(22)),
        const SizedBox(height: 10),
        if (history.isEmpty)
          const Text(
            'Aucune modification ni suspension.',
            style: TextStyle(color: TripsColors.inkSoft, fontSize: 16),
          )
        else
          for (final entry in history) _LigneSanction(entry),
        if (_estMoi(compte)) ...[
          const SizedBox(height: 20),
          const NoteScotchee(
            ruban: false,
            icone: Icons.lock_outline_rounded,
            texte:
                'C’est votre compte. Vous ne pouvez ni le suspendre ni '
                'l’archiver.',
          ),
        ],
        ...[
          const SizedBox(height: 28),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              PaperButton(
                label: 'Modifier la fiche',
                icon: Icons.edit_outlined,
                tone: PaperTone.paper,
                onPressed: () => modifierFiche(context, compte),
              ),
              PaperButton(
                label: 'Donner un avis',
                icon: Icons.rate_review_outlined,
                tone: PaperTone.paper,
                onPressed: () => donnerAvis(context, cibleId: compte.id),
              ),
              if (compte.aUnDossier)
                PaperButton(
                  label: 'Examiner le dossier',
                  icon: Icons.folder_open_outlined,
                  tone: PaperTone.forest,
                  onPressed: () => ouvrirDossier(context, compte.id),
                ),
              for (final action in actions)
                PaperButton(
                  label: action.label,
                  icon: action.icone,
                  tone: action == _DecisionCompte.suspendre
                      ? PaperTone.tomato
                      : PaperTone.paper,
                  onPressed: () => decider(context, action),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _entete(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      PaperAvatar(
        compte.nomOu('?'),
        size: MediaQuery.sizeOf(context).width < 560 ? 58 : 76,
        verified: compte.verifie,
      ),
      const SizedBox(width: 18),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                compte.nomOu('Compte sans nom'),
                style: TripsType.display(32, height: 1.02),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _Etat(compte.etat),
                Text(
                  compte.roleLisible,
                  style: const TextStyle(
                    color: TripsColors.inkSoft,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      IconButton(
        tooltip: 'Fermer',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.close_rounded),
      ),
    ],
  );
}

class _Verification extends StatelessWidget {
  const _Verification(
    this.label,
    this.ok, {
    required this.oui,
    required this.non,
  });

  final String label;
  final bool ok;
  final String oui;
  final String non;

  @override
  Widget build(BuildContext context) => Donnee(
    label: label,
    valeur: ok ? oui : non,
    icone: ok
        ? Icons.check_circle_rounded
        : Icons.radio_button_unchecked_rounded,
  );
}

class _AvisRecu extends StatelessWidget {
  const _AvisRecu(this.avis);

  final Avis avis;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            PaperStars(avis.note.toDouble(), size: 19),
            Text(
              EspaceAdmin.instance.nomDe(avis.auteurId),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            Text(
              '${avis.parConducteur ? 'conducteur' : 'passager'}'
              '${avis.le == null ? '' : ', ${dateLongue(avis.le)}'}',
              style: const TextStyle(color: TripsColors.muted, fontSize: 14.5),
            ),
          ],
        ),
        if (avis.commentaire.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            insecable('« ${avis.commentaire} »'),
            style: const TextStyle(fontSize: 16, height: 1.5),
          ),
        ],
      ],
    ),
  );
}

class _LigneSanction extends StatelessWidget {
  const _LigneSanction(this.entree);

  final _Sanction entree;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          entree.titre,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        if (entree.motif.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            entree.motif,
            style: const TextStyle(fontSize: 16, height: 1.45),
          ),
        ],
        const SizedBox(height: 2),
        Text(
          '${horodate(entree.le)}'
          '${entree.admin.isEmpty ? '' : ', par ${EspaceAdmin.instance.nomDe(entree.admin, secours: 'un administrateur')}'}',
          style: const TextStyle(color: TripsColors.muted, fontSize: 14.5),
        ),
      ],
    ),
  );
}

// -----------------------------------------------------------------------------
// Modifier la fiche
// -----------------------------------------------------------------------------

/// L'équipe corrige la fiche d'un membre : nom, téléphone, ville, et ce
/// qu'elle a confirmé elle-même (e-mail, téléphone).
Future<void> modifierFiche(BuildContext context, Compte account) =>
    montrerFeuille<void>(
      context,
      label: 'la modification de la fiche',
      largeur: 600,
      builder: (_) => _ModifierFiche(account),
    );

class _ModifierFiche extends StatefulWidget {
  const _ModifierFiche(this.compte);

  final Compte compte;

  @override
  State<_ModifierFiche> createState() => _ModifierFicheState();
}

class _ModifierFicheState extends State<_ModifierFiche> {
  late final _name = TextEditingController(text: widget.compte.nomOu(''));
  late final _phone = TextEditingController(text: widget.compte.telephone);
  late final _city = TextEditingController(text: widget.compte.ville);
  late final _bio = TextEditingController(text: widget.compte.bio);
  late bool _email = widget.compte.emailVerifie;
  late bool _tel = widget.compte.telephoneVerifie;
  late String _role = switch (widget.compte.role) {
    'conducteur' || 'passager' || 'mixte' => widget.compte.role,
    _ => 'mixte',
  };
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _city.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final account = widget.compte;
    final name = _name.text.trim();
    final phone = _phone.text.trim();
    final city = _city.text.trim();
    final bio = _bio.text.trim();
    final changes = <String, dynamic>{
      if (name.isNotEmpty && name != account.nomOu('')) 'name': name,
      if (phone != account.telephone) 'numero': phone,
      if (city != account.ville) 'city': city,
      if (bio != account.bio) 'bio': bio,
      if (_email != account.emailVerifie) ...{
        'emailVerified': _email,
        'emailVerifie': _email,
      },
      if (_tel != account.telephoneVerifie) ...{
        'phoneVerified': _tel,
        'telephoneVerifie': _tel,
      },
      if (!account.admin && _role != account.role) 'role': _role,
    };
    if (changes.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    final summary = [
      if (changes.containsKey('name')) 'Nom : $name.',
      if (changes.containsKey('numero'))
        'Téléphone : ${texteOu(phone, 'effacé')}.',
      if (changes.containsKey('city')) 'Ville : ${texteOu(city, 'effacée')}.',
      if (changes.containsKey('bio')) 'Présentation modifiée.',
      if (changes.containsKey('emailVerified'))
        _email ? 'E-mail confirmé par l’équipe.' : 'E-mail à confirmer.',
      if (changes.containsKey('phoneVerified'))
        _tel ? 'Téléphone confirmé par l’équipe.' : 'Téléphone à confirmer.',
      if (changes.containsKey('role')) 'Rôle : $_role.',
    ].join(' ');
    setState(() => _busy = true);
    final done = await executer(
      context,
      () => AdminService().modifierFiche(
        uid: account.id,
        adminId: TripsSession.instance.uid,
        changements: changes,
        resume: summary,
      ),
      succes: 'Fiche mise à jour.',
    );
    if (!mounted) return;
    if (done) {
      Navigator.of(context).pop();
    } else {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => CorpsFeuille(
    titre: 'Modifier la fiche',
    texte:
        'Chaque correction est notée dans l’historique du compte. L’adresse '
        'e-mail de connexion (${texteOu(widget.compte.email, 'aucune')}) ne '
        'se change pas d’ici.',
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
      TextField(
        controller: _name,
        enabled: !_busy,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(labelText: 'Nom complet'),
      ),
      const SizedBox(height: 14),
      TextField(
        controller: _phone,
        enabled: !_busy,
        keyboardType: TextInputType.phone,
        decoration: const InputDecoration(labelText: 'Téléphone'),
      ),
      const SizedBox(height: 14),
      TextField(
        controller: _city,
        enabled: !_busy,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(labelText: 'Ville'),
      ),
      const SizedBox(height: 14),
      TextField(
        controller: _bio,
        enabled: !_busy,
        minLines: 2,
        maxLines: 4,
        maxLength: 300,
        decoration: const InputDecoration(
          labelText: 'Présentation',
          alignLabelWithHint: true,
        ),
      ),
      if (!widget.compte.admin) ...[
        const SizedBox(height: 6),
        const Text(
          'Rôle',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 9,
          runSpacing: 9,
          children: [
            for (final (value, label) in const [
              ('mixte', 'Conducteur et passager'),
              ('conducteur', 'Conducteur'),
              ('passager', 'Passager'),
            ])
              PaperChoice(
                label: label,
                selected: _role == value,
                onTap: _busy ? null : () => setState(() => _role = value),
              ),
          ],
        ),
      ],
      const SizedBox(height: 14),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: _email,
        onChanged: _busy ? null : (value) => setState(() => _email = value),
        title: const Text('E-mail confirmé'),
        subtitle: const Text('L’équipe a vérifié cette adresse.'),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: _tel,
        onChanged: _busy ? null : (value) => setState(() => _tel = value),
        title: const Text('Téléphone confirmé'),
        subtitle: const Text('L’équipe a joint ce numéro.'),
      ),
    ],
  );
}
