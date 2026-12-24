import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:trips/administrateur/admin_widgets.dart';
import 'package:trips/administrateur/trajets.dart';
import 'package:trips/controller/base.dart';
import 'package:trips/controller/espace_admin.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/plafonds.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/papier/scenes.dart';
import 'package:trips/papier/villes.dart';
import 'package:trips/theme/trips_theme.dart';

/// Les villes proposées à la recherche et à la publication, avec leurs points
/// de rendez-vous.
class VillesAdn extends StatefulWidget {
  const VillesAdn({super.key});

  @override
  State<VillesAdn> createState() => _VillesAdnState();
}

class _VillesAdnState extends State<VillesAdn> {
  static const _page = 12;
  String _query = '';
  int _shown = _page;

  static String _summary(EspaceAdmin espace) {
    final cities = espace.villes;
    if (cities.isEmpty) return 'Aucune ville n’est encore desservie.';
    final places = cities.fold(0, (sum, city) => sum + city.lieux.length);
    return '${pluriel(cities.length, 'ville')} et '
        '${pluriel(places, 'lieu', plusieurs: 'lieux')} de rendez-vous.';
  }

  @override
  Widget build(BuildContext context) => PageAdmin(
    titre: 'Villes',
    decor: Decor.adminVilles,
    flux: const [FluxAdmin.villes, FluxAdmin.trajets, FluxAdmin.parametres],
    texte: _summary,
    action: PaperButton(
      label: 'Ajouter une ville',
      icon: Icons.add_rounded,
      onPressed: () => _ouvrir(context, null),
    ),
    builder: (context, espace) {
      final found = [
        for (final city in espace.villes)
          if (trouve(_query, [city.nom, ...city.lieux])) city,
      ];
      return [
        OutilsAdmin<void>(
          indice: 'Ville ou lieu',
          onRecherche: (text) => setState(() {
            _query = text;
            _shown = _page;
          }),
        ),
        if (espace.villes.isEmpty)
          const EtatVide(
            titre: 'Aucune ville',
            texte:
                'Ajoutez une première ville pour que les conducteurs puissent '
                'publier un trajet.',
          )
        else if (found.isEmpty)
          const EtatVide(
            titre: 'Aucune ville trouvée',
            texte: 'Essayez un autre nom de ville ou de lieu.',
          )
        else
          Grille(
            min: 270,
            max: 3,
            gap: 26,
            egales: true,
            children: [
              for (final (i, city) in found.take(_shown).indexed)
                _Carte(city, seed: i),
            ],
          ),
        if (found.length > _shown)
          Center(
            child: PaperButton(
              label: 'Afficher la suite',
              icon: Icons.expand_more_rounded,
              tone: PaperTone.paper,
              onPressed: () => setState(() => _shown += _page),
            ),
          ),
      ];
    },
  );
}

/// Les trajets à venir ou en route qui partent de cette ville ou y arrivent.
int _trajetsAVenir(Ville ville) => EspaceAdmin.instance.trajets
    .where(
      (trip) =>
          trip.actif &&
          (trip.enRoute || !trip.heurePassee) &&
          (sansAccents(trip.villeDepart) == ville.cle ||
              sansAccents(trip.villeArrivee) == ville.cle),
    )
    .length;

String _aVenir(int count) => count == 0
    ? 'aucun trajet à venir'
    : pluriel(count, 'trajet à venir', plusieurs: 'trajets à venir');

/// Une ville sur sa feuille. La feuille entière l'ouvre.
class _Carte extends StatelessWidget {
  const _Carte(this.ville, {required this.seed});

  final Ville ville;
  final int seed;

