import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/defilement.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/page.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/trips_motion.dart';

/// Les blocs dont toutes les pages sont faites : titres, grilles, états vides,
/// choix, compteurs, notes scotchées et feuilles de dialogue.

// -----------------------------------------------------------------------------
// Mise en page
// -----------------------------------------------------------------------------

/// Titre d'un bloc, avec une phrase et une action à droite.
class TitreBloc extends StatelessWidget {
  const TitreBloc(
    this.titre, {
    super.key,
    this.texte,
    this.action,
    this.taille = 30,
    this.couleur = TripsColors.ink,
  });

  final String titre;
  final String? texte;
  final Widget? action;
  final double taille;
  final Color couleur;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            insecable(titre),
            style: TripsType.display(
              compact ? taille * .86 : taille,
              color: couleur,
              height: 1.02,
            ),
          ),
        ),
        if (texte case final texte?) ...[
          const SizedBox(height: 6),
          Text(
            insecable(texte),
            style: TextStyle(
              color: couleur == TripsColors.ink ? TripsColors.inkSoft : couleur,
              fontSize: 15.5,
              height: 1.45,
            ),
          ),
        ],
      ],
    );
    final action = this.action;
    if (action == null) return text;
    // L'action se range à droite du titre, ou dessous s'il prend la ligne.
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: 20,
      runSpacing: 14,
      children: [text, action],
    );
  }
}

/// Grille souple : autant de colonnes que la place le permet, toutes de la
/// même largeur.
class Grille extends StatelessWidget {
  const Grille({
    super.key,
    required this.children,
    this.min = 300,
    this.gap = 22,
    this.max = 4,
    this.egales = false,
  });

  final List<Widget> children;

  /// Largeur minimale d'une colonne.
  final double min;
  final double gap;
  final int max;

  /// Donne la même hauteur aux blocs d'une rangée.
  final bool egales;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = ((constraints.maxWidth + gap) / (min + gap))
          .floor()
          .clamp(1, math.max(1, math.min(max, children.length)))
          .toInt();
      final rows = <Widget>[];
      for (var i = 0; i < children.length; i += columns) {
        final row = Row(
          crossAxisAlignment: egales
              ? CrossAxisAlignment.stretch
              : CrossAxisAlignment.start,
          children: [
            for (var c = 0; c < columns; c++) ...[
              if (c > 0) SizedBox(width: gap),
              Expanded(
                child: i + c < children.length
                    ? children[i + c]
                    : const SizedBox(),
              ),
            ],
          ],
        );
        if (i > 0) rows.add(SizedBox(height: gap));
        rows.add(egales ? IntrinsicHeight(child: row) : row);
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: rows,
      );
    },
  );
}

/// Deux blocs côte à côte, empilés quand la place manque.
class DeuxColonnes extends StatelessWidget {
  const DeuxColonnes({
    super.key,
    required this.gauche,
    required this.droite,
    this.flexGauche = 3,
    this.flexDroite = 2,
    this.sous = 900,
    this.gap = 30,
  });

  final Widget gauche;
  final Widget droite;
  final int flexGauche;
  final int flexDroite;

  /// Largeur sous laquelle les blocs s'empilent.
  final double sous;
  final double gap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => constraints.maxWidth < sous
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              gauche,
              SizedBox(height: gap),
              droite,
            ],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: flexGauche, child: gauche),
              SizedBox(width: gap),
              Expanded(flex: flexDroite, child: droite),
            ],
          ),
  );
}

// -----------------------------------------------------------------------------
// Information
// -----------------------------------------------------------------------------

/// Un chiffre sur un petit papier. Il compte jusqu'à sa valeur en arrivant.
class Statistique extends StatelessWidget {
  const Statistique({
    super.key,
    required this.valeur,
    required this.label,
    this.icone,
    this.couleur = TripsColors.card,
    this.encre = TripsColors.ink,
    this.suffixe = '',
    this.decimales = 0,
    this.vide,
    this.seed = 1,
    this.onTap,
  });

