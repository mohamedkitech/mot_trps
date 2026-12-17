import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/theme/trips_theme.dart';

/// Les pièces d'interface : feuilles, boutons, étiquettes, tampons, billets,
/// onglets, étoiles. Tout est coupé dans la même matière.

bool reduceMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

// -----------------------------------------------------------------------------
// Feuille
// -----------------------------------------------------------------------------

/// Une feuille posée sur le tapis. Avec [onTap], elle se soulève au survol.
class PaperSheet extends StatefulWidget {
  const PaperSheet({
    super.key,
    this.child,
    this.padding = const EdgeInsets.all(22),
    this.color = TripsColors.card,
    this.shadows = TripsShadows.card,
    this.radius = TripsRadii.md,
    this.wobble = 1.8,
    this.seed = 0,
    this.angle = 0,
    this.width,
    this.height,
    this.clip = false,
    this.tape = false,
    this.pin = false,
    this.onTap,
    this.semanticLabel,
  });

  final Widget? child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final List<BoxShadow> shadows;
  final double radius;
  final double wobble;
  final int seed;

  /// Inclinaison en radians. Une feuille posée à la main n'est jamais droite,
  /// mais un texte long se lit mieux droit : rester sous 0,02.
  final double angle;
  final double? width;
  final double? height;
  final bool clip;

  /// Scotche la feuille en haut.
  final bool tape;

  /// Punaise la feuille en haut.
  final bool pin;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  State<PaperSheet> createState() => _PaperSheetState();
}

class _PaperSheetState extends State<PaperSheet> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final raised = _hovered && !_pressed;
    Widget sheet = AnimatedContainer(
      duration: TripsDurations.fast,
      curve: Curves.easeOut,
      width: widget.width,
      height: widget.height,
      padding: widget.padding,
      clipBehavior: widget.clip ? Clip.antiAlias : Clip.none,
      decoration: PaperBox(
        color: widget.color,
        borderRadius: BorderRadius.circular(widget.radius),
        boxShadow: raised ? TripsShadows.lifted : widget.shadows,
        wobble: widget.wobble,
        seed: widget.seed,
      ),
      child: widget.child,
    );
    if (widget.tape || widget.pin) {
      sheet = Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          sheet,
          if (widget.tape)
            const Positioned(top: -13, child: PaperTape(width: 92)),
          if (widget.pin) const Positioned(top: -7, child: PaperPin()),
        ],
      );
    }
    if (widget.angle != 0) {
      sheet = Transform.rotate(angle: widget.angle, child: sheet);
    }
    if (widget.onTap == null) return sheet;
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (value) => setState(() => _hovered = value),
        onShowFocusHighlight: (value) => setState(() => _hovered = value),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap!();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          child: AnimatedSlide(
            duration: TripsDurations.fast,
            curve: Curves.easeOut,
            offset: Offset(0, raised ? -.012 : 0),
            child: AnimatedRotation(
              duration: TripsDurations.medium,
              curve: Curves.easeOutBack,
              turns: raised ? .0011 * (widget.hashCode.isEven ? 1 : -1) : 0,
              child: sheet,
            ),
          ),
        ),
      ),
    );
  }
}

/// Ruban adhésif translucide.
class PaperTape extends StatelessWidget {
  const PaperTape({
    super.key,
    this.width = 96,
    this.height = 26,
    this.angle = -.03,
    this.color = TripsColors.kraft,
  });

  final double width;
  final double height;
  final double angle;
  final Color color;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Transform.rotate(
      angle: angle,
      child: CustomPaint(
        size: Size(width, height),
        painter: _PiecePainter(
          (size) => tapePath(size),
          color.withValues(alpha: .78),
          lift: .8,
        ),
      ),
    ),
  );
}

/// Punaise.
class PaperPin extends StatelessWidget {
  const PaperPin({super.key, this.size = 18, this.color = TripsColors.tomato});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(
      size: Size.square(size),
      painter: PaperPainter(
        (canvas, box) => paintPin(
          canvas,
          box.center(Offset.zero),
          radius: size / 2,
          color: color,
        ),
      ),
    ),
  );
}

class _PiecePainter extends CustomPainter {
  const _PiecePainter(this.path, this.color, {this.lift = 2});

  final Path Function(Size size) path;
  final Color color;
  final double lift;

  @override
  void paint(Canvas canvas, Size size) =>
      paintPaper(canvas, path(size), color, lift: lift);

  @override
  bool shouldRepaint(_PiecePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.lift != lift;
}

/// Peintre à usage unique : évite une classe par dessin.
class PaperPainter extends CustomPainter {
  const PaperPainter(this.draw, {super.repaint, this.signature});

  final void Function(Canvas canvas, Size size) draw;

  /// Le dessin n'est refait que si cette valeur change.
  final Object? signature;

