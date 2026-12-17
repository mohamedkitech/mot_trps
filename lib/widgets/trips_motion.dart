import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';

/// Les mouvements partagés par les pages. Tout bouge comme du papier : on pose,
/// on soulève, on suspend à un fil. Rien ne brille, rien ne pulse.

double _springOut(double t) =>
    t >= 1 ? 1 : 1 - math.pow(2, -8.5 * t) * math.cos(t * math.pi * 2.1);

/// Pose son enfant sur la page, avec un léger rebond.
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = TripsDurations.slow,
    this.offset = const Offset(0, 24),
  });

  final Widget child;
  final Duration delay;
  final Duration duration;
  final Offset offset;

  /// Décalage échelonné pour les listes : `FadeSlideIn.stagger(index)`.
  static Duration stagger(int index, {int stepMs = 70, int baseMs = 0}) =>
      Duration(milliseconds: baseMs + stepMs * index.clamp(0, 12));

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(widget.delay, () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Settle(
    animation: _controller,
    offset: widget.offset,
    child: widget.child,
  );
}

/// Pose son enfant quand il entre dans l'écran. Hors d'une vue qui défile, il
/// se pose immédiatement.
class RevealOnScroll extends StatefulWidget {
  const RevealOnScroll({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.offset = const Offset(0, 46),
    this.duration = const Duration(milliseconds: 820),
  });

  final Widget child;
  final Duration delay;
  final Offset offset;
  final Duration duration;

  @override
  State<RevealOnScroll> createState() => _RevealOnScrollState();
}

