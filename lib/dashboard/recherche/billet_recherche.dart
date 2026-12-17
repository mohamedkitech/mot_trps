import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/dashboard/recherche/filtre.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';

/// Le billet de recherche en direct : chaque réponse change les résultats, et
/// la souche en imprime le nombre.
class BilletRechercheDirecte extends StatelessWidget {
  const BilletRechercheDirecte({
    super.key,
    required this.filtre,
    required this.villes,
    required this.departs,
    required this.resultats,
    required this.onChanged,
    required this.onVoir,
  });

  final Filtre filtre;
  final List<String> villes;

  /// Nombre de trajets au départ de chaque ville, par nom sans accents.
  final Map<String, int> departs;

  /// `null` pendant le chargement.
  final int? resultats;
  final ValueChanged<Filtre> onChanged;
  final VoidCallback onVoir;

  static const _compact = 860.0;

  Future<void> _pickCity(BuildContext context, {required bool from}) async {
    final picked = await montrerFeuille<String>(
      context,
      label: 'le choix de la ville',
      largeur: 460,
      builder: (_) => _ChoixVille(
        titre: from ? 'D’où partez-vous ?' : 'Où allez-vous ?',
        toutes: from
            ? 'Toutes les villes de départ'
            : 'Toutes les villes d’arrivée',
        villes: villes,
        departs: from ? departs : const {},
        choisie: from ? filtre.depart : filtre.arrivee,
      ),
    );
    if (picked == null) return;
    // Choisir la ville d'en face inverse le trajet plutôt que de le bloquer.
    if (from) {
      onChanged(
        picked.isNotEmpty && Filtre.memeVille(picked, filtre.arrivee)
            ? filtre.inverse
            : filtre.avec(depart: picked),
      );
    } else {
      onChanged(
        picked.isNotEmpty && Filtre.memeVille(picked, filtre.depart)
            ? filtre.inverse
            : filtre.avec(arrivee: picked),
      );
    }
  }

  Future<void> _pickDate(BuildContext context) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: filtre.date ?? today,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
      helpText: 'Date du départ',
      cancelText: 'Annuler',
      confirmText: 'Choisir',
    );
    if (picked != null) onChanged(filtre.avec(date: () => picked));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < _compact;
      final size = compact ? 21.0 : 25.0;
      final from = _Champ(
        label: 'Départ',
        value: filtre.depart.isEmpty ? 'Partout' : filtre.depart,
        pale: filtre.depart.isEmpty,
        size: size,
        onTap: () => _pickCity(context, from: true),
      );
      final to = _Champ(
        label: 'Arrivée',
        value: filtre.arrivee.isEmpty ? 'Partout' : filtre.arrivee,
        pale: filtre.arrivee.isEmpty,
        size: size,
        onTap: () => _pickCity(context, from: false),
      );
      final swap = _Inverser(onTap: () => onChanged(filtre.inverse));
      final date = _Champ(
        label: 'Date',
        value: filtre.date == null
            ? 'Peu importe'
            : majuscule(jourRelatif(filtre.date)),
        pale: filtre.date == null,
        size: size,
        onTap: () => _pickDate(context),
        onClear: filtre.date == null
            ? null
            : () => onChanged(filtre.avec(date: () => null)),
      );
      final seats = _Places(
        value: filtre.places,
        size: size,
        onChanged: (value) => onChanged(filtre.avec(places: value)),
      );
      final stub = _Souche(nombre: resultats, compact: compact, onTap: onVoir);
      if (compact) {
        return CustomPaint(
          painter: const _Corps(compact: true),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: from),
                        swap,
                        Expanded(child: to),
                      ],
                    ),
                    const _Pli(),
                    Row(
                      children: [
                        Expanded(child: date),
                        const SizedBox(width: 6),
                        seats,
                      ],
                    ),
                  ],
                ),
              ),
              stub,
            ],
          ),
        );
      }
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: CustomPaint(
                painter: const _Corps(compact: false),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 16, 12, 16),
                  child: Row(
                    children: [
                      Expanded(flex: 6, child: from),
                      swap,
                      Expanded(flex: 6, child: to),
                      const _PliVertical(),
                      Expanded(flex: 6, child: date),
                      const _PliVertical(),
                      seats,
                    ],
                  ),
                ),
              ),
            ),
            stub,
          ],
        ),
      );
    },
  );
}