  final num valeur;
  final String label;
  final IconData? icone;
  final Color couleur;
  final Color encre;
  final String suffixe;
  final int decimales;

  /// Affiché à la place du chiffre quand il n'y a encore rien à compter.
  final String? vide;
  final int seed;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    final style = TripsType.display(compact ? 38 : 50, color: encre, height: 1);
    return PaperSheet(
      color: couleur,
      seed: seed,
      angle: paperNoise(seed, 3) * .012,
      padding: EdgeInsets.fromLTRB(18, compact ? 16 : 20, 14, 16),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: vide != null && valeur == 0
                      ? Text(vide!, style: style)
                      : TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: valeur.toDouble()),
                          duration: reduceMotion(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 1100),
                          curve: Curves.easeOutCubic,
                          builder: (context, value, _) => Text(
                            '${value.toStringAsFixed(decimales).replaceAll('.', ',')}$suffixe',
                            style: style,
                          ),
                        ),
                ),
              ),
              if (icone != null)
                Icon(icone, color: encre.withValues(alpha: .7), size: 22),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              color: encre == TripsColors.ink ? TripsColors.inkSoft : encre,
              fontSize: 14.5,
              height: 1.3,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Une information et son nom : « Ville — Bouaké ».
class Donnee extends StatelessWidget {
  const Donnee({
    super.key,
    required this.label,
    required this.valeur,
    this.icone,
    this.action,
  });

  final String label;
  final String valeur;
  final IconData? icone;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (icone != null) ...[
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icone, color: TripsColors.moss, size: 20),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: TripsColors.muted,
                  fontSize: 13.5,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 2),
              SelectableText(
                valeur,
                style: const TextStyle(
                  color: TripsColors.ink,
                  fontSize: 16,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        ?action,
      ],
    ),
  );
}

enum NoteTon {
  info(TripsColors.sageMist, TripsColors.moss),
  attente(TripsColors.kraftSoft, TripsColors.kraftDark),
  alerte(TripsColors.tomatoSoft, TripsColors.tomatoDark);

  const NoteTon(this.fond, this.encre);

  final Color fond;
  final Color encre;
}

/// Une note scotchée : un rappel, une demande en attente, une erreur.
class NoteScotchee extends StatelessWidget {
  const NoteScotchee({
    super.key,
    this.titre,
    required this.texte,
    this.icone,
    this.ton = NoteTon.info,
    this.action,
    this.ruban = true,
  });

  final String? titre;
  final String texte;
  final IconData? icone;
  final NoteTon ton;
  final Widget? action;
  final bool ruban;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final stacked = action != null && constraints.maxWidth < 560;
      final body = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icone != null) ...[
            Icon(icone, color: ton.encre, size: 24),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (titre != null) ...[
                  Text(
                    insecable(titre!),
                    style: TripsType.display(21, height: 1.1),
                  ),
                  const SizedBox(height: 4),
                ],
                Text(
                  insecable(texte),
                  style: const TextStyle(
                    color: TripsColors.ink,
                    fontSize: 15.5,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
      return PaperSheet(
        color: ton.fond,
        tape: ruban,
        seed: 7,
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
        child: action == null
            ? body
            : stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [body, const SizedBox(height: 14), action!],
              )
            : Row(
                children: [
                  Expanded(child: body),
                  const SizedBox(width: 20),
                  action!,
                ],
              ),
      );
    },
  );
}

/// Rien à montrer pour l'instant : une place laissée en pointillés, et ce que
/// la personne peut faire.
class EtatVide extends StatelessWidget {
  const EtatVide({
    super.key,
    required this.titre,
    required this.texte,
    this.action,
    this.surPapier = false,
  });

  final String titre;
  final String texte;
  final Widget? action;