class _RevealOnScrollState extends State<RevealOnScroll>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  ScrollPosition? _position;
  bool _triggered = false;
  bool _waiting = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _position?.removeListener(_plan);
    _position = Scrollable.maybeOf(context)?.position;
    _position?.addListener(_plan);
    _plan();
  }

  /// La position n'est juste qu'une fois la page replacée : on mesure donc
  /// après l'image, pas pendant le défilement.
  void _plan() {
    if (_waiting || _triggered) return;
    _waiting = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _waiting = false;
      _check();
    });
  }

  void _check() {
    if (_triggered || !mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return;
    final top = box.localToGlobal(Offset.zero).dy;
    if (top >= MediaQuery.sizeOf(context).height * .92) return;
    _triggered = true;
    _position?.removeListener(_plan);
    Future<void>.delayed(widget.delay, () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _position?.removeListener(_plan);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Settle(
    animation: _controller,
    offset: widget.offset,
    child: widget.child,
  );
}

class _Settle extends StatelessWidget {
  const _Settle({
    required this.animation,
    required this.offset,
    required this.child,
  });

  final Animation<double> animation;
  final Offset offset;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return child;
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final t = animation.value;
        // Au repos, plus aucune transformation : le texte reste net.
        if (t >= 1) return child!;
        final left = 1 - _springOut(t);
        return Opacity(
          opacity: (t * 4).clamp(0.0, 1.0),
          child: Transform.translate(
            offset: offset * left,
            child: Transform.rotate(
              angle: left * .022 * (offset.dx < 0 ? -1 : 1),
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// Soulève une feuille au survol et l'aplatit quand on appuie.
class HoverLift extends StatefulWidget {
  const HoverLift({
    super.key,
    required this.child,
    this.onTap,
    this.lift = 6,
    this.scale = 1.015,
    this.borderRadius = TripsRadii.lg,
    this.showShadow = true,
    this.cursor,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double lift;
  final double scale;
  final double borderRadius;
  final bool showShadow;
  final MouseCursor? cursor;

  @override
  State<HoverLift> createState() => _HoverLiftState();
}

class _HoverLiftState extends State<HoverLift> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final raised = _hovered && !_pressed && !reduceMotion(context);
    Widget sheet = AnimatedContainer(
      duration: TripsDurations.medium,
      curve: Curves.easeOutBack,
      transform: Matrix4.identity()
        ..translateByDouble(
          raised ? -widget.lift * .3 : 0,
          raised ? -widget.lift : (_pressed ? 1.5 : 0),
          0,
          1,
        )
        ..rotateZ(raised ? -.006 : 0),
      transformAlignment: Alignment.center,
      decoration: widget.showShadow
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(widget.borderRadius),
              boxShadow: raised ? TripsShadows.lifted : const [],
            )
          : null,
      child: widget.child,
    );
    if (widget.onTap == null) {
      return MouseRegion(
        cursor: widget.cursor ?? MouseCursor.defer,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: sheet,
      );
    }
    sheet = GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: sheet,
    );
    return FocusableActionDetector(
      mouseCursor: widget.cursor ?? SystemMouseCursors.click,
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
      child: sheet,
    );
  }
}

/// Bouton principal des pages : sauge par défaut, tomate avec [warm].
class GradientButton extends StatelessWidget {
  const GradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.expanded = false,
    this.padding,
    this.trailingIcon,
    this.tone = PaperTone.sage,
  });

  const GradientButton.warm({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.expanded = false,
    this.padding,
    this.trailingIcon,
  }) : tone = PaperTone.tomato;

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final bool expanded;
  final EdgeInsetsGeometry? padding;
  final IconData? trailingIcon;
  final PaperTone tone;

  @override
  Widget build(BuildContext context) => PaperButton(
    label: label,
    onPressed: onPressed,
    icon: icon,
    trailingIcon: trailingIcon,
    loading: loading,
    expanded: expanded,
    padding: padding,
    tone: tone,
  );
}

/// Nombre qui monte jusqu'à sa valeur.
class AnimatedCounter extends StatelessWidget {
  const AnimatedCounter({
    super.key,
    required this.value,
    this.style,
    this.prefix = '',
    this.suffix = '',
    this.decimals = 0,
    this.duration = const Duration(milliseconds: 1100),
    this.thousandsSeparator = ' ',
  });

  final num value;
  final TextStyle? style;
  final String prefix;
  final String suffix;
  final int decimals;
  final Duration duration;
  final String thousandsSeparator;

  String _format(double v) {
    final parts = v.toStringAsFixed(decimals).split('.');
    final whole = parts.first.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => thousandsSeparator,
    );
    return parts.length > 1 ? '$whole,${parts[1]}' : whole;
  }

  @override
  Widget build(BuildContext context) {
    final end = value.toDouble();
    return Semantics(
      label: '$prefix${_format(end)}$suffix',
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: reduceMotion(context) ? end : 0, end: end),
        duration: duration,
        curve: Curves.easeOutCubic,
        builder: (context, v, _) =>
            Text('$prefix${_format(v)}$suffix', style: style),
      ),
    );
  }
}

/// Petite punaise de couleur, pour un état en direct.
class PulseDot extends StatelessWidget {
  const PulseDot({super.key, this.color = TripsColors.moss, this.size = 8});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size * 1.5),
    painter: PaperPainter((canvas, box) {
      paintPin(
        canvas,
        box.center(Offset.zero),
        radius: size * .72,
        color: color,
      );
    }, signature: (color, size)),
  );
}

/// Suspend son enfant à un fil : il se balance lentement.
class FloatingMotion extends StatefulWidget {
  const FloatingMotion({
    super.key,
    required this.child,
    this.amplitude = 8,
    this.duration = const Duration(seconds: 4),
    this.phase = 0,
  });

  final Widget child;
  final double amplitude;
  final Duration duration;

  /// Décalage de phase, de 0 à 1.
  final double phase;

  @override
  State<FloatingMotion> createState() => _FloatingMotionState();
}

class _FloatingMotionState extends State<FloatingMotion>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    child: widget.child,
    builder: (context, child) => Transform.rotate(
      alignment: const Alignment(0, -1.6),
      angle:
          math.sin((_controller.value + widget.phase) * 2 * math.pi) *
          widget.amplitude *
          .003,
      child: child,
    ),
  );
}

