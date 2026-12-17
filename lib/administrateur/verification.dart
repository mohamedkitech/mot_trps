import 'package:material_ui/material_ui.dart';
import 'package:trips/administrateur/admin_widgets.dart';
import 'package:trips/administrateur/dossier.dart';
import 'package:trips/controller/espace_admin.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/papier/scenes.dart';
import 'package:trips/theme/trips_theme.dart';

/// Les dossiers de vérification : la file à examiner, le registre complet,
/// puis les décisions déjà prises.
class VerificationAdm extends StatefulWidget {
  const VerificationAdm({super.key});

  @override
  State<VerificationAdm> createState() => _VerificationAdmState();
}

enum _Filtre {
  tous('Tous', null),
  attente('En attente', EtatDossier.attente),
  incomplets('À compléter', EtatDossier.incomplet),
  verifies('Vérifiés', EtatDossier.verifie),
  rejetes('Rejetés', EtatDossier.rejete),
  revoques('Révoqués', EtatDossier.revoque);

  const _Filtre(this.label, this.etat);

  final String label;
  final EtatDossier? etat;

  bool garde(Compte account) => etat == null || account.dossier == etat;
}

class _VerificationAdmState extends State<VerificationAdm> {
  var _filter = _Filtre.tous;
  var _search = '';
  var _allDecisions = false;

  bool _matches(EspaceAdmin space, Compte account) =>
      _search.isEmpty ||
      [
        account.nomOu(''),
        texteDe(account.data['nom']),
        texteDe(account.data['prenom']),
        account.email,
        account.telephone,
        texteDe(account.data['numeroPiece']),
        texteDe(space.dossierDe(account.id)?['numero_piece']),
        texteDe(space.dossierDe(account.id)?['numero_permis']),
      ].any((text) => text.toLowerCase().contains(_search));

  static List<DecisionPrise> _decisions(EspaceAdmin space) => [
    for (final account in space.comptes) ...decisionsDe(account),
  ]..sort((a, b) => (b.le ?? DateTime(1970)).compareTo(a.le ?? DateTime(1970)));

  @override
  Widget build(BuildContext context) => PageAdmin(
    titre: 'Dossiers',
    decor: Decor.adminDossiers,
    espace: 30,
    flux: const [FluxAdmin.comptes, FluxAdmin.dossiers],
    texte: (space) {
      final waiting = space.dossiersEnAttente.length;
      final now = DateTime.now();
      final today = _decisions(space).where((decision) {
        final date = decision.le;
        return date != null && DateUtils.isSameDay(date, now);
      }).length;
      return '${waiting == 0 ? 'Aucun dossier n’attend votre décision.' : '${pluriel(waiting, 'dossier attend votre décision', plusieurs: 'dossiers attendent votre décision')}.'}'
          '${today > 0 ? ' ${pluriel(today, 'décision prise', plusieurs: 'décisions prises')} aujourd’hui.' : ''}';
    },
    builder: (context, space) {
      // La plus ancienne demande passe en premier.
      final queue = space.dossiersEnAttente.reversed.toList();
      final files = [
        for (final account in space.dossiers)
          if (_filter.garde(account) && _matches(space, account)) account,
      ];
      final decisions = _decisions(space);
      return [
        if (queue.isNotEmpty) _File(queue),
        const TitreBloc('Tous les dossiers', taille: 34),
        OutilsAdmin<_Filtre>(
          indice: 'Nom, e-mail, téléphone ou numéro de pièce',
          onRecherche: (text) => setState(() => _search = text),
          filtres: [
            for (final filter in _Filtre.values)
              (filter, filter.label, space.dossiers.where(filter.garde).length),
          ],
          filtre: _filter,
          onFiltre: (filter) => setState(() => _filter = filter),
        ),
        Registre<Compte>(
          key: ValueKey(_filter),
          elements: files,
          nom: 'dossier',
          colonnes: const [
            ('Membre', 5),
            ('Pièce', 4),
            ('Demande', 3),
            ('Permis', 3),
            ('État', 3),
          ],
          cellules: (account) {
            final file = space.dossierDe(account.id);
            final licence = PartieDossier.permis.etat(account);
            return [
              CelluleCompte(
                account.id,
                secours: 'Compte sans nom',
                detail: account.email,
              ),
              CelluleTexte(
                typePieceDe(account, file),
                detail: texteOu(
                  file?['numero_piece'],
                  texteDe(account.data['numeroPiece']),
                ),
              ),
              Text(
                account.demandeLe == null
                    ? 'Non datée'
                    : dateLongue(account.demandeLe),
                style: const TextStyle(fontSize: 15, height: 1.35),
              ),
              Text(
                licence == EtatDossier.aucun ? 'Pas envoyé' : licence.label,
                style: TextStyle(
                  color: licence == EtatDossier.aucun
                      ? TripsColors.muted
                      : TripsColors.ink,
                  fontSize: 15,
                ),
              ),
              EtiquetteDossier(account.dossier),
            ];
          },
          onOuvrir: (account) => ouvrirDossier(context, account.id),
          vide: EtatVide(
            titre: _search.isEmpty
                ? 'Aucun dossier ici'
                : 'Aucun dossier trouvé',
            texte: _search.isEmpty
                ? 'Aucun dossier n’est dans cet état.'
                : 'Essayez une autre partie du nom ou du numéro, ou changez de '
                      'filtre.',
          ),
        ),
        if (decisions.isNotEmpty) _historique(decisions),
      ];
    },
  );