  /// Posé sur une feuille plutôt que sur le tapis.
  final bool surPapier;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: PaperPainter((canvas, size) {
      // Le contour d'une feuille qui n'est pas encore là.
      final path = cutPaperPath(
        (Offset.zero & size).deflate(2),
        borderRadius: BorderRadius.circular(8),
        seed: 3,
      );
      canvas.drawPath(
        path,
        Paint()..color = TripsColors.card.withValues(alpha: surPapier ? 0 : .3),
      );
      final pen = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = TripsColors.ink.withValues(alpha: .42);
      for (final metric in path.computeMetrics()) {
        for (var at = 0.0; at < metric.length; at += 18) {
          canvas.drawPath(metric.extractPath(at, at + 10), pen);
        }
      }
    }, signature: surPapier),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(24, 34, 24, 34),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 150,
            height: 84,
            child: CustomPaint(
              painter: PaperPainter((canvas, size) {
                final pen = PaperPen(canvas);
                canvas.translate(size.width / 2, size.height - 4);
                paintCutLine(canvas, const [Offset(-75, 0), Offset(75, 0)]);
                // Une valise qui attend.
                pen.at(const Offset(4, 0), () {
                  pen
                    ..piece(
                      Path.combine(
                        PathOperation.difference,
                        cutPaperPath(
                          const Rect.fromLTRB(-15, -74, 15, -50),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        Path()..addRect(const Rect.fromLTRB(-9, -67, 9, -46)),
                      ),
                      TripsColors.forest,
                    )
                    ..rect(
                      const Rect.fromLTRB(-38, -58, 38, 0),
                      TripsColors.tomato,
                      radius: 7,
                      lift: 5,
                    )
                    ..rect(
                      const Rect.fromLTRB(-25, -58.5, -16, .5),
                      TripsColors.kraft,
                      lift: 1,
                    )
                    ..rect(
                      const Rect.fromLTRB(16, -58.5, 25, .5),
                      TripsColors.kraft,
                      lift: 1,
                    );
                }, angle: -.05);
              }, signature: 'valise'),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            insecable(titre),
            textAlign: TextAlign.center,
            style: TripsType.display(26, height: 1.08),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: Text(
              insecable(texte),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: TripsColors.ink,
                fontSize: 16,
                height: 1.5,
              ),
            ),
          ),
          if (action != null) ...[const SizedBox(height: 20), action!],
        ],
      ),
    ),
  );
}

/// Une lecture a échoué. Le message dit ce qui manque et comment réessayer.
class EtatErreur extends StatelessWidget {
  const EtatErreur(this.texte, {super.key, this.reessayer});

  final String texte;
  final VoidCallback? reessayer;

  @override
  Widget build(BuildContext context) => NoteScotchee(
    ton: NoteTon.alerte,
    icone: Icons.cloud_off_rounded,
    texte: texte,
    action: reessayer == null
        ? null
        : PaperButton(
            label: 'Réessayer',
            icon: Icons.refresh_rounded,
            tone: PaperTone.paper,
            onPressed: reessayer,
          ),
  );
}

/// Des feuilles vierges, le temps que les vraies arrivent.
class Chargement extends StatelessWidget {
  const Chargement({
    super.key,
    this.nombre = 3,
    this.hauteur = 132,
    this.label = 'Chargement',
  });