/// Emplacement d'un contenu en cours de chargement : la feuille est évidée.
class ShimmerBox extends StatefulWidget {
  const ShimmerBox({
    super.key,
    this.width,
    this.height = 16,
    this.radius = TripsRadii.sm,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  State<ShimmerBox> createState() => _ShimmerBoxState();
}

class _ShimmerBoxState extends State<ShimmerBox>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!reduceMotion(context) && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: widget.width,
    height: widget.height,
    child: CustomPaint(
      painter: PaperPainter(repaint: _controller, (canvas, size) {
        final hole = cutPaperPath(
          Offset.zero & size,
          borderRadius: BorderRadius.circular(widget.radius),
          wobble: 1,
          seed: 2 + size.width.round() % 41,
        );
        canvas.drawPath(
          hole,
          Paint()
            ..color = Color.lerp(
              const Color(0xFFE9E5D8),
              const Color(0xFFDAD5C4),
              _controller.value,
            )!,
        );
        paintInnerShadow(canvas, hole, hole.getBounds(), depth: .6);
      }),
    ),
  );
}

/// Feuille en attente de contenu.
class SkeletonCard extends StatelessWidget {
  const SkeletonCard({super.key, this.lines = 3});

  final int lines;

  @override
  Widget build(BuildContext context) => PaperSheet(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Row(
          children: [
            ShimmerBox(width: 46, height: 46, radius: 23),
            SizedBox(width: 14),
            Expanded(child: ShimmerBox(height: 20)),
            SizedBox(width: 40),
          ],
        ),
        for (var i = 0; i < lines; i++) ...[
          const SizedBox(height: 13),
          FractionallySizedBox(
            widthFactor: i == lines - 1 ? .55 : 1,
            child: const ShimmerBox(height: 13),
          ),
        ],
      ],
    ),
  );
}

/// Étiquette d'information courte.
class TrustBadge extends StatelessWidget {
  const TrustBadge({
    super.key,
    required this.icon,
    required this.label,
    this.color = TripsColors.moss,
    this.onDark = false,
  });

  final IconData icon;
  final String label;
  final Color color;
  final bool onDark;

  @override
  Widget build(BuildContext context) =>
      PaperTag(label, icon: icon, tone: onDark ? TagTone.paper : TagTone.sage);
}

/// Titre de section.
class SectionHeading extends StatelessWidget {
  const SectionHeading({
    super.key,
    required this.title,
    this.subtitle,
    this.center = false,
    this.onDark = false,
    this.size,
  });

  final String title;
  final String? subtitle;
  final bool center;
  final bool onDark;
  final double? size;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return Column(
      crossAxisAlignment: center
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          textAlign: center ? TextAlign.center : TextAlign.start,
          style: TripsType.display(
            size ?? (width * .045).clamp(27, 44),
            color: onDark ? TripsColors.paper : TripsColors.ink,
            height: 1.02,
          ),
        ),
        if (subtitle != null && subtitle!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Text(
                subtitle!,
                textAlign: center ? TextAlign.center : TextAlign.start,
                style: TextStyle(
                  color: onDark ? TripsColors.sageLight : TripsColors.inkSoft,
                  fontSize: 16.5,
                  height: 1.5,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Remplace un contenu par un autre en douceur.
class SmoothSwitcher extends StatelessWidget {
  const SmoothSwitcher({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: TripsDurations.medium,
    switchInCurve: Curves.easeOutCubic,
    switchOutCurve: Curves.easeInCubic,
    transitionBuilder: (child, animation) => FadeTransition(
      opacity: animation,
      child: ScaleTransition(
        scale: Tween<double>(begin: .985, end: 1).animate(animation),
        child: child,
      ),
    ),
    child: child,
  );
}