  @override
  Widget build(BuildContext context) {
    const visible = 4;
    final places = ville.lieux;
    final left = places.length - visible;
    return PaperSheet(
      seed: seed + 3,
      padding: EdgeInsets.zero,
      semanticLabel: 'Modifier ${ville.nom}',
      onTap: () => _ouvrir(context, ville),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
            child: VillePapier(ville.nom),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 16, 22, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ville.nom, style: TripsType.display(27, height: 1.05)),
                const SizedBox(height: 5),
                Text(
                  '${places.isEmpty ? 'Aucun lieu' : pluriel(places.length, 'lieu', plusieurs: 'lieux')}, '
                  '${_aVenir(_trajetsAVenir(ville))}',
                  style: const TextStyle(
                    color: TripsColors.muted,
                    fontSize: 14.5,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final place in places.take(visible)) PaperTag(place),
                    if (left > 0)
                      PaperTag(
                        left == 1 ? '1 autre' : '$left autres',
                        tone: TagTone.paper,
                        hole: false,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// La ville en papier découpé, dressée sur un fond sauge. Une ville que
/// l'atelier n'a pas dessinée montre quelques toits.
class VillePapier extends StatelessWidget {
  const VillePapier(this.nom, {super.key, this.hauteur = 150});

  final String nom;
  final double hauteur;

  static const _dessinees = [
    'Abidjan',
    'Yamoussoukro',
    'Bouaké',
    'Korhogo',
    'San-Pédro',
    'Grand-Bassam',
    'Man',
    'Daloa',
  ];

  /// Le dessin de la ville, même si son nom est écrit sans accents.
  static PaperCity? _dessin(String nom) {
    final key = sansAccents(nom);
    for (final name in _dessinees) {
      if (sansAccents(name) == key) return PaperCity.of(name);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final city = _dessin(nom);
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox(
          height: hauteur,
          child: CustomPaint(
            painter: PaperPainter((canvas, size) {
              final ground = size.height - 16;
              canvas
                ..save()
                ..clipRRect(
                  RRect.fromRectAndRadius(
                    Offset.zero & size,
                    const Radius.circular(TripsRadii.sm),
                  ),
                )
                ..drawRect(
                  Offset.zero & size,
                  Paint()..color = TripsColors.sageMist,
                )
                ..drawRect(
                  Rect.fromLTRB(0, ground, size.width, size.height),
                  Paint()..color = TripsColors.sage,
                )
                ..translate(size.width / 2, ground);
              final width = city?.width ?? 420;
              final height = city?.height ?? 170;
              canvas.scale(
                math.min((size.width - 12) / width, (ground - 10) / height),
              );
              final pen = PaperPen(canvas);
              if (city == null) {
                _toits(
                  pen,
                  sansAccents(nom).codeUnits.fold(7, (a, b) => a + b),
                );
              } else {
                for (final layer in city.layers) {
                  layer(pen);
                }
              }
              canvas.restore();
            }, signature: nom),
          ),
        ),
      ),
    );
  }

  /// Une rue de maisons, différente d'une ville à l'autre.
  static void _toits(PaperPen pen, int seed) {
    final random = math.Random(seed);
    void row(
      double from,
      double to,
      double base,
      List<Color> walls,
      Color roof,
    ) {
      var x = from;
      var i = random.nextInt(walls.length);
      while (x < to) {
        final width = 48.0 + random.nextInt(26);
        final height = base + random.nextInt(34);
        pen
          ..rect(
            Rect.fromLTRB(x, -height, x + width, 2),
            walls[i++ % walls.length],
            seed: i,
          )
          ..poly(
            [
              Offset(x - 7, -height + 2),
              Offset(x + width / 2, -height - 22),
              Offset(x + width + 7, -height + 2),
            ],
            roof,
            seed: i,
          );
        final windows = Paint()..color = TripsColors.moss;
        for (final dx in const [.28, .62]) {
          pen.canvas.drawRect(
            Rect.fromLTWH(x + width * dx - 4, -height + 14, 9, 13),
            windows,
          );
        }
        x += width + 5;
      }
    }

    row(-170, 120, 78, const [
      TripsColors.sageLight,
      TripsColors.sageMid,
    ], TripsColors.moss);
    row(-140, 100, 34, const [
      TripsColors.card,
      TripsColors.kraftSoft,
      TripsColors.kraft,
    ], TripsColors.tomato);
  }
}

// -----------------------------------------------------------------------------
// Feuille d'une ville
// -----------------------------------------------------------------------------

/// Ouvre la feuille d'une ville, ou une feuille vierge pour en ajouter une.
Future<void> _ouvrir(BuildContext context, Ville? ville) =>
    montrerFeuille<void>(
      context,
      label: 'la ville',
      largeur: 600,
      builder: (_) => _Feuille(ville, page: context),
    );

class _Feuille extends StatefulWidget {
  const _Feuille(this.ville, {required this.page});

  /// `null` pour une nouvelle ville.
  final Ville? ville;
  final BuildContext page;

  @override
  State<_Feuille> createState() => _FeuilleState();
}

class _FeuilleState extends State<_Feuille> {
  late final _name = TextEditingController(text: widget.ville?.nom);
  late final _places = [
    for (final place in widget.ville?.lieux ?? const <String>[])
      TextEditingController(text: place),
  ];
  final _new = TextEditingController();
  final _newFocus = FocusNode();
  String? _nameError;
  String? _placeError;
  bool _busy = false;

  @override
  void dispose() {
    for (final controller in [_name, _new, ..._places]) {
      controller.dispose();
    }
    _newFocus.dispose();
    super.dispose();
  }

  /// Les lieux écrits, avec celui qui attend encore dans le champ d'ajout.
  List<String> get _written => [
    for (final controller in [..._places, _new])
      if (controller.text.trim() case final text when text.isNotEmpty) text,
  ];

  bool get _changed {
    final before = widget.ville?.lieux ?? const <String>[];
    final after = _written;
    return _name.text.trim() != (widget.ville?.nom ?? '') ||
        before.length != after.length ||
        [for (var i = 0; i < before.length; i++) before[i] != after[i]]
            .contains(true);
  }

  static String? _twice(List<String> places) {
    final seen = <String>{};
    for (final place in places) {
      if (!seen.add(sansAccents(place))) return place;
    }
    return null;
  }

  void _add() {
    final text = _new.text.trim();
    if (text.isEmpty) return;
    final twice = _twice(_written);
    setState(() {
      _placeError = twice == null ? null : '« $twice » est déjà dans la liste.';
      if (twice != null) return;
      _places.add(TextEditingController(text: text));
      _new.clear();
    });
    _newFocus.requestFocus();
  }

  void _remove(TextEditingController controller) {
    setState(() {
      _places.remove(controller);
      _placeError = null;
    });
    // Le champ l'utilise encore jusqu'à la fin de cette image.
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.dispose());
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final places = _written;
    final key = sansAccents(name);
    final double = EspaceAdmin.instance.villes
        .where((city) => city.id != widget.ville?.id && city.cle == key)
        .firstOrNull;
    final twice = _twice(places);
    setState(() {
      _nameError = name.isEmpty
          ? 'Veuillez saisir le nom de la ville.'
          : double != null
          ? '${double.nom} est déjà dans la liste.'
          : null;
      _placeError = places.isEmpty
          ? 'Veuillez renseigner au moins un lieu.'
          : twice != null
          ? '« $twice » est écrit deux fois.'
          : null;
    });
    if (_nameError != null || _placeError != null) return;
    setState(() => _busy = true);
    final db = Base.firestore;
    final cities = db.collection('villes');
    final fields = {'nom_ville': name, 'lieux_ville': places};
    final id = widget.ville?.id;
    final before = widget.ville?.nom ?? '';
    final bareme = EspaceAdmin.instance.bareme;
    // Les distances et les prix maximum suivent le nouveau nom.
    final renamed =
        id != null && before != name && (bareme?.connait(before) ?? false);
    final session = TripsSession.instance;
    final done = await executer(
      widget.page,
      () async {
        if (id == null) {
          await cities.add(fields);
        } else if (!renamed) {
          await cities.doc(id).update(fields);
        } else {
          final moved = bareme!.copie()..renommer(before, name);
          await (db.batch()
                ..update(cities.doc(id), fields)
                ..set(
                  db.doc(cheminBareme),
                  moved.versDocument(
                    auteur: session.email.isEmpty ? session.uid : session.email,
                  ),
                ))
              .commit();
        }
      },
      succes: id == null
          ? '$name est ajoutée. Saisissez ses distances dans « Prix maximum » '
                'pour qu’on puisse y publier des trajets.'
          : '$name est à jour.',
    );
    if (!mounted) return;
    if (done) {
      Navigator.of(context).pop();
    } else {
      setState(() => _busy = false);
    }
  }

  Future<void> _delete(Ville city) async {
    final count = _trajetsAVenir(city);
    final sure = await confirmer(
      context,
      titre: 'Supprimer ${city.nom} ?',
      texte:
          '${count == 0 ? 'Aucun trajet à venir ne passe par cette ville.' : '${pluriel(count, 'trajet à venir utilise', plusieurs: 'trajets à venir utilisent')} cette ville. ${count > 1 ? 'Ils restent' : 'Il reste'} en ligne.'} '
          'Elle ne sera plus proposée${switch (city.lieux.length) {
            0 => '',
            1 => ', ni son lieu',
            final places => ', ni ses $places lieux',
          }}.',
      action: 'Supprimer la ville',
      danger: true,
    );
    if (!sure || !mounted || !widget.page.mounted) return;
    setState(() => _busy = true);
    final done = await executer(
      widget.page,
      () => Base.firestore.collection('villes').doc(city.id).delete(),
      succes: '${city.nom} est supprimée.',
    );
    if (!mounted) return;
    if (done) {
      Navigator.of(context).pop();
    } else {
      setState(() => _busy = false);
    }
  }

