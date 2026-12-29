import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/espace_membre.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/theme/trips_theme.dart';

/// Fait choisir une ville sur une feuille. Renvoie son nom, une chaîne vide
/// pour [toutes], ou `null` si la feuille est fermée sans choix.
Future<String?> choisirVille(
  BuildContext context, {
  required String titre,

  /// Relue quand la liste des villes arrive : la feuille peut être ouverte
  /// avant elle.
  required List<String> Function() villes,
  required String choisie,

  /// Le libellé du choix « toutes les villes », s'il est permis.
  String? toutes,

  /// Nombre de trajets au départ de chaque ville, par nom sans accents.
  Map<String, int> departs = const {},
}) => montrerFeuille<String>(
  context,
  label: 'le choix de la ville',
  largeur: 460,
  builder: (_) => _ChoixVille(
    titre: titre,
    toutes: toutes,
    villes: villes,
    departs: departs,
    choisie: choisie,
  ),
);

/// Toutes les villes sur une feuille, avec une ligne pour écrire la sienne.
class _ChoixVille extends StatefulWidget {
  const _ChoixVille({
    required this.titre,
    required this.toutes,
    required this.villes,
    required this.departs,
    required this.choisie,
  });

  final String titre;
  final String? toutes;
  final List<String> Function() villes;
  final Map<String, int> departs;
  final String choisie;

  @override
  State<_ChoixVille> createState() => _ChoixVilleState();
}

class _ChoixVilleState extends State<_ChoixVille> {
  String _text = '';

  List<String> get _found {
    final wanted = sansAccents(_text);
    return [
      for (final city in widget.villes())
        if (sansAccents(city).contains(wanted)) city,
    ];
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: EspaceMembre.instance,
    builder: (context, _) => _sheet(context),
  );

  Widget _sheet(BuildContext context) {
    final found = _found;
    final height = MediaQuery.sizeOf(context).height;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return CorpsFeuille(
      titre: widget.titre,
      children: [
        TextField(
          autofocus: MediaQuery.sizeOf(context).width > 700,
          decoration: const InputDecoration(
            labelText: 'Nom de la ville',
            prefixIcon: Icon(Icons.search_rounded, size: 21),
          ),
          textInputAction: TextInputAction.search,
          onChanged: (text) => setState(() => _text = text),
          onSubmitted: (_) {
            if (_text.trim().isNotEmpty && found.isNotEmpty) {
              Navigator.of(context).pop(found.first);
            }
          },
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: (height - keyboard - 360).clamp(150.0, 400.0),
          child: Material(
            type: MaterialType.transparency,
            child: ListView(
              children: [
                if (widget.toutes case final all? when _text.trim().isEmpty)
                  _Ligne(
                    texte: all,
                    choisie: widget.choisie.isEmpty,
                    valeur: '',
                  ),
                for (final city in found)
                  _Ligne(
                    texte: city,
                    valeur: city,
                    choisie: sansAccents(city) == sansAccents(widget.choisie),
                    detail: switch (widget.departs[sansAccents(city)]) {
                      final count? => pluriel(count, 'départ'),
                      null => null,
                    },
                  ),
                if (found.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 22),
                    child: Text(
                      insecable('Aucune ville ne correspond à « $_text ».'),
                      style: const TextStyle(
                        color: TripsColors.inkSoft,
                        fontSize: 16,
                        height: 1.45,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Ligne extends StatelessWidget {
  const _Ligne({
    required this.texte,
    required this.valeur,
    required this.choisie,
    this.detail,
  });

  final String texte;
  final String valeur;
  final bool choisie;
  final String? detail;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: choisie,
    button: true,
    child: InkWell(
      borderRadius: BorderRadius.circular(5),
      hoverColor: TripsColors.greenTint,
      onTap: () => Navigator.of(context).pop(valeur),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Text(
                texte,
                style: TextStyle(
                  color: TripsColors.ink,
                  fontSize: 17,
                  height: 1.3,
                  fontWeight: choisie ? FontWeight.w800 : FontWeight.w500,
                ),
              ),
            ),
            if (detail case final detail?)
              Text(
                detail,
                style: const TextStyle(
                  color: TripsColors.muted,
                  fontSize: 14.5,
                ),
              ),
            if (choisie) ...[
              const SizedBox(width: 10),
              const Icon(
                Icons.check_rounded,
                size: 20,
                color: TripsColors.tomatoDark,
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