  final int nombre;
  final double hauteur;
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    liveRegion: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < nombre; i++) ...[
          if (i > 0) const SizedBox(height: 18),
          FadeSlideIn(
            delay: FadeSlideIn.stagger(i),
            child: PaperSheet(
              height: hauteur,
              seed: i + 2,
              color: TripsColors.card,
              child: LayoutBuilder(
                builder: (context, constraints) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    ShimmerBox(width: constraints.maxWidth * .42, height: 20),
                    ShimmerBox(width: constraints.maxWidth * .8, height: 13),
                    ShimmerBox(width: constraints.maxWidth * .58, height: 13),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

// -----------------------------------------------------------------------------
// Saisie
// -----------------------------------------------------------------------------

/// Une étiquette qu'on choisit. Choisie, elle se colore et s'enfonce moins.
class PaperChoice extends StatefulWidget {
  const PaperChoice({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.compte,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;
  final int? compte;

  @override
  State<PaperChoice> createState() => _PaperChoiceState();
}

class _PaperChoiceState extends State<PaperChoice> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final ink = selected ? TripsColors.card : TripsColors.ink;
    return Semantics(
      button: true,
      selected: selected,
      child: FocusableActionDetector(
        enabled: widget.onTap != null,
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (value) => setState(() => _hovered = value),
        onShowFocusHighlight: (value) => setState(() => _hovered = value),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap?.call();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: TripsDurations.medium,
            curve: Curves.easeOutBack,
            transform: Matrix4.translationValues(0, _hovered ? -2 : 0, 0),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
            decoration: PaperBox(
              color: selected ? TripsColors.moss : TripsColors.card,
              borderRadius: BorderRadius.circular(TripsRadii.sm),
              boxShadow: _hovered || selected
                  ? TripsShadows.card
                  : TripsShadows.soft,
              seed: widget.label.length,
              wobble: 1.2,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.icon != null) ...[
                  Icon(widget.icon, color: ink, size: 18),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    widget.label,
                    style: TextStyle(
                      color: ink,
                      fontSize: 15,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (widget.compte case final compte?) ...[
                  const SizedBox(width: 8),
                  Text(
                    '$compte',
                    style: TripsType.data(
                      13.5,
                      color: selected
                          ? TripsColors.sageLight
                          : TripsColors.muted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Moins, un nombre, plus.
class PaperStepper extends StatelessWidget {
  const PaperStepper({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    this.min = 1,
    this.max = 8,
  });

  final int value;
  final ValueChanged<int> onChanged;

  /// Ce qu'on compte, pour les lecteurs d'écran : « places ».
  final String label;
  final int min;
  final int max;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    value: '$value',
    increasedValue: value < max ? '${value + 1}' : null,
    decreasedValue: value > min ? '${value - 1}' : null,
    onIncrease: value < max ? () => onChanged(value + 1) : null,
    onDecrease: value > min ? () => onChanged(value - 1) : null,
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        PaperIconButton(
          icon: Icons.remove_rounded,
          tooltip: 'Moins',
          onPressed: value > min ? () => onChanged(value - 1) : null,
        ),
        SizedBox(
          width: 62,
          child: AnimatedSwitcher(
            duration: TripsDurations.medium,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: CurvedAnimation(
                  parent: animation,
                  curve: Curves.easeOutBack,
                ),
                child: child,
              ),
            ),
            child: Text(
              '$value',
              key: ValueKey(value),
              textAlign: TextAlign.center,
              style: TripsType.display(34, height: 1),
            ),
          ),
        ),
        PaperIconButton(
          icon: Icons.add_rounded,
          tooltip: 'Plus',
          onPressed: value < max ? () => onChanged(value + 1) : null,
        ),
      ],
    ),
  );
}

/// Progression : un trait de coupe que les ciseaux ont parcouru en partie.
class LigneCoupee extends StatelessWidget {
  const LigneCoupee({super.key, required this.valeur, this.hauteur = 34});

  /// De 0 à 1.
  final double valeur;
  final double hauteur;

  @override
  Widget build(BuildContext context) => Semantics(
    value: '${(valeur * 100).round()} %',
    child: TweenAnimationBuilder<double>(
      tween: Tween(end: valeur.clamp(0.0, 1.0)),
      duration: reduceMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 900),
      curve: Curves.easeInOutCubic,
      builder: (context, t, _) => SizedBox(
        height: hauteur,
        width: double.infinity,
        child: CustomPaint(
          painter: PaperPainter((canvas, size) {
            final y = size.height / 2;
            final x = 14 + (size.width - 28) * t;
            paintCutLine(canvas, [
              Offset(x, y),
              Offset(size.width, y),
            ], opacity: .4);
            canvas
              ..drawLine(
                Offset(0, y),
                Offset(x, y),
                Paint()
                  ..color = TripsColors.tomato
                  ..strokeWidth = 3.4
                  ..strokeCap = StrokeCap.round,
              )
              ..save()
              ..translate(x, y)
              ..scale(size.height / 110);
            paintScissors(canvas, open: .14 + .6 * snip(x, bite: 46), lift: 5);
            canvas.restore();
          }, signature: t),
        ),
      ),
    ),
  );
}

// -----------------------------------------------------------------------------
// Messages et feuilles de dialogue
// -----------------------------------------------------------------------------

/// Dit ce qui vient de se passer, en bas de l'écran.
void annoncer(BuildContext context, String message, {bool erreur = false}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  if (_annonce case final old? when old.mounted) old.remove();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _Annonce(
      message: message,
      erreur: erreur,
      onFin: () {
        if (_annonce == entry) _annonce = null;
        if (entry.mounted) entry.remove();
      },
    ),
  );
  _annonce = entry;
  overlay.insert(entry);
}

OverlayEntry? _annonce;

/// La bande de papier d'[annoncer]. Elle passe par-dessus les feuilles
/// ouvertes : une erreur doit se voir là où on travaille.
class _Annonce extends StatefulWidget {
  const _Annonce({
    required this.message,
    required this.erreur,
    required this.onFin,
  });

  final String message;
  final bool erreur;
  final VoidCallback onFin;

  @override
  State<_Annonce> createState() => _AnnonceState();
}

class _AnnonceState extends State<_Annonce>
    with SingleTickerProviderStateMixin {
  late final _entry = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    reverseDuration: const Duration(milliseconds: 220),
  )..forward();
  late final Timer _timer = Timer(
    Duration(seconds: widget.erreur ? 7 : 4),
    _leave,
  );

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    _entry.dispose();
    super.dispose();
  }

  Future<void> _leave() async {
    _timer.cancel();
    await _entry.reverse().orCancel.catchError((Object _) {});
    if (mounted) widget.onFin();
  }

  @override
  Widget build(BuildContext context) => Positioned(
    left: 16,
    right: 16,
    // En haut : en bas, elle cacherait les boutons des feuilles. Un clic la
    // traverse.
    top: 14,
    child: IgnorePointer(
      child: SafeArea(
        child: Center(
          child: SlideTransition(
            position: Tween(begin: const Offset(0, -1.8), end: Offset.zero)
                .animate(
                  CurvedAnimation(parent: _entry, curve: Curves.easeOutBack),
                ),
            child: Semantics(
              liveRegion: true,
              container: true,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Material(
                  type: MaterialType.transparency,
                  child: PaperSheet(
                    seed: 18,
                    color: widget.erreur
                        ? TripsColors.tomatoDark
                        : TripsColors.forest,
                    shadows: TripsShadows.lifted,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 16,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          widget.erreur
                              ? Icons.error_outline_rounded
                              : Icons.check_rounded,
                          color: TripsColors.card,
                          size: 22,
                        ),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Text(
                            widget.message,
                            style: const TextStyle(
                              color: TripsColors.card,
                              fontSize: 15.5,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Pose une feuille au milieu de l'écran. Elle tombe en tournant légèrement et
/// repart vers le haut.
Future<T?> montrerFeuille<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  required String label,
  double largeur = 520,
  bool ruban = true,
  bool fermable = true,
  Color couleur = TripsColors.card,
}) => showGeneralDialog<T>(
  context: context,
  barrierDismissible: fermable,
  barrierLabel: 'Fermer $label',
  barrierColor: const Color(0x801C2216),
  transitionDuration: const Duration(milliseconds: 460),
  transitionBuilder: (context, animation, _, child) {
    if (reduceMotion(context)) {
      return FadeTransition(opacity: animation, child: child);
    }
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final leaving = animation.status == AnimationStatus.reverse;
        final left =
            1 -
            (leaving
                ? Curves.easeInCubic.transform(animation.value)
                : spring(animation.value));
        return Opacity(
          opacity: (animation.value * 4).clamp(0, 1),
          child: Transform.translate(
            offset: Offset(0, -150 * left),
            child: Transform.rotate(
              angle: (leaving ? .09 : -.07) * left,
              child: child,
            ),
          ),
        );
      },
    );
  },
  pageBuilder: (context, _, _) {
    final compact = MediaQuery.sizeOf(context).width < 560;
    return SafeArea(
      child: AnimatedPadding(
        duration: TripsDurations.fast,
        padding: EdgeInsets.fromLTRB(
          compact ? 10 : 24,
          26,
          compact ? 10 : 24,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: largeur),
            child: Material(
              type: MaterialType.transparency,
              child: PaperSheet(
                tape: ruban,
                color: couleur,
                shadows: TripsShadows.lifted,
                padding: EdgeInsets.zero,
                seed: 5,
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    compact ? 18 : 30,
                    28,
                    compact ? 18 : 30,
                    26,
                  ),
                  child: Builder(builder: builder),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  },
);

/// Contenu type d'une feuille de dialogue : titre, texte, corps, actions.
class CorpsFeuille extends StatelessWidget {
  const CorpsFeuille({
    super.key,
    required this.titre,
    this.texte,
    this.children = const [],
    this.actions = const [],
    this.fermable = true,
  });

  final String titre;
  final String? texte;
  final List<Widget> children;
  final List<Widget> actions;
  final bool fermable;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                insecable(titre),
                style: TripsType.display(32, height: 1.02),
              ),
            ),
          ),
          if (fermable)
            IconButton(
              tooltip: 'Fermer',
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close_rounded),
            ),
        ],
      ),
      if (texte != null) ...[
        const SizedBox(height: 10),
        Text(
          insecable(texte!),
          style: const TextStyle(
            color: TripsColors.inkSoft,
            fontSize: 16.5,
            height: 1.5,
          ),
        ),
      ],
      if (children.isNotEmpty) const SizedBox(height: 20),
      ...children,
      if (actions.isNotEmpty) ...[
        const SizedBox(height: 26),
        Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 12,
          children: actions,
        ),
      ],
    ],
  );
}

/// Demande une confirmation. [action] dit exactement ce qui va se passer.
Future<bool> confirmer(
  BuildContext context, {
  required String titre,
  required String texte,
  required String action,
  bool danger = false,
}) async =>
    await montrerFeuille<bool>(
      context,
      label: 'la confirmation',
      largeur: 460,
      builder: (context) => CorpsFeuille(
        titre: titre,
        texte: texte,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Retour'),
          ),
          PaperButton(
            label: action,
            tone: danger ? PaperTone.tomato : PaperTone.forest,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    ) ??
    false;

/// Une feuille pleine largeur posée sur la page, aux bords déchirés : pour un
/// texte long ou un formulaire.
class GrandeFeuille extends StatelessWidget {
  const GrandeFeuille({
    super.key,
    required this.child,
    this.color = TripsColors.card,
    this.seed = 2,
    this.padding,
    this.tape = false,
  });

  final Widget child;
  final Color color;
  final int seed;
  final EdgeInsetsGeometry? padding;
  final bool tape;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    return PaperSheet(
      color: color,
      seed: seed,
      tape: tape,
      padding:
          padding ??
          EdgeInsets.fromLTRB(
            compact ? 18 : 34,
            compact ? 24 : 34,
            compact ? 18 : 34,
            compact ? 22 : 34,
          ),
      child: child,
    );
  }
}

/// Largeur de lecture confortable d'un texte.
class LargeurTexte extends StatelessWidget {
  const LargeurTexte({super.key, required this.child, this.max = 720});

  final Widget child;
  final double max;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(maxWidth: math.min(max, pageMaxWidth)),
    child: child,
  );
}
