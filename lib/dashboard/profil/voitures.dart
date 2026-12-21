import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show FieldValue;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/base.dart';
import 'package:trips/controller/espace_membre.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/dashboard/profil/etats.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/trips_motion.dart';

// -----------------------------------------------------------------------------
// Couleurs
// -----------------------------------------------------------------------------

/// Les papiers disponibles, du plus courant au moins courant.
const teintesVoiture = [
  ('Blanc', Color(0xFFF4F1E8)),
  ('Gris', Color(0xFF8E9389)),
  ('Noir', Color(0xFF33372E)),
  ('Argent', Color(0xFFC3C7C0)),
  ('Rouge', TripsColors.tomato),
  ('Bordeaux', Color(0xFF84291D)),
  ('Bleu', Color(0xFF3D6A8C)),
  ('Vert', TripsColors.moss),
  ('Jaune', Color(0xFFDBA936)),
  ('Orange', Color(0xFFDC7B2C)),
  ('Marron', Color(0xFF735034)),
  ('Beige', TripsColors.kraft),
];

/// La teinte d'une couleur écrite à la main : « gris métallisé », « Bleue ».
/// Un papier kraft quand on ne la connaît pas.
Color papierDe(String couleur) {
  final text = couleur.toLowerCase();
  if (text.contains('blanche')) return teintesVoiture.first.$2;
  for (final (name, color) in teintesVoiture) {
    if (text.contains(name.toLowerCase())) return color;
  }
  return TripsColors.kraft;
}

/// Une voiture de papier sur son bout de route. La carrosserie change de
/// teinte en douceur, et la voiture avance quand on la regarde.
class VoiturePapier extends StatelessWidget {
  const VoiturePapier({
    super.key,
    required this.couleur,
    this.hauteur = 150,
    this.avance = 0,
    this.places = 0,
  });

  final Color couleur;
  final double hauteur;

  /// Décalage vers la droite, en pixels.
  final double avance;
  final int places;