  @override
  void paint(Canvas canvas, Size size) => draw(canvas, size);

  @override
  bool shouldRepaint(PaperPainter oldDelegate) =>
      signature == null || oldDelegate.signature != signature;
}

// -----------------------------------------------------------------------------
// Bouton
// -----------------------------------------------------------------------------

enum PaperTone {
  tomato(TripsColors.tomato, TripsColors.card, TripsColors.tomatoSoft),
  sage(TripsColors.sage, TripsColors.ink, TripsColors.sageMist),
  paper(TripsColors.card, TripsColors.ink, TripsColors.sageLight),
  forest(TripsColors.forest, TripsColors.paper, TripsColors.sageMid);

  const PaperTone(this.color, this.ink, this.underside);

  final Color color;
  final Color ink;

  /// L'envers du papier, visible quand le coin se replie.
  final Color underside;
}

/// Bouton découpé. Au survol il se soulève et son coin se replie ; quand on
/// appuie, il s'aplatit sur la feuille.
class PaperButton extends StatefulWidget {
  const PaperButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.trailingIcon,
    this.tone = PaperTone.tomato,
    this.loading = false,
    this.expanded = false,
    this.large = false,
    this.padding,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final IconData? trailingIcon;
  final PaperTone tone;
  final bool loading;
  final bool expanded;
  final bool large;
  final EdgeInsetsGeometry? padding;

