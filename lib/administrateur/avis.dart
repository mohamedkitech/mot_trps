import 'package:material_ui/material_ui.dart';
import 'package:trips/administrateur/admin_widgets.dart';
import 'package:trips/administrateur/trajets.dart';
import 'package:trips/controller/admin_service.dart';
import 'package:trips/controller/base.dart';
import 'package:trips/controller/espace_admin.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/papier/scenes.dart';
import 'package:trips/theme/trips_theme.dart';

enum _Filtre {
  tous('Tous'),
  surConducteurs('Sur des conducteurs'),
  surPassagers('Sur des passagers'),
  equipe('De l’équipe'),
  mauvais('Notes de 1 ou 2');

  const _Filtre(this.label);

  final String label;

  bool garde(Avis avis) => switch (this) {
    tous => true,
    surConducteurs => !avis.parConducteur,
    surPassagers => avis.parConducteur,
    equipe => avis.parAdmin,
    mauvais => avis.note > 0 && avis.note <= 2,
  };
}

/// Tous les avis échangés entre conducteurs et passagers, rangés par trajet.
/// L'équipe peut aussi noter un membre elle-même.
class AvisAdm extends StatefulWidget {
  const AvisAdm({super.key});

  @override
  State<AvisAdm> createState() => _AvisAdmState();
}

class _AvisAdmState extends State<AvisAdm> {
  static const _parPage = 8;

  String _query = '';
  _Filtre _filter = _Filtre.tous;
  int _shown = _parPage;

  static String _summary(EspaceAdmin espace) {
    final reviews = espace.avis;
    if (reviews.isEmpty) return 'Aucun avis n’a encore été laissé.';
    final trips = espace.avisParTrajet.keys.where((id) => id.isNotEmpty);
    return '${pluriel(reviews.length, 'avis', plusieurs: 'avis')} sur '
        '${pluriel(trips.length, 'trajet')}, moyenne '
        '${noteSur5(moyenneDe(reviews))} sur 5.';
  }

  bool _matches(EspaceAdmin espace, Avis avis) => trouve(_query, [
    espace.nomDe(avis.auteurId),
    espace.nomDe(_cible(avis)),
    avis.commentaire,
    espace.trajetDe(avis.trajetId)?.route ?? '',
  ]);

  @override
  Widget build(BuildContext context) => PageAdmin(
    titre: 'Avis',
    decor: Decor.adminMembres,
    flux: const [
      FluxAdmin.avis,
      FluxAdmin.trajets,
      FluxAdmin.comptes,
      FluxAdmin.reservations,
    ],
    texte: _summary,
    action: PaperButton(
      label: 'Donner un avis',
      icon: Icons.rate_review_outlined,
      onPressed: () => donnerAvis(context),
    ),
    builder: (context, espace) {
      final kept = [
        for (final avis in espace.avis)
          if (_filter.garde(avis) && _matches(espace, avis)) avis,
      ];
      // Les groupes, du trajet le plus récemment noté au plus ancien.
      final groups = <String, List<Avis>>{};
      for (final avis in kept) {
        groups.putIfAbsent(avis.trajetId, () => []).add(avis);
      }
      final entries = groups.entries.toList();
      final shown = entries.take(_shown).toList();
      return [
        OutilsAdmin<_Filtre>(
          indice: 'Membre, ville ou mot du commentaire',
          onRecherche: (text) => setState(() {
            _query = text;
            _shown = _parPage;
          }),
          filtre: _filter,
          onFiltre: (value) => setState(() {
            _filter = value;
            _shown = _parPage;
          }),
          filtres: [
            for (final filter in _Filtre.values)
              (
                filter,
                filter.label,
                espace.avis
                    .where((a) => filter.garde(a) && _matches(espace, a))
                    .length,
              ),
          ],
        ),
        if (entries.isEmpty)
          EtatVide(
            titre: espace.avis.isEmpty ? 'Aucun avis' : 'Aucun avis trouvé',
            texte: espace.avis.isEmpty
                ? 'Les avis apparaissent ici, trajet par trajet, quand les '
                      'voyageurs se notent après l’arrivée.'
                : 'Essayez un autre nom ou un autre filtre.',
          ),
        for (final (i, MapEntry(key: tripId, value: reviews)) in shown.indexed)
          _Groupe(tripId: tripId, avis: reviews, seed: 30 + i),
        if (entries.length > shown.length)
          Align(
            alignment: Alignment.centerLeft,
            child: PaperButton(
              label: 'Afficher la suite (${entries.length - shown.length})',
              icon: Icons.expand_more_rounded,
              tone: PaperTone.paper,
              onPressed: () => setState(() => _shown += _parPage),
            ),
          ),
      ];
    },
  );
}

/// La personne dont parle l'avis. Les plus anciens ne la nomment pas : elle se
/// déduit du rôle de l'auteur.
String _cible(Avis avis) => avis.cibleId.isNotEmpty
    ? avis.cibleId
    : avis.parConducteur
    ? avis.passagerId
    : texteDe(avis.data['id_conducteur']);