  @override
  Widget build(BuildContext context) {
    final quick = reduceMotion(context);
    return ExcludeSemantics(
      child: SizedBox(
        height: hauteur,
        width: double.infinity,
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: couleur),
          duration: quick ? Duration.zero : const Duration(milliseconds: 420),
          builder: (context, color, _) => TweenAnimationBuilder<double>(
            tween: Tween(end: avance),
            duration: quick ? Duration.zero : const Duration(milliseconds: 700),
            curve: Curves.easeInOutCubic,
            builder: (context, x, _) => CustomPaint(
              painter: PaperPainter(
                (canvas, size) => _draw(canvas, size, color ?? couleur, x),
                signature: (color, x, places, hauteur),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _draw(Canvas canvas, Size size, Color body, double x) {
    final pen = PaperPen(canvas);
    final ground = size.height - 22;
    final s = (ground + 2) / 152;
    pen
      ..at(
        Offset(size.width * .08, ground),
        () => paintTree(canvas),
        s: s * .62,
      )
      ..at(
        Offset(size.width * .94, ground),
        () => paintTree(canvas),
        s: s * .48,
      )
      ..rect(
        Rect.fromLTWH(0, ground - 2, size.width, 24),
        TripsColors.forest,
        seed: 6,
      );
    final line = Paint()
      ..color = TripsColors.paper
      ..strokeWidth = 2.4;
    for (var dash = 10.0; dash < size.width - 14; dash += 32) {
      canvas.drawLine(
        Offset(dash, ground + 12),
        Offset(dash + 17, ground + 12),
        line,
      );
    }
    pen.at(
      Offset(size.width / 2 - 8 + x, ground + 4),
      () => paintCar(
        canvas,
        roll: x / s,
        body: body,
        passengers: places.clamp(0, 3),
        luggage: false,
      ),
      s: s * 1.14,
    );
  }
}

// -----------------------------------------------------------------------------
// La section
// -----------------------------------------------------------------------------

class MesVoitures extends StatelessWidget {
  const MesVoitures(this.espace, {super.key});

  final EspaceMembre espace;

  @override
  Widget build(BuildContext context) {
    final cars = espace.vehicules;
    final ready = espace.charge(Flux.vehicules);
    final error = espace.erreur(Flux.vehicules);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TitreBloc(
          'Vos voitures',
          texte: 'Elles vous sont proposées quand vous publiez un trajet.',
          action: cars.isEmpty
              ? null
              : PaperButton(
                  label: 'Ajouter une voiture',
                  icon: Icons.add_rounded,
                  tone: PaperTone.paper,
                  onPressed: () => modifierVoiture(context),
                ),
        ),
        const SizedBox(height: 20),
        if (error != null && !ready)
          EtatErreur('Vos voitures n’ont pas pu être lues : ${raisonDe(error)}')
        else if (!ready)
          const Chargement(nombre: 1, hauteur: 240, label: 'Vos voitures')
        else if (cars.isEmpty)
          _Garage(onAdd: () => modifierVoiture(context))
        else
          Grille(
            min: 320,
            max: 3,
            children: [
              for (final (index, car) in cars.indexed)
                RevealOnScroll(
                  delay: FadeSlideIn.stagger(index, stepMs: 110),
                  child: _CarteVoiture(car),
                ),
            ],
          ),
      ],
    );
  }
}

/// Aucune voiture : la place est marquée au sol.
class _Garage extends StatelessWidget {
  const _Garage({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: PaperPainter((canvas, size) {
      paintCutLine(canvas, [
        const Offset(0, 0),
        Offset(size.width, 0),
        Offset(size.width, size.height),
        Offset(0, size.height),
        const Offset(0, 0),
      ], opacity: .5);
    }, signature: 'place'),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 30),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 30,
        runSpacing: 22,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Aucune voiture pour l’instant',
                  style: TripsType.display(24, height: 1.1),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Si vous conduisez, ajoutez la vôtre : les passagers la '
                  'reconnaîtront au point de rendez-vous.',
                  style: TextStyle(
                    color: TripsColors.ink,
                    fontSize: 16.5,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          PaperButton(
            label: 'Ajouter une voiture',
            icon: Icons.add_rounded,
            tone: PaperTone.paper,
            onPressed: onAdd,
          ),
        ],
      ),
    ),
  );
}

class _CarteVoiture extends StatefulWidget {
  const _CarteVoiture(this.car);

  final Vehicule car;

  @override
  State<_CarteVoiture> createState() => _CarteVoitureState();
}

class _CarteVoitureState extends State<_CarteVoiture> {
  bool _seen = false;

