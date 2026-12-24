import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:material_ui/material_ui.dart';
import 'package:trips/administrateur/admin_widgets.dart';
import 'package:trips/controller/espace_admin.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/plafonds.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/champs.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/papier/scenes.dart';
import 'package:trips/theme/trips_theme.dart';

/// Les prix maximum des trajets : la formule, les distances entre villes et
/// entre communes, et les villes qui n'ont pas encore de distance.
///
/// Les changements se font sur un brouillon : chaque plafond se recalcule en
/// direct, et rien ne change pour les conducteurs avant « Enregistrer ».
class PlafondsAdmin extends StatefulWidget {
  const PlafondsAdmin({super.key});

  @override
  State<PlafondsAdmin> createState() => _PlafondsAdminState();
}

enum _Vue {
  formule('Formule', Icons.calculate_outlined),
  villes('Entre villes', Icons.route_outlined),
  communes('Entre communes', Icons.location_city_outlined),
  manquantes('À compléter', Icons.edit_note_rounded);

  const _Vue(this.label, this.icone);

  final String label;
  final IconData icone;
}

class _PlafondsAdminState extends State<PlafondsAdmin> {
  /// Le brouillon en cours. `null` : il suit le barème enregistré.
  Bareme? _brouillon;

  /// Change à chaque annulation : les champs repartent des valeurs du
  /// brouillon.
  int _generation = 0;
  _Vue _vue = _Vue.formule;
  String? _depart;
  String? _commune;
  String _recherche = '';
  bool _envoi = false;

  /// Les champs repartent des valeurs du brouillon quand elle change.
  String _version = '';

  Bareme _draft(Bareme saved) => _brouillon ??= saved.copie();

  void _changer(Bareme saved, void Function(Bareme draft) change) =>
      setState(() => change(_draft(saved)));

  void _annuler() => setState(() {
    _brouillon = null;
    _generation++;
  });

  Future<void> _enregistrer(Bareme draft) async {
    setState(() => _envoi = true);
    final session = TripsSession.instance;
    final done = await executer(
      context,
      () => enregistrerBareme(
        draft,
        auteur: session.email.isEmpty ? session.uid : session.email,
      ),
      succes: 'Les prix maximum sont à jour.',
    );
    if (!mounted) return;
    setState(() {
      _envoi = false;
      if (done) _brouillon = null;
    });
  }

  Future<void> _installer(EspaceAdmin espace) async {
    final DepartBareme depart;
    try {
      depart = await DepartBareme.lire();
    } on Object {
      if (mounted) {
        annoncer(
          context,
          'Les données de départ sont illisibles.',
          erreur: true,
        );
      }
      return;
    }
    if (!mounted) return;
    final cities = depart.lieux.where((place) => !place.commune).length;
    final communes = depart.lieux.length - cities;
    final sure = await confirmer(
      context,
      titre: 'Installer les villes et les prix maximum ?',
      texte:
          '$cities villes et $communes communes d’Abidjan, avec leurs lieux '
          'connus, s’ajoutent à la liste des villes. Une ville déjà présente '
          'garde ses lieux ; seuls ceux qui manquent s’ajoutent. Les '
          '${nombre(depart.bareme.kmVilles.length + depart.bareme.kmCommunes.length)} '
          'distances et la formule sont enregistrées.',
      action: 'Installer',
    );
    if (!sure || !mounted) return;
    setState(() => _envoi = true);
    final session = TripsSession.instance;
    await executer(
      context,
      () => installerBareme(
        depart: depart,
        existantes: espace.villes,
        auteur: session.email.isEmpty ? session.uid : session.email,
      ),
      succes: 'Les villes et les prix maximum sont installés.',
    );
    if (mounted) setState(() => _envoi = false);
  }