/// Les avis d'un trajet, sur une feuille.
class _Groupe extends StatelessWidget {
  const _Groupe({required this.tripId, required this.avis, required this.seed});

  final String tripId;
  final List<Avis> avis;
  final int seed;

  @override
  Widget build(BuildContext context) {
    final espace = EspaceAdmin.instance;
    final trip = espace.trajetDe(tripId);
    final title = tripId.isEmpty
        ? 'Avis de l’équipe hors trajet'
        : trip?.route ?? 'Trajet supprimé';
    return PaperSheet(
      seed: seed,
      padding: const EdgeInsets.fromLTRB(26, 26, 26, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 10,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: TripsType.display(25, height: 1.05)),
                  if (trip != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      '${majuscule(trip.quand)} · conduit par '
                      '${espace.nomDe(trip.conducteurId, secours: texteOu(trip.conducteurEmail, 'un conducteur'))}',
                      style: const TextStyle(
                        color: TripsColors.inkSoft,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PaperStars(moyenneDe(avis), size: 20),
                  const SizedBox(width: 10),
                  Text(
                    pluriel(avis.length, 'avis', plusieurs: 'avis'),
                    style: const TextStyle(color: TripsColors.muted),
                  ),
                  if (trip != null) ...[
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'Ouvrir la fiche du trajet',
                      icon: const Icon(Icons.open_in_new_rounded, size: 20),
                      onPressed: () => ouvrirTrajet(context, trip.id),
                    ),
                  ],
                ],
              ),
            ],
          ),
          const CutDivider(height: 26),
          for (final (i, item) in avis.indexed) ...[
            if (i > 0) const Divider(height: 1, color: TripsColors.lineSoft),
            _Ligne(item),
          ],
        ],
      ),
    );
  }
}

class _Ligne extends StatelessWidget {
  const _Ligne(this.avis);

  final Avis avis;

  @override
  Widget build(BuildContext context) {
    final espace = EspaceAdmin.instance;
    final author = avis.parAdmin
        ? 'L’équipe (${espace.nomDe(avis.auteurId, secours: 'administration')})'
        : espace.nomDe(avis.auteurId);
    final target = espace.nomDe(_cible(avis));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    PaperStars(avis.note.toDouble(), size: 18),
                    Text(
                      '$author → $target',
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    PaperTag(
                      avis.parAdmin
                          ? 'Équipe'
                          : avis.parConducteur
                          ? 'Conducteur → passager'
                          : 'Passager → conducteur',
                      tone: avis.parAdmin ? TagTone.forest : TagTone.paper,
                      hole: false,
                    ),
                  ],
                ),
                if (avis.commentaire.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    insecable('« ${avis.commentaire} »'),
                    style: const TextStyle(fontSize: 15.5, height: 1.45),
                  ),
                ],
                if (avis.criteres.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    [
                      for (final MapEntry(:key, :value)
                          in avis.criteres.entries)
                        '$key $value/5',
                    ].join(' · '),
                    style: const TextStyle(
                      color: TripsColors.muted,
                      fontSize: 13.5,
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  horodate(avis.le),
                  style: const TextStyle(
                    color: TripsColors.muted,
                    fontSize: 13.5,
                  ),
                ),
              ],
            ),
          ),
          MenuLigne([
            ActionLigne(
              Icons.delete_outline_rounded,
              'Supprimer l’avis',
              () => _supprimer(context, avis),
              danger: true,
            ),
          ]),
        ],
      ),
    );
  }
}

Future<void> _supprimer(BuildContext context, Avis avis) async {
  final sure = await confirmer(
    context,
    titre: 'Supprimer cet avis ?',
    texte:
        'Il disparaît du profil de ${EspaceAdmin.instance.nomDe(_cible(avis))} '
        'et de sa note moyenne. C’est définitif.',
    action: 'Supprimer',
    danger: true,
  );
  if (!sure || !context.mounted) return;
  await executer(
    context,
    () => Base.firestore.collection('avis').doc(avis.id).delete(),
    succes: 'Avis supprimé.',
  );
}

// -----------------------------------------------------------------------------
// Avis de l'équipe
// -----------------------------------------------------------------------------

/// L'équipe note un conducteur ou un passager. Sans [cibleId], on choisit le
/// membre dans la feuille.
Future<void> donnerAvis(
  BuildContext context, {
  String cibleId = '',
  String trajetId = '',
}) => montrerFeuille<void>(
  context,
  label: 'l’avis de l’équipe',
  largeur: 600,
  builder: (_) => _DonnerAvis(cibleId: cibleId, trajetId: trajetId),
);

class _DonnerAvis extends StatefulWidget {
  const _DonnerAvis({required this.cibleId, required this.trajetId});

  final String cibleId;
  final String trajetId;

  @override
  State<_DonnerAvis> createState() => _DonnerAvisState();
}

