import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/espace_membre.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/recherche_en_attente.dart';
import 'package:trips/controller/villes_connues.dart';
import 'package:trips/dashboard/app_drawer.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/choix_ville.dart';
import 'package:trips/widgets/navigation.dart';

/// Toutes les villes desservies : la liste tenue par l'administration dès
/// qu'elle est lue, celle de l'appli en attendant.
List<String> villesProposees() {
  final cities = EspaceMembre.instance.villes;
  return cities.isEmpty ? villesConnues : [for (final city in cities) city.nom];
}

/// Lance la recherche. Les résultats s'affichent avec ou sans compte.
void lancerRecherche(BuildContext context, RechercheEnAttente recherche) {
  RechercheEnAttente.garder(recherche);
  allerA(context, rechercherRoute);
}

/// Le billet de recherche. Sa souche rouge lance la recherche.
class BilletRecherche extends StatefulWidget {
  const BilletRecherche({super.key, required this.stacked, this.depart});

  /// Champs empilés, pour les petits écrans.
  final bool stacked;

  /// Ville de départ proposée, si elle est desservie.
  final String? depart;

  @override
  State<BilletRecherche> createState() => _BilletRechercheState();
}

class _BilletRechercheState extends State<BilletRecherche> {
  late String _from = villesProposees().contains(widget.depart)
      ? widget.depart!
      : 'Abidjan';
  late String _to = _from == 'Bouaké' ? 'Abidjan' : 'Bouaké';
  DateTime? _date;
  int _seats = 1;

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? today,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
      helpText: 'Date du départ',
      cancelText: 'Annuler',
      confirmText: 'Choisir',
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  void _search() => lancerRecherche(
    context,
    RechercheEnAttente(
      depart: _from,
      arrivee: _to,
      date: _date,
      places: _seats,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final from = _CityField(
      label: 'Départ',
      titre: 'D’où partez-vous ?',
      value: _from,
      onChanged: (city) => setState(() {
        if (city == _to) _to = _from;
        _from = city;
      }),
    );
    final to = _CityField(
      label: 'Arrivée',
      titre: 'Où allez-vous ?',
      value: _to,
      onChanged: (city) => setState(() {
        if (city == _from) _from = _to;
        _to = city;
      }),
    );
    final swap = IconButton(
      tooltip: 'Inverser le départ et l’arrivée',
      onPressed: () => setState(() {
        final from = _from;
        _from = _to;
        _to = from;
      }),
      icon: const Icon(Icons.swap_horiz_rounded),
    );
    final date = _Field(
      label: 'Date',
      value: _date == null ? 'Peu importe' : dateCourte(_date!),
      onTap: _pickDate,
    );
    final seats = _SeatsField(
      value: _seats,
      onChanged: (value) => setState(() => _seats = value),
    );
    if (widget.stacked) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
            decoration: _ticketBox,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(child: from),
                      swap,
                      Expanded(child: to),
                    ],
                  ),
                  const _Fold(),
                  Row(
                    children: [
                      Expanded(child: date),
                      const SizedBox(width: 8),
                      seats,
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          PaperButton(
            label: 'Chercher un trajet',
            icon: Icons.search_rounded,
            expanded: true,
            onPressed: _search,
          ),
        ],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: DecoratedBox(
              decoration: _ticketBox,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                child: Row(
                  children: [
                    Expanded(flex: 5, child: from),
                    swap,
                    Expanded(flex: 5, child: to),
                    const _FoldVertical(),
                    Expanded(flex: 5, child: date),
                    const _FoldVertical(),
                    seats,
                    const SizedBox(width: 6),
                  ],
                ),
              ),
            ),
          ),
          _Stub(onTap: _search),
        ],
      ),
    );
  }

  static const _ticketBox = PaperBox(
    color: TripsColors.sageMist,
    borderRadius: BorderRadius.all(Radius.circular(6)),
    boxShadow: TripsShadows.soft,
    wobble: 1.4,
    seed: 4,
  );
}