  Widget _historique(List<DecisionPrise> decisions) {
    final shown = decisions.take(_allDecisions ? 20 : 4);
    return PaperSheet(
      seed: 41,
      tape: true,
      padding: const EdgeInsets.fromLTRB(24, 30, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Dernières décisions', style: TripsType.display(28)),
          const SizedBox(height: 8),
          for (final (i, decision) in shown.indexed) ...[
            if (i > 0) const Divider(height: 1, color: TripsColors.lineSoft),
            LigneDecision(
              decision,
              onTap: () => ouvrirDossier(context, decision.compte.id),
            ),
          ],
          if (decisions.length > 4) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: PaperButton(
                label: _allDecisions ? 'Réduire' : 'Afficher la suite',
                tone: PaperTone.paper,
                onPressed: () => setState(() => _allDecisions = !_allDecisions),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// File d'attente
// -----------------------------------------------------------------------------

/// Le plus ancien dossier en grand, les suivants empilés à côté.
class _File extends StatefulWidget {
  const _File(this.dossiers);

  final List<Compte> dossiers;

  @override
  State<_File> createState() => _FileState();
}

class _FileState extends State<_File> {
  static const _step = 4;
  var _shown = _step;

  @override
  Widget build(BuildContext context) {
    final [first, ...next] = widget.dossiers;
    final left = next.length - _shown;
    final main = _GrandeChemise(first);
    if (next.isEmpty) return main;
    return DeuxColonnes(
      gap: 34,
      gauche: main,
      droite: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Ensuite', style: TripsType.display(24)),
          const SizedBox(height: 10),
          for (final (i, account) in next.take(_shown).indexed) ...[
            if (i > 0) const SizedBox(height: 14),
            _PetiteChemise(account, rang: i),
          ],
          if (left > 0) ...[
            const SizedBox(height: 18),
            Align(
              alignment: Alignment.centerLeft,
              child: PaperButton(
                label:
                    'Voir ${pluriel(left, 'autre dossier', plusieurs: 'autres dossiers')}',
                tone: PaperTone.paper,
                onPressed: () => setState(() => _shown += _step * 2),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// « Identité et permis de conduire »
String _aExaminer(Compte account) {
  final parts = [
    for (final part in PartieDossier.values)
      if (part.etat(account) == EtatDossier.attente) part.label.toLowerCase(),
  ];
  return parts.isEmpty ? 'Dossier à examiner' : majuscule(parts.join(' et '));
}

/// « Attend depuis 2 jours »
String _attente(Compte account) {
  final date = account.demandeLe;
  if (date == null) return 'Demande non datée';
  final days = DateUtils.dateOnly(DateTime.now())
      .difference(DateUtils.dateOnly(date))
      .inDays;
  return days <= 0
      ? 'Reçu aujourd’hui'
      : days == 1
      ? 'Reçu hier'
      : 'Attend depuis ${pluriel(days, 'jour')}';
}

/// Une chemise en kraft : un onglet, des feuilles qui dépassent.
class _Chemise extends StatelessWidget {
  const _Chemise({
    required this.seed,
    required this.child,
    required this.onTap,
    required this.label,
    this.onglet = 150,
    this.decalage = 26,
    this.angle = 0,
    this.padding = const EdgeInsets.all(20),
  });

  final int seed;
  final Widget child;
  final VoidCallback onTap;
  final String label;
  final double onglet;
  final double decalage;
  final double angle;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: angle,
    child: Stack(
      children: [
        Positioned(
          top: 0,
          left: decalage,
          child: PaperSheet(
            seed: seed + 1,
            width: onglet,
            height: 44,
            color: TripsColors.kraft,
            shadows: TripsShadows.soft,
          ),
        ),
        for (final (i, tilt) in const [.006, -.004].indexed)
          Positioned.fill(
            top: 10 + i * 5,
            left: 16 + i * 6,
            right: 22 - i * 8,
            bottom: 20,
            child: PaperSheet(
              seed: seed + 2 + i,
              angle: tilt,
              shadows: TripsShadows.soft,
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 24),
          child: PaperSheet(
            seed: seed,
            color: TripsColors.kraft,
            padding: padding,
            onTap: onTap,
            semanticLabel: label,
            child: child,
          ),
        ),
      ],
    ),
  );
}

class _GrandeChemise extends StatelessWidget {
  const _GrandeChemise(this.compte);

  final Compte compte;

  @override
  Widget build(BuildContext context) {
    final file = EspaceAdmin.instance.dossierDe(compte.id);
    var total = 0;
    var checked = 0;
    for (final part in PartieDossier.values) {
      for (final document in part.documents(file)) {
        total++;
        if (part.controle(file, document).isNotEmpty) checked++;
      }
    }
    void open() => ouvrirDossier(context, compte.id);
    return _Chemise(
      seed: 60,
      label: 'Dossier de ${compte.nomOu(compte.email)}',
      onTap: open,
      padding: const EdgeInsets.fromLTRB(28, 28, 28, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PaperAvatar(
                compte.nomOu(compte.email),
                size: 64,
                color: TripsColors.card,
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Text(
                  compte.nomOu(compte.email),
                  style: TripsType.display(36, height: 1),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            _aExaminer(compte),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            [
              _attente(compte),
              if (total > 0)
                checked == 0
                    ? '${pluriel(total, 'photo')} à contrôler'
                    : '$checked sur ${pluriel(total, 'photo contrôlée', plusieurs: 'photos contrôlées')}',
            ].join('. '),
            style: const TextStyle(fontSize: 16.5, height: 1.5),
          ),
          const SizedBox(height: 24),
          PaperButton(
            label: 'Examiner ce dossier',
            icon: Icons.folder_open_outlined,
            onPressed: open,
          ),
        ],
      ),
    );
  }
}

class _PetiteChemise extends StatelessWidget {
  const _PetiteChemise(this.compte, {required this.rang});

  final Compte compte;
  final int rang;

  @override
  Widget build(BuildContext context) => _Chemise(
    seed: 70 + rang * 5,
    angle: paperNoise(8, rang) * .008,
    onglet: 92,
    // Les onglets se décalent, comme dans un tiroir.
    decalage: 22 + (rang % 3) * 78,
    padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
    label: 'Dossier de ${compte.nomOu(compte.email)}',
    onTap: () => ouvrirDossier(context, compte.id),
    child: Row(
      children: [
        PaperAvatar(
          compte.nomOu(compte.email),
          size: 44,
          color: TripsColors.card,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                compte.nomOu(compte.email),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${_aExaminer(compte)}. ${_attente(compte)}',
                style: const TextStyle(fontSize: 15, height: 1.35),
              ),
            ],
          ),
        ),
        const Icon(Icons.chevron_right_rounded),
      ],
    ),
  );
}