/// Le corps du billet, perforé du côté de la souche.
class _Corps extends CustomPainter {
  const _Corps({required this.compact});

  final bool compact;

  @override
  void paint(Canvas canvas, Size size) => paintPaper(
    canvas,
    cutPaperPath(
      Offset.zero & size,
      borderRadius: BorderRadius.circular(7),
      seed: 4,
      wobble: 1.6,
    ),
    TripsColors.card,
    lift: 6,
  );

  @override
  bool shouldRepaint(_Corps old) => old.compact != compact;
}

class _Champ extends StatelessWidget {
  const _Champ({
    required this.label,
    required this.value,
    required this.size,
    this.pale = false,
    this.onTap,
    this.onClear,
  });

  final String label;
  final String value;
  final double size;
  final bool pale;
  final VoidCallback? onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: TripsColors.muted,
              fontSize: 14,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 3),
          // La réponse tombe à sa place, comme un mot qu'on recolle.
          AnimatedSwitcher(
            duration: reduceMotion(context)
                ? Duration.zero
                : TripsDurations.medium,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation.drive(CurveTween(curve: Curves.easeOut)),
              child: SlideTransition(
                position: animation.drive(
                  Tween(
                    begin: const Offset(0, -.4),
                    end: Offset.zero,
                  ).chain(CurveTween(curve: Curves.easeOutBack)),
                ),
                child: child,
              ),
            ),
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.centerLeft,
              children: [...previous, ?current],
            ),
            child: Text(
              value,
              key: ValueKey(value),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TripsType.display(
                size,
                color: pale ? TripsColors.muted : TripsColors.ink,
                height: 1.12,
                width: 86,
              ),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return content;
    final field = Material(
      type: MaterialType.transparency,
      child: Semantics(
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(5),
          hoverColor: TripsColors.greenTint,
          onTap: onTap,
          child: SizedBox(width: double.infinity, child: content),
        ),
      ),
    );
    if (onClear == null) return field;
    return Stack(
      alignment: Alignment.centerRight,
      children: [
        field,
        IconButton(
          tooltip: 'Effacer la date',
          onPressed: onClear,
          icon: const Icon(Icons.close_rounded, size: 20),
        ),
      ],
    );
  }
}

/// Un demi-tour à chaque inversion.
class _Inverser extends StatefulWidget {
  const _Inverser({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_Inverser> createState() => _InverserState();
}

class _InverserState extends State<_Inverser> {
  int _turns = 0;

  @override
  Widget build(BuildContext context) => AnimatedRotation(
    turns: _turns / 2,
    duration: reduceMotion(context)
        ? Duration.zero
        : const Duration(milliseconds: 520),
    curve: Curves.easeOutBack,
    child: PaperIconButton(
      icon: Icons.swap_horiz_rounded,
      tooltip: 'Inverser le départ et l’arrivée',
      color: TripsColors.sageMist,
      onPressed: () {
        setState(() => _turns++);
        widget.onTap();
      },
    ),
  );
}

class _Places extends StatelessWidget {
  const _Places({
    required this.value,
    required this.size,
    required this.onChanged,
  });

  final int value;
  final double size;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      _Champ(label: 'Places', value: '$value', size: size),
      IconButton(
        tooltip: 'Une place de moins',
        onPressed: value > 1 ? () => onChanged(value - 1) : null,
        icon: const Icon(Icons.remove_rounded),
      ),
      IconButton(
        tooltip: 'Une place de plus',
        onPressed: value < Filtre.maxPlaces ? () => onChanged(value + 1) : null,
        icon: const Icon(Icons.add_rounded),
      ),
    ],
  );
}