/// La souche : elle se décolle au survol, comme prête à être déchirée.
class _Stub extends StatefulWidget {
  const _Stub({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_Stub> createState() => _StubState();
}

class _StubState extends State<_Stub> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Chercher un trajet',
    excludeSemantics: true,
    child: FocusableActionDetector(
      mouseCursor: SystemMouseCursors.click,
      onShowHoverHighlight: (value) => setState(() => _hovered = value),
      onShowFocusHighlight: (value) => setState(() => _hovered = value),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap();
            return null;
          },
        ),
      },
      child: GestureDetector(
        onTap: widget.onTap,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: _hovered ? 1 : 0),
          duration: const Duration(milliseconds: 340),
          curve: Curves.easeOutBack,
          builder: (context, t, child) => Transform.translate(
            offset: Offset(2 + 7 * t, -2 * t),
            child: Transform.rotate(
              angle: .028 * t,
              alignment: Alignment.bottomLeft,
              child: CustomPaint(
                painter: PaperPainter((canvas, size) {
                  // Bord gauche perforé, resté accroché au billet.
                  final outline = cutPaperPath(
                    Offset.zero & size,
                    borderRadius: const BorderRadius.horizontal(
                      right: Radius.circular(6),
                    ),
                    seed: 7,
                  );
                  final holes = Path();
                  for (var y = 5.0; y < size.height; y += 9) {
                    holes.addOval(
                      Rect.fromCircle(center: Offset(0, y), radius: 2.5),
                    );
                  }
                  paintPaper(
                    canvas,
                    Path.combine(PathOperation.difference, outline, holes),
                    TripsColors.tomato,
                    lift: 2.5 + 5 * t,
                  );
                }, signature: t),
                child: child,
              ),
            ),
          ),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 30),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Chercher',
                  style: TextStyle(
                    color: TripsColors.card,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(width: 10),
                Icon(
                  Icons.arrow_forward_rounded,
                  color: TripsColors.card,
                  size: 22,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.value, this.onTap});

  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: TripsColors.inkSoft,
              fontSize: 13,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TripsType.display(20, height: 1.15, width: 90),
          ),
        ],
      ),
    );
    if (onTap == null) return content;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(5),
        hoverColor: TripsColors.sageLight,
        onTap: onTap,
        child: Semantics(button: true, child: content),
      ),
    );
  }
}

class _CityField extends StatelessWidget {
  const _CityField({
    required this.label,
    required this.titre,
    required this.value,
    required this.onChanged,
  });

  final String label;

  /// La question posée en haut de la liste des villes.
  final String titre;
  final String value;
  final ValueChanged<String> onChanged;

  Future<void> _pick(BuildContext context) async {
    // La liste à jour n'est lue qu'ici : l'accueil n'en a pas besoin pour
    // s'afficher.
    EspaceMembre.instance.ouvrirVilles();
    final city = await choisirVille(
      context,
      titre: titre,
      villes: villesProposees,
      choisie: value,
    );
    if (city != null && city.isNotEmpty && context.mounted) onChanged(city);
  }

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Choisir la ville : ${label.toLowerCase()}',
    child: SizedBox(
      width: double.infinity,
      child: _Field(label: label, value: value, onTap: () => _pick(context)),
    ),
  );
}

class _SeatsField extends StatelessWidget {
  const _SeatsField({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  static const _max = 4;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      _Field(label: 'Places', value: '$value'),
      IconButton(
        tooltip: 'Une place de moins',
        visualDensity: VisualDensity.compact,
        onPressed: value > 1 ? () => onChanged(value - 1) : null,
        icon: const Icon(Icons.remove_rounded),
      ),
      IconButton(
        tooltip: 'Une place de plus',
        visualDensity: VisualDensity.compact,
        onPressed: value < _max ? () => onChanged(value + 1) : null,
        icon: const Icon(Icons.add_rounded),
      ),
    ],
  );
}

class _Fold extends StatelessWidget {
  const _Fold();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(horizontal: 12),
    child: CutDivider(height: 8),
  );
}

class _FoldVertical extends StatelessWidget {
  const _FoldVertical();

  @override
  Widget build(BuildContext context) => const SizedBox(
    width: 9,
    height: 44,
    child: RotatedBox(quarterTurns: 1, child: CutDivider(height: 9)),
  );
}