  @override
  Widget build(BuildContext context) => PageAdmin(
    titre: 'Prix maximum',
    decor: Decor.adminVilles,
    flux: const [FluxAdmin.villes, FluxAdmin.parametres],
    texte: (espace) => espace.bareme == null
        ? 'Les prix maximum ne sont pas encore installés.'
        : 'Le prix par place ne peut pas dépasser ces montants. '
              '${espace.bareme!.misAJourLe == null ? '' : 'Mis à jour le ${horodate(espace.bareme!.misAJourLe)}.'}',
    builder: (context, espace) {
      final saved = espace.bareme;
      if (saved == null) {
        return [
          EtatVide(
            titre: 'Aucun prix maximum',
            texte:
                'Tant qu’ils ne sont pas installés, aucun trajet ne peut être '
                'publié. Installez les villes de Côte d’Ivoire, les communes '
                'd’Abidjan, leurs distances et la formule : 4 000 F pour '
                '250 km, et 2 000, 5 000 ou 10 000 F dans Abidjan.',
            action: PaperButton(
              label: 'Installer les villes et les prix',
              icon: Icons.download_done_rounded,
              tone: PaperTone.forest,
              loading: _envoi,
              onPressed: _envoi ? null : () => _installer(espace),
            ),
          ),
        ];
      }
      // Un brouillon identique au barème enregistré n'a plus lieu d'être.
      if (_brouillon case final draft? when draft.pareil(saved)) {
        _brouillon = null;
      }
      final draft = _brouillon ?? saved;
      _version = '$_generation-${saved.misAJourLe?.millisecondsSinceEpoch}';
      final missing = _manquantes(espace, draft);
      return [
        Grille(
          min: 170,
          gap: 16,
          children: [
            Statistique(
              valeur: draft.villes.length,
              label: 'villes',
              icone: Icons.location_city_outlined,
            ),
            Statistique(
              valeur: draft.communes.length,
              label: 'communes d’Abidjan',
              icone: Icons.holiday_village_outlined,
              seed: 2,
            ),
            Statistique(
              valeur: draft.prixParKm,
              decimales: draft.prixParKm % 1 == 0 ? 0 : 1,
              suffixe: ' F',
              label: 'par km entre villes',
              icone: Icons.speed_rounded,
              seed: 3,
            ),
            Statistique(
              valeur: missing.length,
              label: 'villes sans distance',
              icone: Icons.edit_note_rounded,
              couleur: missing.isEmpty
                  ? TripsColors.card
                  : TripsColors.kraftSoft,
              seed: 4,
              onTap: () => setState(() => _vue = _Vue.manquantes),
            ),
          ],
        ),
        if (_brouillon != null)
          NoteScotchee(
            titre: 'Changements non enregistrés',
            texte:
                'Les plafonds affichés sont recalculés avec vos changements. '
                'Les conducteurs les verront après l’enregistrement ; les '
                'trajets déjà publiés ne changent pas.',
            icone: Icons.edit_rounded,
            ton: NoteTon.attente,
            action: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton(
                  onPressed: _envoi ? null : _annuler,
                  child: const Text('Annuler'),
                ),
                PaperButton(
                  label: 'Enregistrer',
                  icon: Icons.check_rounded,
                  tone: PaperTone.forest,
                  loading: _envoi,
                  onPressed: _envoi ? null : () => _enregistrer(draft),
                ),
              ],
            ),
          ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PaperTabs(
              tabs: [
                for (final vue in _Vue.values)
                  PaperTab(
                    vue.label,
                    icon: vue.icone,
                    count: vue == _Vue.manquantes && missing.isNotEmpty
                        ? missing.length
                        : null,
                  ),
              ],
              selected: _vue.index,
              onChanged: (i) => setState(() {
                _vue = _Vue.values[i];
                _recherche = '';
              }),
            ),
            PaperSheet(
              padding: const EdgeInsets.fromLTRB(22, 24, 22, 26),
              child: switch (_vue) {
                _Vue.formule => _formule(saved, draft),
                _Vue.villes => _villes(espace, saved, draft),
                _Vue.communes => _communes(saved, draft),
                _Vue.manquantes => _aCompleter(saved, draft, missing),
              },
            ),
          ],
        ),
      ];
    },
  );

  // ---------------------------------------------------------------------------
  // Formule
  // ---------------------------------------------------------------------------

  Widget _formule(Bareme saved, Bareme draft) {
    Widget field(
      String label,
      num value,
      void Function(Bareme draft, num value) set, {
      String suffixe = 'FCFA',
    }) => _Nombre(
      key: ValueKey('$_version-$label'),
      label: label,
      valeur: value,
      suffixe: suffixe,
      onChanged: (value) => _changer(saved, (draft) => set(draft, value)),
    );
    final city = draft.villeCommunes;
    final examples = [
      for (final name in const [
        'Grand-Bassam',
        'Yamoussoukro',
        'Bouaké',
        'Korhogo',
        'Odienné',
      ])
        if (draft.villes.contains(name)) (city, name),
    ];
    final communes = draft.communes;
    String? pick(String name) => communes.contains(name) ? name : null;
    final communeExamples = <(String, String)>[
      if (pick('Cocody') case final c?) (c, c),
      if ((pick('Cocody'), pick('Plateau')) case (final a?, final b?)) (a, b),
      if ((pick('Yopougon'), pick('Bingerville')) case (final a?, final b?))
        (a, b),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Entre villes', style: TripsType.display(24)),
        const SizedBox(height: 4),
        const Text(
          'Plafond = nombre de km × prix de référence / distance de référence.',
          style: _aide,
        ),
        const SizedBox(height: 16),
        Grille(
          min: 220,
          gap: 14,
          max: 3,
          children: [
            field(
              'Prix de référence',
              draft.prixReference,
              (d, v) => d.prixReference = v,
            ),
            field(
              'Pour une distance de',
              draft.kmReference,
              (d, v) => d.kmReference = v == 0 ? 1 : v,
              suffixe: 'km',
            ),
            _Lecture(
              label: 'Soit, par km',
              valeur:
                  '${nombre(num.parse(draft.prixParKm.toStringAsFixed(2)))} F',
            ),
          ],
        ),
        const SizedBox(height: 14),
        _Exemples(saved: saved, draft: draft, trajets: examples),
        const CutDivider(height: 40),
        Text('Entre communes d’Abidjan', style: TripsType.display(24)),
        const SizedBox(height: 4),
        Text(
          'Deux communes sont voisines jusqu’à ${nombre(draft.seuilKm)} km '
          'de route entre leurs centres ; au-delà, elles sont très éloignées. '
          'Dans une même ville, d’un lieu à un autre, on applique le premier '
          'montant.',
          style: _aide,
        ),
        const SizedBox(height: 16),
        Grille(
          min: 200,
          gap: 14,
          max: 4,
          children: [
            field(
              'Dans la même commune',
              draft.memeLieu,
              (d, v) => d.memeLieu = v.round(),
            ),
            field(
              'Communes voisines',
              draft.voisines,
              (d, v) => d.voisines = v.round(),
            ),
            field(
              'Communes très éloignées',
              draft.eloignees,
              (d, v) => d.eloignees = v.round(),
            ),
            field(
              'Voisines jusqu’à',
              draft.seuilKm,
              (d, v) => d.seuilKm = v,
              suffixe: 'km',
            ),
          ],
        ),
        const SizedBox(height: 14),
        _Exemples(saved: saved, draft: draft, trajets: communeExamples),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Distances
  // ---------------------------------------------------------------------------

  Widget _villes(EspaceAdmin espace, Bareme saved, Bareme draft) {
    final names = <String>{
      ...draft.villes,
      for (final city in espace.villes)
        if (!draft.estCommune(city.nom)) city.nom,
    }.toList()..sort((a, b) => sansAccents(a).compareTo(sansAccents(b)));
    final from = names.contains(_depart)
        ? _depart!
        : names.contains(draft.villeCommunes)
        ? draft.villeCommunes
        : names.firstOrNull;
    if (from == null) {
      return const Text('Aucune ville pour l’instant.', style: _aide);
    }
    return _Distances(
      key: ValueKey('$_version-villes-$from'),
      choix: [for (final name in names) (name, name)],
      depart: from,
      autres: [
        for (final name in names)
          if (name != from) name,
      ],
      recherche: _recherche,
      saved: saved,
      draft: draft,
      table: (bareme) => bareme.kmVilles,
      onDepart: (value) => setState(() {
        _depart = value;
        _recherche = '';
      }),
      onRecherche: (text) => setState(() => _recherche = text),
      onKm: (other, km) =>
          _changer(saved, (d) => Bareme.ecrire(d.kmVilles, from, other, km)),
    );
  }

  Widget _communes(Bareme saved, Bareme draft) {
    final names = [...draft.communes]
      ..sort((a, b) => sansAccents(a).compareTo(sansAccents(b)));
    if (names.isEmpty) {
      return const Text('Aucune commune pour l’instant.', style: _aide);
    }
    final from = names.contains(_commune) ? _commune! : names.first;
    return _Distances(
      key: ValueKey('$_version-communes-$from'),
      choix: [for (final name in names) (name, name)],
      depart: from,
      autres: [
        for (final name in names)
          if (name != from) name,
      ],
      recherche: _recherche,
      saved: saved,
      draft: draft,
      table: (bareme) => bareme.kmCommunes,
      onDepart: (value) => setState(() {
        _commune = value;
        _recherche = '';
      }),
      onRecherche: (text) => setState(() => _recherche = text),
      onKm: (other, km) =>
          _changer(saved, (d) => Bareme.ecrire(d.kmCommunes, from, other, km)),
    );
  }

  // ---------------------------------------------------------------------------
  // À compléter
  // ---------------------------------------------------------------------------

  /// Les villes de la liste qui n'ont encore aucune distance.
  static List<Ville> _manquantes(EspaceAdmin espace, Bareme draft) => [
    for (final city in espace.villes)
      if (city.nom.isNotEmpty && !draft.connait(city.nom)) city,
  ];

  Widget _aCompleter(Bareme saved, Bareme draft, List<Ville> missing) {
    if (missing.isEmpty) {
      return const Text(
        'Toutes les villes de la liste ont des distances : chaque trajet a '
        'son prix maximum.',
        style: _aide,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Ces villes sont proposées aux conducteurs mais n’ont aucune '
          'distance : un trajet qui les touche ne peut pas être publié. '
          'Saisissez au moins les distances vers les villes proches, ou '
          'rangez-la parmi les communes d’Abidjan.',
          style: _aide,
        ),
        const SizedBox(height: 14),
        for (final city in missing)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 160),
                  child: Text(
                    city.nom,
                    style: const TextStyle(
                      color: TripsColors.ink,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                PaperButton(
                  label: 'Saisir ses distances',
                  icon: Icons.route_outlined,
                  tone: PaperTone.paper,
                  onPressed: () => setState(() {
                    _vue = _Vue.villes;
                    _depart = city.nom;
                    _recherche = '';
                  }),
                ),
                TextButton.icon(
                  onPressed: () => _changer(saved, (d) {
                    d.communes = [...d.communes, city.nom];
                    _vue = _Vue.communes;
                    _commune = city.nom;
                  }),
                  icon: const Icon(Icons.holiday_village_outlined, size: 19),
                  label: Text('C’est une commune de ${draft.villeCommunes}'),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

const _aide = TextStyle(color: TripsColors.muted, fontSize: 14.5, height: 1.45);

// -----------------------------------------------------------------------------
// Pièces
// -----------------------------------------------------------------------------

/// Un nombre à modifier. Il prévient à chaque chiffre tapé.
class _Nombre extends StatelessWidget {
  const _Nombre({
    super.key,
    required this.label,
    required this.valeur,
    required this.onChanged,
    this.suffixe = 'FCFA',
  });

  final String label;
  final num? valeur;
  final ValueChanged<num> onChanged;
  final String suffixe;

  @override
  Widget build(BuildContext context) => TextFormField(
    initialValue: valeur == null ? '' : _texte(valeur!),
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.,]'))],
    decoration: InputDecoration(labelText: label, suffixText: suffixe),
    onChanged: (text) {
      final value = num.tryParse(text.replaceAll(',', '.'));
      if (value != null && value >= 0) onChanged(value);
    },
  );

  static String _texte(num value) =>
      value % 1 == 0 ? '${value.toInt()}' : '$value';
}

/// Une valeur calculée, à côté des champs.
class _Lecture extends StatelessWidget {
  const _Lecture({required this.label, required this.valeur});

  final String label;
  final String valeur;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: _aide),
      Text(valeur, style: TripsType.display(28, height: 1.15)),
    ],
  );
}

/// Quelques trajets, avec leur plafond actuel et le nouveau.
class _Exemples extends StatelessWidget {
  const _Exemples({
    required this.saved,
    required this.draft,
    required this.trajets,
  });

  final Bareme saved;
  final Bareme draft;
  final List<(String, String)> trajets;

  @override
  Widget build(BuildContext context) {
    if (trajets.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        color: TripsColors.greenTint,
        borderRadius: BorderRadius.circular(TripsRadii.sm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Exemples',
            style: TextStyle(
              color: TripsColors.moss,
              fontSize: 13,
              fontWeight: FontWeight.w800,
              letterSpacing: .6,
            ),
          ),
          for (final (a, b) in trajets)
            _LigneExemple(
              trajet: a == b ? '$a → $a' : '$a → $b',
              detail: draft.explication(a, b),
              avant: saved.calculer(a, b),
              apres: draft.calculer(a, b),
            ),
        ],
      ),
    );
  }
}