class _DonnerAvisState extends State<_DonnerAvis> {
  final _comment = TextEditingController();
  late String _target = widget.cibleId;
  late String _trip = widget.trajetId;
  String _query = '';
  bool _driver = true;
  int _note = 0;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final account = EspaceAdmin.instance.compte(_target);
    if (account != null) _driver = account.conducteur;
  }

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_target.isEmpty) {
      setState(() => _error = 'Choisissez le membre à noter.');
      return;
    }
    if (_note == 0) {
      setState(() => _error = 'Choisissez une note, de 1 à 5 étoiles.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final done = await executer(
      context,
      () => AdminService().publierAvis(
        adminId: TripsSession.instance.uid,
        cibleId: _target,
        cibleConduisait: _driver,
        note: _note,
        commentaire: _comment.text,
        trajetId: _trip,
      ),
      succes: 'Avis publié.',
    );
    if (!mounted) return;
    if (done) {
      Navigator.of(context).pop();
    } else {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final espace = EspaceAdmin.instance;
    final account = espace.compte(_target);
    // Les trajets que ce membre a faits, dans le rôle choisi.
    final trips = account == null
        ? const <Trajet>[]
        : _driver
        ? espace.trajetsDe(account.id)
        : [
            for (final resa in espace.reservationsFaitesPar(account.id))
              ?espace.trajetDe(resa.trajetId),
          ];
    final people = [
      for (final item in espace.comptes)
        if (!item.archive &&
            trouve(_query, [item.nomOu(''), item.email, item.telephone]))
          item,
    ].take(8).toList();
    return CorpsFeuille(
      titre: 'Donner un avis',
      texte:
          'L’avis de l’équipe s’ajoute à ceux des voyageurs, avec la mention '
          '« Équipe ».',
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Retour'),
        ),
        PaperButton(
          label: 'Publier l’avis',
          tone: PaperTone.forest,
          loading: _busy,
          onPressed: _busy ? null : _save,
        ),
      ],
      children: [
        if (account == null) ...[
          TextField(
            autofocus: true,
            onChanged: (text) => setState(() => _query = text.trim()),
            decoration: const InputDecoration(
              labelText: 'Membre à noter',
              hintText: 'Nom, e-mail ou téléphone',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
          const SizedBox(height: 8),
          for (final item in people)
            InkWell(
              borderRadius: BorderRadius.circular(TripsRadii.md),
              hoverColor: TripsColors.greenTint,
              onTap: () => setState(() {
                _target = item.id;
                _driver = item.conducteur;
                _trip = '';
              }),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                child: CelluleCompte(
                  item.id,
                  secours: texteOu(item.email, 'Compte sans nom'),
                  detail: item.roleLisible,
                ),
              ),
            ),
        ] else ...[
          Row(
            children: [
              Expanded(
                child: CelluleCompte(
                  account.id,
                  detail: account.roleLisible,
                  taille: 48,
                ),
              ),
              if (widget.cibleId.isEmpty)
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                          _target = '';
                          _trip = '';
                        }),
                  child: const Text('Changer'),
                ),
            ],
          ),
          const SizedBox(height: 18),
          const Text(
            'Vous le notez comme',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 9,
            runSpacing: 9,
            children: [
              PaperChoice(
                label: 'Conducteur',
                selected: _driver,
                onTap: _busy
                    ? null
                    : () => setState(() {
                        _driver = true;
                        _trip = '';
                      }),
              ),
              PaperChoice(
                label: 'Passager',
                selected: !_driver,
                onTap: _busy
                    ? null
                    : () => setState(() {
                        _driver = false;
                        _trip = '';
                      }),
              ),
            ],
          ),
          if (trips.isNotEmpty) ...[
            const SizedBox(height: 18),
            PaperSelectTrajet(
              trajets: trips,
              value: _trip,
              onChanged: (value) => setState(() => _trip = value),
            ),
          ],
          const SizedBox(height: 20),
          PaperStars(
            _note.toDouble(),
            size: 34,
            label: 'Note',
            onChanged: _busy ? null : (value) => setState(() => _note = value),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _comment,
            enabled: !_busy,
            minLines: 3,
            maxLines: 6,
            maxLength: 500,
            decoration: const InputDecoration(
              labelText: 'Commentaire',
              alignLabelWithHint: true,
            ),
          ),
        ],
        if (_error case final error?) ...[
          const SizedBox(height: 12),
          NoteScotchee(texte: error, ton: NoteTon.alerte, ruban: false),
        ],
      ],
    );
  }
}

/// Le trajet auquel rattacher l'avis, ou aucun.
class PaperSelectTrajet extends StatelessWidget {
  const PaperSelectTrajet({
    super.key,
    required this.trajets,
    required this.value,
    required this.onChanged,
  });

  final List<Trajet> trajets;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
    initialValue: value,
    isExpanded: true,
    decoration: const InputDecoration(labelText: 'Trajet concerné'),
    items: [
      const DropdownMenuItem(
        value: '',
        child: Text('Aucun trajet en particulier'),
      ),
      for (final trip in {for (final t in trajets) t.id: t}.values)
        DropdownMenuItem(
          value: trip.id,
          child: Text(
            '${trip.route}, ${dateCourte(trip.departLe)}',
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ],
    onChanged: (value) => onChanged(value ?? ''),
  );
}