  @override
  State<PaperButton> createState() => _PaperButtonState();
}

class _PaperButtonState extends State<PaperButton>
    with TickerProviderStateMixin {
  late final _hover = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  late final _press = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 80),
    reverseDuration: const Duration(milliseconds: 220),
  );
  bool _focused = false;

  bool get _enabled => widget.onPressed != null && !widget.loading;

  @override
  void dispose() {
    _hover.dispose();
    _press.dispose();
    super.dispose();
  }

  void _setHover(bool value) =>
      value && _enabled ? _hover.forward() : _hover.reverse();

  @override
  Widget build(BuildContext context) {
    final tone = widget.tone;
    final disabled = widget.onPressed == null;
    final ink = disabled ? TripsColors.muted : tone.ink;
    final size = widget.large ? 18.0 : 15.5;
    final content = Row(
      mainAxisSize: widget.expanded ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.loading)
          Padding(
            padding: const EdgeInsets.only(right: 11),
            child: SizedBox.square(
              dimension: size,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: ink,
                backgroundColor: ink.withValues(alpha: .25),
              ),
            ),
          )
        else if (widget.icon != null)
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Icon(widget.icon, size: size + 4, color: ink),
          ),
        Flexible(
          child: Text(
            widget.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: TripsType.family,
              color: ink,
              fontSize: size,
              height: 1.15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (widget.trailingIcon != null)
          Padding(
            padding: const EdgeInsets.only(left: 10),
            child: Icon(widget.trailingIcon, size: size + 3, color: ink),
          ),
      ],
    );
    return Semantics(
      button: true,
      enabled: _enabled,
      child: FocusableActionDetector(
        enabled: _enabled,
        mouseCursor: _enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onShowHoverHighlight: _setHover,
        onShowFocusHighlight: (value) {
          setState(() => _focused = value);
          _setHover(value);
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onPressed?.call();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _enabled ? widget.onPressed : null,
          onTapDown: _enabled ? (_) => _press.forward() : null,
          onTapUp: _enabled ? (_) => _press.reverse() : null,
          onTapCancel: _enabled ? () => _press.reverse() : null,
          child: AnimatedBuilder(
            animation: Listenable.merge([_hover, _press]),
            child: Padding(
              padding:
                  widget.padding ??
                  EdgeInsets.symmetric(
                    horizontal: widget.large ? 30 : 22,
                    vertical: widget.large ? 20 : 15,
                  ),
              child: content,
            ),
            builder: (context, child) {
              final hover = Curves.easeOutBack.transform(_hover.value);
              final press = _press.value;
              final height = (hover * (1 - press)).clamp(0.0, 1.2);
              return Transform.translate(
                offset: Offset(-height + press * .8, -3 * height + press * 1.6),
                child: Transform.rotate(
                  angle: -.011 * height,
                  child: CustomPaint(
                    painter: _ButtonPainter(
                      color: disabled ? const Color(0xFFDAD6C8) : tone.color,
                      underside: tone.underside,
                      lift: disabled ? .6 : 3 + height * 8 - press * 2.4,
                      fold: disabled ? 0 : (hover.clamp(0.0, 1.2)) * 15,
                      focused: _focused,
                    ),
                    child: child,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ButtonPainter extends CustomPainter {
  const _ButtonPainter({
    required this.color,
    required this.underside,
    required this.lift,
    required this.fold,
    required this.focused,
  });

  final Color color;
  final Color underside;
  final double lift;
  final double fold;
  final bool focused;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    var path = cutPaperPath(
      rect,
      borderRadius: BorderRadius.circular(4),
      wobble: 1.5,
      seed: 1 + size.width.round() % 97,
    );
    final corner = size.topRight(Offset.zero);
    if (fold > .5) {
      path = Path.combine(
        PathOperation.difference,
        path,
        Path()..addPolygon([
          corner + Offset(-fold, -6),
          corner + Offset(6, -6),
          corner + Offset(6, fold),
        ], true),
      );
    }
    paintPaper(canvas, path, color, lift: lift);
    if (fold > .5) {
      // Le coin replié, vu de dos.
      paintPaper(
        canvas,
        Path()..addPolygon([
          corner + Offset(-fold - 5, -.5),
          corner + Offset(.5, fold + 5),
          corner + Offset(-fold * .92 - 2, fold * .92 + 2),
        ], true),
        underside,
        lift: 2,
      );
    }
    if (focused) {
      final outline = cutPaperPath(
        rect.inflate(4.5),
        borderRadius: BorderRadius.circular(7),
        seed: 3,
      );
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = TripsColors.ink;
      for (final metric in outline.computeMetrics()) {
        for (var at = 0.0; at < metric.length; at += 11) {
          canvas.drawPath(metric.extractPath(at, at + 6.5), paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_ButtonPainter old) =>
      old.color != color ||
      old.lift != lift ||
      old.fold != fold ||
      old.focused != focused;
}

/// Lien de texte : au survol, un pointillé rouge se découpe dessous.
class CutLink extends StatefulWidget {
  const CutLink({
    super.key,
    required this.label,
    required this.onTap,
    this.color = TripsColors.ink,
    this.size = 15,
    this.weight = FontWeight.w600,
    this.icon,
  });

  final String label;
  final VoidCallback onTap;
  final Color color;
  final double size;
  final FontWeight weight;
  final IconData? icon;

  @override
  State<CutLink> createState() => _CutLinkState();
}

class _CutLinkState extends State<CutLink> {
  bool _active = false;

  void _set(bool value) => setState(() => _active = value);

  @override
  Widget build(BuildContext context) => Semantics(
    link: true,
    child: FocusableActionDetector(
      mouseCursor: SystemMouseCursors.click,
      onShowHoverHighlight: _set,
      onShowFocusHighlight: _set,
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: _active ? 1 : 0),
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          builder: (context, t, child) => CustomPaint(
            foregroundPainter: PaperPainter((canvas, size) {
              if (t < .02) return;
              paintCutLine(
                canvas,
                [
                  Offset(0, size.height - 4),
                  Offset(size.width * t, size.height - 4),
                ],
                color: TripsColors.tomato,
                width: 2.2,
                dash: 7,
                gap: 4,
                opacity: 1,
              );
            }, signature: t),
            child: child,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.icon != null) ...[
                  Icon(widget.icon, size: widget.size + 3, color: widget.color),
                  const SizedBox(width: 7),
                ],
                Flexible(
                  child: Text(
                    widget.label,
                    style: TextStyle(
                      fontFamily: TripsType.family,
                      color: widget.color,
                      fontSize: widget.size,
                      height: 1.25,
                      fontWeight: widget.weight,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Bouton rond ou carré, réduit à une icône, avec une pastille de compteur.
class PaperIconButton extends StatelessWidget {
  const PaperIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.badge = 0,
    this.color = TripsColors.card,
    this.foreground = TripsColors.ink,
    this.size = 44,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final int badge;
  final Color color;
  final Color foreground;
  final double size;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: PaperSheet(
      onTap: onPressed,
      semanticLabel: badge > 0 ? '$tooltip, $badge' : tooltip,
      width: size,
      height: size,
      padding: EdgeInsets.zero,
      color: color,
      radius: 5,
      shadows: TripsShadows.soft,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Icon(
            icon,
            size: size * .48,
            color: foreground.withValues(alpha: onPressed == null ? .34 : 1),
          ),
          if (badge > 0)
            Positioned(
              top: -size * .16,
              right: -size * .16,
              child: PaperCount(badge),
            ),
        ],
      ),
    ),
  );
}

/// Pastille de compteur en papier tomate. Elle rebondit quand elle change.
class PaperCount extends StatelessWidget {
  const PaperCount(
    this.count, {
    super.key,
    this.color = TripsColors.tomato,
    this.foreground = TripsColors.card,
  });

  final int count;
  final Color color;
  final Color foreground;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    key: ValueKey(count),
    tween: Tween(begin: reduceMotion(context) ? 1 : .3, end: 1),
    duration: const Duration(milliseconds: 520),
    curve: Curves.elasticOut,
    builder: (context, t, child) => Transform.scale(
      scale: t,
      child: Transform.rotate(angle: (1 - t) * .8, child: child),
    ),
    child: Container(
      constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: PaperBox(
        color: color,
        borderRadius: BorderRadius.circular(11),
        boxShadow: TripsShadows.soft,
      ),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: Text(
          count > 99 ? '99+' : '$count',
          style: TextStyle(
            fontFamily: TripsType.family,
            color: foreground,
            fontSize: 12,
            height: 1.1,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    ),
  );
}

// -----------------------------------------------------------------------------
// Étiquettes et tampons
// -----------------------------------------------------------------------------

enum TagTone {
  sage(TripsColors.sageMist, TripsColors.greenDark),
  tomato(TripsColors.tomatoSoft, TripsColors.tomatoDeep),
  kraft(TripsColors.kraftSoft, Color(0xFF5F4921)),
  paper(TripsColors.paper, TripsColors.inkSoft),
  solidSage(TripsColors.sage, TripsColors.ink),
  solidTomato(TripsColors.tomato, TripsColors.card),
  forest(TripsColors.forest, TripsColors.paper);

  const TagTone(this.color, this.ink);

  final Color color;
  final Color ink;
}

/// Étiquette coupée en pointe à gauche, avec son œillet, comme une étiquette
/// de bagage. C'est la forme de tous les statuts.
class PaperTag extends StatelessWidget {
  const PaperTag(
    this.label, {
    super.key,
    this.tone = TagTone.sage,
    this.icon,
    this.hole = true,
  });

  final String label;
  final TagTone tone;
  final IconData? icon;

  /// Œillet à gauche. Sans lui, l'étiquette est un simple bandeau.
  final bool hole;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _TagPainter(tone.color, hole: hole),
    child: Padding(
      padding: EdgeInsets.fromLTRB(hole ? 21 : 10, 5, 11, 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14.5, color: tone.ink),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: TripsType.family,
                color: tone.ink,
                fontSize: 12.8,
                height: 1.25,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _TagPainter extends CustomPainter {
  const _TagPainter(this.color, {required this.hole});

  final Color color;
  final bool hole;

  @override
  void paint(Canvas canvas, Size size) {
    final cut = math.min(9.0, size.height * .34);
    final path = hole
        ? cutPolygon([
            Offset(0, size.height * .5 - cut * .5),
            Offset(cut, 0),
            Offset(size.width, .4),
            Offset(size.width - .6, size.height),
            Offset(cut, size.height - .4),
            Offset(0, size.height * .5 + cut * .5),
          ], wobble: .5)
        : cutPaperPath(
            Offset.zero & size,
            borderRadius: BorderRadius.circular(3),
            seed: 1 + size.width.round() % 53,
          );
    if (hole) {
      path
        ..fillType = PathFillType.evenOdd
        ..addOval(
          Rect.fromCircle(center: Offset(11.5, size.height / 2), radius: 2.7),
        );
    }
    paintPaper(canvas, path, color, shadows: TripsShadows.soft, grain: .8);
  }

  @override
  bool shouldRepaint(_TagPainter old) => old.color != color || old.hole != hole;
}

/// Coup de tampon encreur : Vérifié, Terminé, Annulé.
class PaperStamp extends StatelessWidget {
  const PaperStamp(
    this.label, {
    super.key,
    this.color = TripsColors.tomato,
    this.angle = -.13,
    this.size = 17,
    this.animate = false,
  });

  final String label;
  final Color color;
  final double angle;
  final double size;

  /// Joue le coup de tampon à l'apparition.
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final stamp = Transform.rotate(
      angle: angle,
      child: CustomPaint(
        foregroundPainter: _StampPainter(color),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: size * .8,
            vertical: size * .46,
          ),
          child: Text(
            label,
            style: TripsType.display(
              size,
              color: color.withValues(alpha: .86),
              width: 80,
              height: 1.05,
            ).copyWith(letterSpacing: size * .03),
          ),
        ),
      ),
    );
    if (!animate || reduceMotion(context)) return stamp;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 460),
      curve: Curves.easeInCubic,
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0, 1),
        child: Transform.scale(scale: 2.4 - 1.4 * t, child: child),
      ),
      child: stamp,
    );
  }
}

class _StampPainter extends CustomPainter {
  const _StampPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..color = color.withValues(alpha: .86);
    canvas
      ..drawPath(
        cutPaperPath(
          rect.deflate(1.2),
          borderRadius: BorderRadius.circular(5),
          wobble: 1.2,
        ),
        paint..strokeWidth = 2.4,
      )
      ..drawPath(
        cutPaperPath(
          rect.deflate(5),
          borderRadius: BorderRadius.circular(3),
          wobble: 1,
          seed: 4,
        ),
        paint..strokeWidth = 1,
      );
    // L'encre n'a pas pris partout.
    final speck = Paint()..color = TripsColors.card.withValues(alpha: .8);
    for (var i = 0; i < size.width * size.height / 95; i++) {
      canvas.drawCircle(
        Offset(
          (paperNoise(3, i) * .5 + .5) * size.width,
          (paperNoise(9, i) * .5 + .5) * size.height,
        ),
        .4 + paperNoise(5, i).abs() * .8,
        speck,
      );
    }
  }

  @override
  bool shouldRepaint(_StampPainter old) => old.color != color;
}

// -----------------------------------------------------------------------------
// Billet
// -----------------------------------------------------------------------------

/// Billet à souche. La souche est à droite sur grand écran, en bas sur petit.
class PaperTicket extends StatelessWidget {
  const PaperTicket({
    super.key,
    required this.body,
    required this.stub,
    this.stubExtent = 210,
    this.color = TripsColors.card,
    this.stubColor,
    this.compact = false,
    this.padding = const EdgeInsets.all(22),
    this.onTap,
  });

  final Widget body;
  final Widget stub;

  /// Largeur de la souche sur grand écran.
  final double stubExtent;
  final Color color;
  final Color? stubColor;

  /// Souche en bas.
  final bool compact;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final children = [
      Padding(padding: padding, child: body),
      Padding(padding: padding, child: stub),
    ];
    final ticket = CustomMultiChildTicket(
      compact: compact,
      stubExtent: stubExtent,
      color: color,
      stubColor: stubColor ?? color,
      children: children,
    );
    if (onTap == null) return ticket;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(onTap: onTap, child: ticket),
    );
  }
}

/// Met en page le corps et la souche, et peint le billet autour.
class CustomMultiChildTicket extends StatefulWidget {
  const CustomMultiChildTicket({
    super.key,
    required this.compact,
    required this.stubExtent,
    required this.color,
    required this.stubColor,
    required this.children,
  });

  final bool compact;
  final double stubExtent;
  final Color color;
  final Color stubColor;
  final List<Widget> children;

  @override
  State<CustomMultiChildTicket> createState() => _CustomMultiChildTicketState();
}

class _CustomMultiChildTicketState extends State<CustomMultiChildTicket> {
  final _bodyKey = GlobalKey();
  final _split = ValueNotifier<double>(-1);

  void _measure() {
    final box = _bodyKey.currentContext?.findRenderObject() as RenderBox?;
    if (!mounted || box == null || !box.hasSize) return;
    _split.value = widget.compact ? box.size.height : box.size.width;
  }

  @override
  void dispose() {
    _split.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    final body = KeyedSubtree(key: _bodyKey, child: widget.children[0]);
    return CustomPaint(
      painter: _TicketPainter(
        split: _split,
        compact: widget.compact,
        color: widget.color,
        stubColor: widget.stubColor,
        stubExtent: widget.stubExtent,
      ),
      child: NotificationListener<SizeChangedLayoutNotification>(
        onNotification: (_) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
          return false;
        },
        child: SizeChangedLayoutNotifier(
          child: widget.compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [body, widget.children[1]],
                )
              : IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: body),
                      SizedBox(
                        width: widget.stubExtent,
                        child: widget.children[1],
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

class _TicketPainter extends CustomPainter {
  _TicketPainter({
    required this.split,
    required this.compact,
    required this.color,
    required this.stubColor,
    required this.stubExtent,
  }) : super(repaint: split);

  final ValueNotifier<double> split;
  final bool compact;
  final Color color;
  final Color stubColor;
  final double stubExtent;

  @override
  void paint(Canvas canvas, Size size) {
    const notch = 11.0;
    final at = compact
        ? (split.value > 0 ? split.value : size.height * .62)
        : size.width - stubExtent;
    final outline = cutPaperPath(
      Offset.zero & size,
      borderRadius: BorderRadius.circular(6),
      wobble: 1.6,
      seed: 1 + size.width.round() % 61,
    );
    final holes = Path();
    if (compact) {
      holes
        ..addOval(Rect.fromCircle(center: Offset(0, at), radius: notch))
        ..addOval(
          Rect.fromCircle(center: Offset(size.width, at), radius: notch),
        );
    } else {
      holes
        ..addOval(Rect.fromCircle(center: Offset(at, 0), radius: notch))
        ..addOval(
          Rect.fromCircle(center: Offset(at, size.height), radius: notch),
        );
    }
    // La ligne de perforation.
    final length = (compact ? size.width : size.height) - notch * 2 - 12;
    final count = (length / 9.5).floor();
    for (var i = 0; i <= count; i++) {
      final along = notch + 6 + length * i / count;
      holes.addOval(
        Rect.fromCircle(
          center: compact ? Offset(along, at) : Offset(at, along),
          radius: 1.7,
        ),
      );
    }
    final path = Path.combine(PathOperation.difference, outline, holes);
    paintPaper(canvas, path, color, shadows: TripsShadows.card);
    if (stubColor != color) {
      canvas
        ..save()
        ..clipPath(path);
      final stub = compact
          ? Rect.fromLTRB(0, at, size.width, size.height)
          : Rect.fromLTRB(at, 0, size.width, size.height);
      canvas.drawRect(stub, Paint()..color = stubColor);
      PaperGrain.paint(canvas, Path()..addRect(stub));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_TicketPainter old) =>
      old.compact != compact ||
      old.color != color ||
      old.stubColor != stubColor ||
      old.stubExtent != stubExtent;
}

// -----------------------------------------------------------------------------
// Itinéraire : deux punaises et un fil
// -----------------------------------------------------------------------------

/// Départ et arrivée reliés par un fil rouge tendu entre deux punaises.
class RouteThread extends StatelessWidget {
  const RouteThread({
    super.key,
    required this.from,
    required this.to,
    this.fromDetail,
    this.toDetail,
    this.size = 22,
    this.ink = TripsColors.ink,
    this.mutedInk = TripsColors.muted,
  });

  final String from;
  final String to;
  final String? fromDetail;
  final String? toDetail;
  final double size;
  final Color ink;
  final Color mutedInk;

  @override
  Widget build(BuildContext context) {
    Widget stop(String city, String? detail) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          city,
          style: TripsType.display(size, color: ink, width: 88, height: 1.05),
        ),
        if (detail != null && detail.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              detail,
              style: TextStyle(color: mutedInk, fontSize: 13.5, height: 1.35),
            ),
          ),
      ],
    );
    return Semantics(
      label: 'De $from à $to',
      child: CustomPaint(
        painter: _ThreadPainter(size),
        child: Padding(
          padding: const EdgeInsets.only(left: 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              stop(from, fromDetail),
              SizedBox(height: size * .8),
              stop(to, toDetail),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThreadPainter extends CustomPainter {
  const _ThreadPainter(this.textSize);

  final double textSize;

  @override
  void paint(Canvas canvas, Size size) {
    final top = Offset(10, textSize * .56);
    // La ville d'arrivée occupe la moitié basse du bloc.
    final bottom = Offset(
      10,
      size.height * .5 + textSize * .4 + textSize * .56,
    );
    final path = Path()
      ..moveTo(top.dx, top.dy)
      ..quadraticBezierTo(
        top.dx - 7,
        (top.dy + bottom.dy) / 2,
        bottom.dx,
        bottom.dy,
      );
    canvas
      ..drawPath(
        path.shift(const Offset(1.4, 2)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0x241C2216),
      )
      ..drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = TripsColors.tomato,
      );
    paintPin(canvas, top, radius: 7, color: TripsColors.sageMid);
    paintPin(canvas, bottom, radius: 7);
  }

  @override
  bool shouldRepaint(_ThreadPainter old) => old.textSize != textSize;
}

// -----------------------------------------------------------------------------
// Onglets
// -----------------------------------------------------------------------------

class PaperTab {
  const PaperTab(this.label, {this.icon, this.count});

  final String label;
  final IconData? icon;
  final int? count;
}

/// Onglets de classeur : l'onglet choisi est dans la même feuille que le
/// contenu, les autres dépassent derrière. À poser juste au-dessus d'une
/// [PaperSheet] de couleur [color].
class PaperTabs extends StatelessWidget {
  const PaperTabs({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onChanged,
    this.color = TripsColors.card,
  });

  final List<PaperTab> tabs;
  final int selected;
  final ValueChanged<int> onChanged;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 58,
    child: LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: constraints.maxWidth),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const SizedBox(width: 10),
              for (var i = 0; i < tabs.length; i++)
                _TabPiece(
                  tab: tabs[i],
                  selected: i == selected,
                  color: i == selected ? color : _backColor(i),
                  onTap: () => onChanged(i),
                ),
              const SizedBox(width: 10),
            ],
          ),
        ),
      ),
    ),
  );

  static Color _backColor(int index) =>
      index.isEven ? TripsColors.sageLight : TripsColors.sageMist;
}

class _TabPiece extends StatefulWidget {
  const _TabPiece({
    required this.tab,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final PaperTab tab;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  State<_TabPiece> createState() => _TabPieceState();
}

class _TabPieceState extends State<_TabPiece> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final tab = widget.tab;
    final ink = widget.selected ? TripsColors.ink : TripsColors.inkSoft;
    return Semantics(
      button: true,
      selected: widget.selected,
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
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: widget.selected ? 54 : (_hovered ? 49 : 43)),
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutBack,
            builder: (context, height, child) => CustomPaint(
              painter: _TabPainter(widget.color, selected: widget.selected),
              child: SizedBox(height: height.clamp(40, 58), child: child),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (tab.icon != null) ...[
                    Icon(
                      tab.icon,
                      size: 18,
                      color: widget.selected ? TripsColors.tomatoDark : ink,
                    ),
                    const SizedBox(width: 8),
                  ],
                  Text(
                    tab.label,
                    style: TextStyle(
                      fontFamily: TripsType.family,
                      color: ink,
                      fontSize: 14.5,
                      fontWeight: widget.selected
                          ? FontWeight.w800
                          : FontWeight.w600,
                    ),
                  ),
                  if ((tab.count ?? 0) > 0) ...[
                    const SizedBox(width: 9),
                    PaperCount(
                      tab.count!,
                      color: widget.selected
                          ? TripsColors.tomato
                          : TripsColors.moss,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabPainter extends CustomPainter {
  const _TabPainter(this.color, {required this.selected});

  final Color color;
  final bool selected;

  @override
  void paint(Canvas canvas, Size size) {
    const slope = 11.0;
    final path = Path()
      ..moveTo(-slope * .5, size.height + (selected ? 3 : 0))
      ..lineTo(slope * .45, 7)
      ..quadraticBezierTo(slope * .6, 0, slope * 1.3, .4)
      ..lineTo(size.width - slope * 1.3, 0)
      ..quadraticBezierTo(
        size.width - slope * .6,
        .4,
        size.width - slope * .45,
        7,
      )
      ..lineTo(size.width + slope * .5, size.height + (selected ? 3 : 0))
      ..close();
    canvas
      ..save()
      // L'onglet ne projette pas d'ombre sur la feuille qu'il prolonge.
      ..clipRect(
        Rect.fromLTRB(
          -30,
          -20,
          size.width + 30,
          size.height + (selected ? 3 : 0),
        ),
      );
    paintPaper(
      canvas,
      path,
      color,
      shadows: selected ? TripsShadows.card : TripsShadows.soft,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TabPainter old) =>
      old.color != color || old.selected != selected;
}

// -----------------------------------------------------------------------------
// Étoiles
// -----------------------------------------------------------------------------

/// Note en étoiles : les étoiles manquantes sont des trous dans la feuille,
/// les étoiles acquises sont les pièces remises en place.
class PaperStars extends StatelessWidget {
  const PaperStars(
    this.rating, {
    super.key,
    this.size = 20,
    this.onChanged,
    this.label,
  });

  final double rating;
  final double size;

  /// Si présent, les étoiles se choisissent.
  final ValueChanged<int>? onChanged;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final stars = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          _Star(
            fill: (rating - i + 1).clamp(0.0, 1.0),
            size: size,
            seed: i,
            onTap: onChanged == null ? null : () => onChanged!(i),
            label: onChanged == null ? null : '$i étoile${i > 1 ? 's' : ''}',
            selected: rating.round() == i,
          ),
      ],
    );
    if (onChanged != null) return stars;
    return Semantics(
      label:
          label ??
          'Note : ${rating.toStringAsFixed(1).replaceAll('.', ',')} sur 5',
      excludeSemantics: true,
      child: stars,
    );
  }
}

class _Star extends StatefulWidget {
  const _Star({
    required this.fill,
    required this.size,
    required this.seed,
    required this.onTap,
    required this.label,
    required this.selected,
  });

  final double fill;
  final double size;
  final int seed;
  final VoidCallback? onTap;
  final String? label;
  final bool selected;

  @override
  State<_Star> createState() => _StarState();
}

class _StarState extends State<_Star> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final star = TweenAnimationBuilder<double>(
      tween: Tween(end: widget.fill),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutBack,
      builder: (context, fill, _) => CustomPaint(
        size: Size.square(widget.size * 1.22),
        painter: _StarPainter(fill: fill, seed: widget.seed, hovered: _hovered),
      ),
    );
    if (widget.onTap == null) return star;
    return Semantics(
      button: true,
      label: widget.label,
      selected: widget.selected,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (value) => setState(() => _hovered = value),
        onShowFocusHighlight: (value) => setState(() => _hovered = value),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap!();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: star,
        ),
      ),
    );
  }
}

class _StarPainter extends CustomPainter {
  const _StarPainter({
    required this.fill,
    required this.seed,
    required this.hovered,
  });

  final double fill;
  final int seed;
  final bool hovered;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset(0, size.height * .03));
    final radius = size.shortestSide * .46;
    final hole = starPath(center, radius, seed: seed);
    canvas.drawPath(
      hole,
      Paint()
        ..color = hovered ? TripsColors.sageLight : const Color(0xFFDFDACB),
    );
    paintInnerShadow(canvas, hole, hole.getBounds(), depth: .55);
    if (fill <= .02) return;
    canvas.save();
    if (fill < .98 && fill > 0) {
      // Note fractionnaire ou étoile en train de se poser.
      canvas.clipRect(
        Rect.fromLTWH(0, 0, size.width * fill.clamp(0, 1), size.height),
      );
    }
    final scale = .9 + .1 * fill.clamp(0.0, 1.3);
    paintPaper(
      canvas,
      starPath(
        center.translate(-.4, -.6),
        radius * scale,
        seed: seed,
        angle: paperNoise(seed, 4) * .07,
      ),
      TripsColors.tomato,
      lift: radius * .11,
      thickness: .7,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StarPainter old) =>
      old.fill != fill || old.hovered != hovered;
}

// -----------------------------------------------------------------------------
// Portrait
// -----------------------------------------------------------------------------

/// Initiales sur un disque découpé. La couleur dépend du nom, pour qu'une
/// personne garde toujours la sienne.
class PaperAvatar extends StatelessWidget {
  const PaperAvatar(
    this.name, {
    super.key,
    this.size = 44,
    this.verified = false,
    this.color,
  });

  final String name;
  final double size;
  final bool verified;
  final Color? color;

  static String initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    final first = parts.first.characters.first;
    final last = parts.length > 1 ? parts.last.characters.first : '';
    return '$first$last'.toUpperCase();
  }

  static (Color, Color) tones(String name) {
    const tones = [
      (TripsColors.sage, TripsColors.ink),
      (TripsColors.tomato, TripsColors.card),
      (TripsColors.moss, TripsColors.paper),
      (TripsColors.kraft, TripsColors.ink),
      (TripsColors.sageLight, TripsColors.ink),
      (TripsColors.forest, TripsColors.paper),
    ];
    var sum = 0;
    for (final unit in name.trim().toLowerCase().codeUnits) {
      sum = (sum * 31 + unit) % 9973;
    }
    return tones[sum % tones.length];
  }

  @override
  Widget build(BuildContext context) {
    final (background, ink) = tones(name);
    final avatar = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: PaperBox(
        color: color ?? background,
        shape: BoxShape.circle,
        boxShadow: TripsShadows.soft,
        seed: 1 + name.length,
      ),
      child: Text(
        initials(name),
        style: TripsType.display(
          size * .38,
          color: color == null ? ink : TripsColors.ink,
          height: 1,
        ),
      ),
    );
    if (!verified) return avatar;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        avatar,
        Positioned(
          right: -size * .06,
          bottom: -size * .06,
          child: Tooltip(
            message: 'Compte vérifié',
            child: Container(
              width: size * .4,
              height: size * .4,
              alignment: Alignment.center,
              decoration: const PaperBox(
                color: TripsColors.tomato,
                shape: BoxShape.circle,
                boxShadow: TripsShadows.soft,
              ),
              child: Icon(
                Icons.check_rounded,
                size: size * .28,
                color: TripsColors.card,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Attente
// -----------------------------------------------------------------------------

/// Chargement : des ciseaux suivent un pointillé.
class PaperLoader extends StatefulWidget {
  const PaperLoader({super.key, this.label, this.width = 190});

  final String? label;
  final double width;

  @override
  State<PaperLoader> createState() => _PaperLoaderState();
}

class _PaperLoaderState extends State<PaperLoader>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1900),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.label ?? 'Chargement',
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CustomPaint(
          size: Size(widget.width, 74),
          painter: PaperPainter(repaint: _controller, (canvas, size) {
            final y = size.height / 2;
            final t = Curves.easeInOut.transform(_controller.value);
            final x = size.width * t;
            final done = Paint()
              ..color = TripsColors.tomato
              ..strokeWidth = 3;
            canvas.drawLine(Offset(0, y), Offset(x, y), done);
            if (x < size.width) {
              paintCutLine(canvas, [Offset(x, y), Offset(size.width, y)]);
            }
            canvas
              ..save()
              ..translate(x - 12, y)
              ..scale(.46);
            paintScissors(
              canvas,
              open: snip(_controller.value * 400, bite: 80),
            );
            canvas.restore();
          }),
        ),
        if (widget.label != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              widget.label!,
              style: const TextStyle(
                color: TripsColors.inkSoft,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    ),
  );
}

/// Trait de coupe horizontal, avec ses petits ciseaux : le séparateur du site.
class CutDivider extends StatelessWidget {
  const CutDivider({
    super.key,
    this.color = TripsColors.ink,
    this.scissors = false,
    this.height = 26,
  });

  final Color color;
  final bool scissors;
  final double height;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: PaperPainter(signature: (color, scissors), (canvas, size) {
          final y = size.height / 2;
          paintCutLine(
            canvas,
            [Offset(scissors ? 40 : 0, y), Offset(size.width, y)],
            color: color,
            width: 1.5,
            dash: 8,
            gap: 6,
            opacity: .38,
          );
          if (scissors) {
            canvas
              ..save()
              ..translate(22, y)
              ..scale(.2);
            paintScissors(canvas, open: .8, lift: 4);
            canvas.restore();
          }
        }),
      ),
    ),
  );
}