class _LigneExemple extends StatelessWidget {
  const _LigneExemple({
    required this.trajet,
    required this.detail,
    required this.avant,
    required this.apres,
  });

  final String trajet;
  final String detail;
  final int? avant;
  final int? apres;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Wrap(
      spacing: 12,
      runSpacing: 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 210),
          child: Text(
            trajet,
            style: const TextStyle(
              color: TripsColors.ink,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Text(detail, style: _aide),
        _Montant(avant: avant, apres: apres),
      ],
    ),
  );
}

/// Le plafond, et l'ancien barré quand il change.
class _Montant extends StatelessWidget {
  const _Montant({required this.avant, required this.apres});

  final int? avant;
  final int? apres;

  @override
  Widget build(BuildContext context) {
    final changed = avant != apres;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (changed && avant != null) ...[
          Text(
            montant(avant!),
            style: const TextStyle(
              color: TripsColors.muted,
              fontSize: 14,
              decoration: TextDecoration.lineThrough,
            ),
          ),
          const SizedBox(width: 8),
        ],
        Text(
          apres == null ? 'Pas de plafond' : montant(apres!),
          style: TextStyle(
            color: apres == null
                ? TripsColors.tomatoDark
                : changed
                ? TripsColors.tomatoDeep
                : TripsColors.forest,
            fontSize: 15.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

/// Les distances depuis une ville (ou une commune) vers toutes les autres,
/// chacune modifiable, avec le plafond qui en découle.
class _Distances extends StatelessWidget {
  const _Distances({
    super.key,
    required this.choix,
    required this.depart,
    required this.autres,
    required this.recherche,
    required this.saved,
    required this.draft,
    required this.table,
    required this.onDepart,
    required this.onRecherche,
    required this.onKm,
  });

  final List<(String, String)> choix;
  final String depart;
  final List<String> autres;
  final String recherche;
  final Bareme saved;
  final Bareme draft;
  final Map<String, int> Function(Bareme bareme) table;
  final ValueChanged<String> onDepart;
  final ValueChanged<String> onRecherche;
  final void Function(String other, int? km) onKm;

  @override
  Widget build(BuildContext context) {
    final km = table(draft);
    final before = table(saved);
    final query = sansAccents(recherche);
    final rows =
        [
          for (final other in autres)
            if (query.isEmpty || sansAccents(other).contains(query)) other,
        ]..sort((a, b) {
          final (x, y) = (
            Bareme.lire(km, depart, a),
            Bareme.lire(km, depart, b),
          );
          if (x == null || y == null) {
            return x == y
                ? sansAccents(a).compareTo(sansAccents(b))
                : x == null
                ? 1
                : -1;
          }
          return x.compareTo(y);
        });
    final known = autres.where((o) => Bareme.lire(km, depart, o) != null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 14,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 280,
              child: PaperSelect<String>(
                label: 'Au départ de',
                icon: Icons.trip_origin_rounded,
                value: depart,
                items: choix,
                onChanged: onDepart,
              ),
            ),
            SizedBox(
              width: 260,
              child: TextField(
                onChanged: onRecherche,
                decoration: const InputDecoration(
                  labelText: 'Chercher une destination',
                  prefixIcon: Icon(Icons.search_rounded, size: 21),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          '${known.length} distance${known.length > 1 ? 's' : ''} sur '
          '${autres.length}. Une distance vide : pas de plafond, la '
          'publication est bloquée sur ce trajet.',
          style: _aide,
        ),
        const SizedBox(height: 8),
        for (final other in rows)
          _LigneDistance(
            key: ValueKey('$depart|$other'),
            destination: other,
            km: Bareme.lire(km, depart, other),
            modifiee:
                Bareme.lire(km, depart, other) !=
                Bareme.lire(before, depart, other),
            detail: draft.explication(depart, other),
            avant: saved.calculer(depart, other),
            apres: draft.calculer(depart, other),
            onKm: (value) => onKm(other, value),
          ),
        if (rows.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text('Aucune destination à ce nom.', style: _aide),
          ),
      ],
    );
  }
}

class _LigneDistance extends StatelessWidget {
  const _LigneDistance({
    super.key,
    required this.destination,
    required this.km,
    required this.modifiee,
    required this.detail,
    required this.avant,
    required this.apres,
    required this.onKm,
  });

  final String destination;
  final int? km;
  final bool modifiee;
  final String detail;
  final int? avant;
  final int? apres;
  final ValueChanged<int?> onKm;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 6),
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
    decoration: BoxDecoration(
      color: modifiee ? TripsColors.kraftSoft : TripsColors.paper,
      borderRadius: BorderRadius.circular(TripsRadii.sm),
      border: Border.all(color: TripsColors.lineSoft),
    ),
    child: Wrap(
      spacing: 14,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 170,
          child: Text(
            destination,
            style: const TextStyle(
              color: TripsColors.ink,
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        SizedBox(
          width: 112,
          child: TextFormField(
            initialValue: km == null ? '' : '$km',
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              isDense: true,
              hintText: '—',
              suffixText: 'km',
            ),
            onChanged: (text) => onKm(text.isEmpty ? null : int.tryParse(text)),
          ),
        ),
        _Montant(avant: avant, apres: apres),
        if (km != null) Text(detail, style: _aide.copyWith(fontSize: 13.5)),
      ],
    ),
  );
}
