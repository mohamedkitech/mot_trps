import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/papier/champs.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';

/// Les personnes d'une réservation, une par place : prénom et catégorie.
class SaisieVoyageurs extends StatelessWidget {
  const SaisieVoyageurs({
    super.key,
    required this.prenoms,
    required this.categories,
    required this.onCategorie,
    this.actif = true,
  });

  /// Une entrée par place.
  final List<TextEditingController> prenoms;
  final List<CategorieVoyageur> categories;
  final void Function(int rang, CategorieVoyageur value) onCategorie;
  final bool actif;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final narrow = constraints.maxWidth < 430;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, controller) in prenoms.indexed) ...[
            if (i > 0) SizedBox(height: narrow ? 20 : 12),
            _ligne(i, controller, narrow: narrow),
          ],
        ],
      );
    },
  );

  Widget _ligne(
    int i,
    TextEditingController controller, {
    required bool narrow,
  }) {
    final name = TextFormField(
      key: ValueKey('prenom $i'),
      controller: controller,
      enabled: actif,
      textCapitalization: TextCapitalization.words,
      textInputAction: TextInputAction.next,
      inputFormatters: [LengthLimitingTextInputFormatter(40)],
      decoration: InputDecoration(labelText: 'Prénom, place ${i + 1}'),
      validator: (value) =>
          (value ?? '').trim().length < 2 ? 'Écrivez le prénom.' : null,
    );
    final kind = PaperSelect<CategorieVoyageur>(
      key: ValueKey('categorie $i'),
      label: 'Qui est-ce ?',
      value: categories[i],
      items: [
        for (final item in CategorieVoyageur.values) (item, item.precision),
      ],
      onChanged: (value) {
        if (actif) onCategorie(i, value);
      },
    );
    return narrow
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [name, const SizedBox(height: 10), kind],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: name),
              const SizedBox(width: 12),
              Expanded(child: kind),
            ],
          );
  }
}

/// Le groupe en étiquettes : « Awa », « Fatou, enfant ».
class ListeVoyageurs extends StatelessWidget {
  const ListeVoyageurs(this.resa, {super.key});

  final Resa resa;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final (i, item) in resa.voyageurs.indexed)
        PaperTag(
          item.categorie == CategorieVoyageur.adulte
              ? item.nom(i)
              : '${item.nom(i)}, ${item.categorie.label.toLowerCase()}',
          tone: item.categorie == CategorieVoyageur.adulte
              ? TagTone.paper
              : TagTone.kraft,
          hole: false,
        ),
    ],
  );
}

/// L'étiquette « À bord ».
class EtiquetteABord extends StatelessWidget {
  const EtiquetteABord(this.resa, {super.key});

  final Resa resa;

  @override
  Widget build(BuildContext context) => PaperTag(
    resa.labelABord,
    tone: resa.nombreABord < resa.places ? TagTone.kraft : TagTone.solidSage,
    icon: Icons.airline_seat_recline_normal_rounded,
    hole: false,
  );
}

/// Style commun aux petites explications.
const styleAide = TextStyle(
  color: TripsColors.muted,
  fontSize: 14.5,
  height: 1.45,
);