/// La souche rouge. Le nombre de trajets s'y imprime ; la toucher descend aux
/// résultats.
class _Souche extends StatelessWidget {
  const _Souche({
    required this.nombre,
    required this.compact,
    required this.onTap,
  });

  final int? nombre;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final count = nombre;
    final word = count == null
        ? 'recherche'
        : count > 1
        ? 'trajets'
        : 'trajet';
    final number = AnimatedSwitcher(
      duration: reduceMotion(context) ? Duration.zero : TripsDurations.medium,
      transitionBuilder: (child, animation) => ClipRect(
        child: SlideTransition(
          position: animation.drive(
            Tween(
              begin: const Offset(0, .9),
              end: Offset.zero,
            ).chain(CurveTween(curve: Curves.easeOutCubic)),
          ),
          child: FadeTransition(opacity: animation, child: child),
        ),
      ),
      child: Text(
        count == null ? '…' : '$count',
        key: ValueKey(count),
        style: TripsType.display(
          compact ? 34 : 50,
          color: TripsColors.card,
          height: 1,
          width: 80,
        ),
      ),
    );
    final label = Text(
      word,
      style: TripsType.display(
        compact ? 22 : 20,
        color: TripsColors.card,
        height: 1.1,
      ),
    );
    return Semantics(
      button: true,
      liveRegion: true,
      label: count == null
          ? 'Recherche en cours'
          : count == 0
          ? 'Aucun trajet'
          : 'Voir ${pluriel(count, 'trajet')}',
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: CustomPaint(
            painter: _PeintureSouche(compact: compact),
            child: compact
                ? SizedBox(
                    height: 62,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [number, const SizedBox(width: 10), label],
                    ),
                  )
                : SizedBox(
                    width: 142,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [number, const SizedBox(height: 2), label],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _PeintureSouche extends CustomPainter {
  const _PeintureSouche({required this.compact});

  final bool compact;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = cutPaperPath(
      Offset.zero & size,
      borderRadius: compact
          ? const BorderRadius.vertical(bottom: Radius.circular(7))
          : const BorderRadius.horizontal(right: Radius.circular(7)),
      seed: 7,
    );
    final holes = Path();
    for (var at = 6.0; at < math.max(size.width, size.height); at += 11) {
      holes.addOval(
        Rect.fromCircle(
          center: compact ? Offset(at, 0) : Offset(0, at),
          radius: 3,
        ),
      );
    }
    paintPaper(
      canvas,
      Path.combine(PathOperation.difference, outline, holes),
      TripsColors.tomato,
      lift: 4,
    );
  }

  @override
  bool shouldRepaint(_PeintureSouche old) => old.compact != compact;
}

class _Pli extends StatelessWidget {
  const _Pli();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(horizontal: 10),
    child: CutDivider(height: 10),
  );
}

class _PliVertical extends StatelessWidget {
  const _PliVertical();

  @override
  Widget build(BuildContext context) => const SizedBox(
    width: 13,
    height: 54,
    child: RotatedBox(quarterTurns: 1, child: CutDivider(height: 13)),
  );
}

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
  final String toutes;
  final List<String> villes;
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
      for (final city in widget.villes)
        if (sansAccents(city).contains(wanted)) city,
    ];
  }

  @override
  Widget build(BuildContext context) {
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
                if (_text.trim().isEmpty)
                  _Ligne(
                    texte: widget.toutes,
                    choisie: widget.choisie.isEmpty,
                    valeur: '',
                  ),
                for (final city in found)
                  _Ligne(
                    texte: city,
                    valeur: city,
                    choisie: Filtre.memeVille(city, widget.choisie),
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