  @override
  Widget build(BuildContext context) {
    final car = widget.car;
    return MouseRegion(
      onEnter: (_) => setState(() => _seen = true),
      onExit: (_) => setState(() => _seen = false),
      child: Stack(
        children: [
          // La voiture dépasse de la feuille.
          Padding(
            padding: const EdgeInsets.only(top: 46),
            child: PaperSheet(
              seed: car.id.hashCode % 40,
              padding: const EdgeInsets.fromLTRB(22, 130, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                car.nom,
                                style: TripsType.display(25, height: 1.08),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                [
                                  if (car.type case final type?) type.nom,
                                  if (car.couleur.isNotEmpty)
                                    majuscule(car.couleur),
                                  pluriel(car.places, 'place'),
                                ].join(', '),
                                style: const TextStyle(
                                  color: TripsColors.inkSoft,
                                  fontSize: 16,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (car.immatriculation.isNotEmpty) ...[
                          const SizedBox(width: 12),
                          Plaque(car.immatriculation),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: PaperTag(
                      car.controle == EtatVoiture.attente
                          ? 'En cours de vérification'
                          : car.controle.label,
                      tone: switch (car.controle) {
                        EtatVoiture.attente => TagTone.kraft,
                        EtatVoiture.verifiee => TagTone.sage,
                        EtatVoiture.refusee => TagTone.tomato,
                      },
                      icon: car.verifiee ? Icons.verified_rounded : null,
                    ),
                  ),
                  if (car.controle == EtatVoiture.refusee) ...[
                    const SizedBox(height: 8),
                    Text(
                      texteOu(
                        car.motifRefus,
                        'Corrigez la voiture : elle sera de nouveau vérifiée.',
                      ),
                      style: const TextStyle(
                        color: TripsColors.danger,
                        fontSize: 14.5,
                        height: 1.4,
                      ),
                    ),
                  ],
                  if (car.type == null) ...[
                    const SizedBox(height: 8),
                    const Text(
                      'Précisez le type de cette voiture.',
                      style: TextStyle(color: TripsColors.muted, fontSize: 14),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton.icon(
                        onPressed: () => modifierVoiture(context, car: car),
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('Modifier'),
                      ),
                      IconButton(
                        tooltip: 'Supprimer ${car.nom}',
                        onPressed: () => unawaited(_supprimer(context, car)),
                        color: TripsColors.danger,
                        icon: const Icon(Icons.delete_outline_rounded),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            top: 0,
            child: IgnorePointer(
              child: VoiturePapier(
                couleur: papierDe(car.couleur),
                hauteur: 158,
                avance: _seen ? 26 : 0,
                places: _seen ? car.places : 1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// La plaque, vissée aux deux bouts.
class Plaque extends StatelessWidget {
  const Plaque(this.numero, {super.key});

  final String numero;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Plaque $numero',
    excludeSemantics: true,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: TripsColors.paper,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: TripsColors.ink, width: 1.6),
        boxShadow: TripsShadows.soft,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        child: Text(
          numero,
          style: TripsType.data(15.5, color: TripsColors.ink),
        ),
      ),
    ),
  );
}

// -----------------------------------------------------------------------------
// Actions
// -----------------------------------------------------------------------------

Future<void> _supprimer(BuildContext context, Vehicule car) async {
  final sure = await confirmer(
    context,
    titre: 'Supprimer ${car.nom} ?',
    texte:
        'Elle ne vous sera plus proposée. Les trajets déjà publiés avec elle '
        'ne changent pas.',
    action: 'Supprimer la voiture',
    danger: true,
  );
  if (!sure) return;
  try {
    await Base.firestore.collection('voitures').doc(car.id).delete();
    if (context.mounted) annoncer(context, '${car.nom} est supprimée.');
  } catch (error) {
    if (!context.mounted) return;
    annoncer(
      context,
      'Suppression impossible : ${raisonDe(error)}',
      erreur: true,
    );
  }
}

/// Ouvre la feuille d'une voiture : ajout sans [car], modification sinon.
Future<void> modifierVoiture(BuildContext context, {Vehicule? car}) async {
  final saved = await montrerFeuille<bool>(
    context,
    label: 'la voiture',
    largeur: 560,
    builder: (_) => _FeuilleVoiture(car),
  );
  if (saved != true || !context.mounted) return;
  annoncer(context, car == null ? 'Voiture ajoutée.' : 'Voiture mise à jour.');
}

class _FeuilleVoiture extends StatefulWidget {
  const _FeuilleVoiture(this.car);

  final Vehicule? car;

  @override
  State<_FeuilleVoiture> createState() => _FeuilleVoitureState();
}

class _FeuilleVoitureState extends State<_FeuilleVoiture> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: widget.car == null ? '' : widget.car!.nom,
  );
  late final _color = TextEditingController(text: widget.car?.couleur ?? '');
  late final _plate = TextEditingController(
    text: widget.car?.immatriculation ?? '',
  );

  /// Le type fixe le nombre de places : le conducteur ne le choisit pas.
  late TypeVoiture? _type = widget.car?.type;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _color.dispose();
    _plate.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final type = _type;
    if (type == null) {
      setState(() => _error = 'Choisissez le type de la voiture.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final data = <String, dynamic>{
      'id_utilisateur': EspaceMembre.instance.uid,
      'nom': _name.text.trim(),
      'couleur': _color.text.trim(),
      'immatriculation': _plate.text.trim().toUpperCase(),
      // [nom_type, nbre_place]
      'type': type.valeur,
      'places': type.places,
      // Toute modification repasse par le contrôle de l'équipe.
      'statut_verification': 'en_attente',
    };
    try {
      final cars = Base.firestore.collection('voitures');
      final id = widget.car?.id;
      id == null
          ? await cars.add({...data, 'createdAt': FieldValue.serverTimestamp()})
          : await cars.doc(id).update(data);
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Enregistrement impossible : ${raisonDe(error)}';
      });
    }
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: CorpsFeuille(
      titre: widget.car == null ? 'Ajouter une voiture' : 'Modifier la voiture',
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        PaperButton(
          label: widget.car == null ? 'Ajouter la voiture' : 'Enregistrer',
          loading: _saving,
          onPressed: _save,
        ),
      ],
      children: [
        VoiturePapier(
          couleur: papierDe(_color.text),
          hauteur: 138,
          places: _type?.places ?? 1,
        ),
        const SizedBox(height: 24),
        TextFormField(
          controller: _name,
          enabled: !_saving,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(labelText: 'Marque et modèle'),
          validator: (value) => (value ?? '').trim().isEmpty
              ? 'Indiquez la marque et le modèle.'
              : null,
        ),
        const SizedBox(height: 18),
        TextFormField(
          controller: _plate,
          enabled: !_saving,
          textCapitalization: TextCapitalization.characters,
          inputFormatters: [LengthLimitingTextInputFormatter(16)],
          decoration: const InputDecoration(labelText: 'Immatriculation'),
          validator: (value) => (value ?? '').trim().isEmpty
              ? 'Indiquez la plaque de la voiture.'
              : null,
        ),
        const SizedBox(height: 18),
        TextFormField(
          controller: _color,
          enabled: !_saving,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(labelText: 'Couleur'),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (name, color) in teintesVoiture)
              _Echantillon(
                name: name,
                color: color,
                selected:
                    _color.text.trim().toLowerCase() == name.toLowerCase(),
                onTap: _saving
                    ? null
                    : () => setState(() => _color.text = name),
              ),
          ],
        ),
        const SizedBox(height: 22),
        const Text(
          'Type de voiture',
          style: TextStyle(
            color: TripsColors.ink,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Le nombre de places passagers dépend du type : il est fixé par '
          'YaPlace.',
          style: TextStyle(color: TripsColors.muted, fontSize: 14.5),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final type in TypeVoiture.tous)
              PaperChoice(
                label: '${type.nom} · ${pluriel(type.places, 'place')}',
                selected: _type == type,
                onTap: _saving
                    ? null
                    : () => setState(() {
                        _type = type;
                        _error = null;
                      }),
              ),
          ],
        ),
        if (widget.car != null) ...[
          const SizedBox(height: 14),
          const Text(
            'Une voiture modifiée repasse par le contrôle de l’équipe.',
            style: TextStyle(color: TripsColors.muted, fontSize: 14),
          ),
        ],
        if (_error case final error?) ...[
          const SizedBox(height: 20),
          NoteScotchee(texte: error, ton: NoteTon.alerte, ruban: false),
        ],
      ],
    ),
  );
}

/// Un échantillon de papier à choisir.
class _Echantillon extends StatelessWidget {
  const _Echantillon({
    required this.name,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final Color color;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: name,
    child: Semantics(
      button: true,
      selected: selected,
      label: name,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: SizedBox(
          width: 44,
          height: 44,
          child: CustomPaint(
            painter: PaperPainter((canvas, size) {
              PaperPen(canvas).rect(
                (Offset.zero & size).deflate(selected ? 3 : 6),
                color,
                radius: 5,
                lift: selected ? 4 : 2,
                seed: name.length,
              );
            }, signature: (color, selected)),
            child: selected
                ? Icon(
                    Icons.check_rounded,
                    color: color.computeLuminance() > .45
                        ? TripsColors.ink
                        : TripsColors.card,
                  )
                : null,
          ),
        ),
      ),
    ),
  );
}