  Future<void> _leave() async {
    if (_busy) return;
    final sure = await confirmer(
      context,
      titre: 'Quitter sans enregistrer ?',
      texte: 'Vos changements sur cette ville seront perdus.',
      action: 'Quitter',
      danger: true,
    );
    if (sure && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final city = widget.ville;
    return ListenableBuilder(
      listenable: Listenable.merge([_name, _new, ..._places]),
      builder: (context, _) {
        final changed = _changed;
        final renamed =
            city != null &&
            _name.text.trim().isNotEmpty &&
            _name.text.trim() != city.nom;
        return PopScope(
          canPop: !changed && !_busy,
          onPopInvokedWithResult: (left, _) {
            if (!left) _leave();
          },
          child: CorpsFeuille(
            titre: city?.nom ?? 'Ajouter une ville',
            texte: city == null
                ? 'Les conducteurs pourront la choisir dès qu’elle sera '
                      'enregistrée.'
                : null,
            fermable: false,
            actions: [
              if (city != null)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: TripsColors.danger,
                  ),
                  onPressed: _busy ? null : () => _delete(city),
                  icon: const Icon(Icons.delete_outline_rounded, size: 20),
                  label: const Text('Supprimer la ville'),
                ),
              TextButton(
                onPressed: () => Navigator.of(context).maybePop(),
                child: const Text('Retour'),
              ),
              PaperButton(
                label: city == null ? 'Ajouter la ville' : 'Enregistrer',
                tone: PaperTone.forest,
                loading: _busy,
                onPressed: _busy || !changed ? null : _save,
              ),
            ],
            children: [
              VillePapier(_name.text.trim(), hauteur: 170),
              const SizedBox(height: 22),
              TextField(
                controller: _name,
                autofocus: city == null,
                textCapitalization: TextCapitalization.words,
                onChanged: (_) {
                  if (_nameError != null) setState(() => _nameError = null);
                },
                decoration: InputDecoration(
                  labelText: 'Nom de la ville',
                  errorText: _nameError,
                  helperMaxLines: 3,
                  helperText: renamed
                      ? 'Les trajets déjà publiés gardent l’ancien nom.'
                      : null,
                ),
              ),
              const SizedBox(height: 26),
              Text('Lieux de rendez-vous', style: TripsType.display(22)),
              const SizedBox(height: 12),
              for (final (i, place) in _places.indexed)
                Padding(
                  key: ObjectKey(place),
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: place,
                          decoration: InputDecoration(
                            labelText: 'Lieu ${i + 1}',
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: 'Retirer ${place.text.trim()}',
                        onPressed: _busy ? null : () => _remove(place),
                        icon: const Icon(Icons.close_rounded, size: 21),
                      ),
                    ],
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _new,
                      focusNode: _newFocus,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _add(),
                      onChanged: (_) {
                        if (_placeError != null) {
                          setState(() => _placeError = null);
                        }
                      },
                      decoration: const InputDecoration(
                        labelText: 'Ajouter un lieu',
                        hintText: 'Gare routière',
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: 'Ajouter ce lieu',
                    onPressed: _busy || _new.text.trim().isEmpty ? null : _add,
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
              if (_placeError case final error?) ...[
                const SizedBox(height: 8),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    insecable(error),
                    style: const TextStyle(
                      color: TripsColors.danger,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
