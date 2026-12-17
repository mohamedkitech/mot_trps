import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:trips/papier/defilement.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/trips_footer.dart';

/// Le support commun des pages : le tapis de coupe, le défilement, le pied de
/// page déchiré, le logo et les panneaux qui se déplient.

const pageMaxWidth = 1240.0;

/// Marge latérale d'une page selon la largeur de l'écran.
double pageMargin(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  if (width < 600) return 16;
  if (width < 1024) return 28;
  return math.max(40, (width - pageMaxWidth) / 2);
}

// -----------------------------------------------------------------------------
// Tapis
// -----------------------------------------------------------------------------

/// Le tapis de coupe et son quadrillage, qui défile avec la page.
class CuttingMat extends StatelessWidget {
  const CuttingMat({super.key, this.controller, this.child});

  final ScrollController? controller;
  final Widget? child;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: PaperPainter(repaint: controller, (canvas, size) {
      final scrolled =
          controller != null &&
              controller!.hasClients &&
              controller!.positions.length == 1
          ? controller!.position.pixels
          : 0.0;
      paintMat(canvas, size, offset: scrolled);
    }),
    child: child,
  );
}

/// Peint le tapis. [strength] efface le quadrillage quand il vaut 0.
void paintMat(
  Canvas canvas,
  Size size, {
  double offset = 0,
  double strength = 1,
  Color color = TripsColors.sage,
}) {
  canvas.drawRect(Offset.zero & size, Paint()..color = color);
  if (strength <= .01) return;
  const step = 32.0;
  final thin = Paint()
    ..color = TripsColors.card.withValues(alpha: .13 * strength)
    ..strokeWidth = 1;
  final bold = Paint()
    ..color = TripsColors.card.withValues(alpha: .3 * strength)
    ..strokeWidth = 1.2;
  for (var i = 0; i * step <= size.width; i++) {
    final x = i * step + .5;
    canvas.drawLine(
      Offset(x, 0),
      Offset(x, size.height),
      i % 5 == 0 ? bold : thin,
    );
  }
  final first = (offset / step).floor();
  for (var i = first; i * step - offset <= size.height; i++) {
    final y = i * step - offset + .5;
    canvas.drawLine(
      Offset(0, y),
      Offset(size.width, y),
      i % 5 == 0 ? bold : thin,
    );
  }
}

// -----------------------------------------------------------------------------
// Défilement d'une page
// -----------------------------------------------------------------------------

/// Corps d'une page : tapis, contenu, pied de page, molette fluide et barre de
/// défilement en ciseaux sur grand écran.
class PaperScroll extends StatefulWidget {
  const PaperScroll({
    super.key,
    this.child,
    this.slivers,
    this.footer = true,
    this.controller,
    this.barTop = 0,
  }) : assert(child != null || slivers != null);

  final Widget? child;
  final List<Widget>? slivers;
  final bool footer;
  final ScrollController? controller;

  /// Hauteur à laisser libre en haut de la barre de défilement.
  final double barTop;

  @override
  State<PaperScroll> createState() => _PaperScrollState();
}

class _PaperScrollState extends State<PaperScroll> {
  ScrollController? _own;

  ScrollController get _controller =>
      widget.controller ?? (_own ??= SmoothScrollController());

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scissors = MediaQuery.sizeOf(context).width >= 1024;
    return Stack(
      fit: StackFit.expand,
      children: [
        CuttingMat(controller: _controller),
        ScrollConfiguration(
          behavior: ScrollConfiguration.of(context)
              .copyWith(scrollbars: !scissors),
          child: CustomScrollView(
            controller: _controller,
            paintOrder: SliverPaintOrder.lastIsTop,
            slivers: [
              ...widget.slivers ?? [SliverToBoxAdapter(child: widget.child)],
              if (widget.footer)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: buildTripsFooter(context),
                  ),
                ),
            ],
          ),
        ),
        if (scissors)
          Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              width: CutScrollbar.width,
              child: CutScrollbar(controller: _controller, top: widget.barTop),
            ),
          ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Logo
// -----------------------------------------------------------------------------

/// « Trips », avec une punaise à la place du point sur le i.
class TripsLogo extends StatelessWidget {
  const TripsLogo({super.key, this.size = 30, this.color = TripsColors.ink});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final text = TextPainter(
      text: TextSpan(
        text: 'Trıps',
        style: TripsType.display(size, color: color, width: 92, height: 1),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final i = text.getBoxesForSelection(
      const TextSelection(baseOffset: 2, extentOffset: 3),
    );
    final x = i.isEmpty ? size * .95 : i.first.toRect().center.dx;
    final top = size * .16;
    return Semantics(
      label: 'Trips',
      image: true,
      child: CustomPaint(
        size: Size(text.width + 2, text.height + top),
        painter: PaperPainter((canvas, box) {
          text.paint(canvas, Offset(0, top));
          final pin = Offset(x, top + size * .13);
          canvas
            ..drawCircle(
              pin.translate(size * .03, size * .05),
              size * .115,
              Paint()..color = const Color(0x331C2216),
            )
            ..drawCircle(pin, size * .115, Paint()..color = TripsColors.tomato)
            ..drawCircle(
              pin.translate(-size * .035, -size * .04),
              size * .032,
              Paint()..color = const Color(0x99FFFFFF),
            );
        }, signature: (size, color)),
      ),
    );
  }
}

/// La bande de papier de l'en-tête : bord inférieur coupé à la main.
class HeaderStrip extends StatelessWidget {
  const HeaderStrip({super.key, required this.child, required this.height});

  final Widget child;
  final double height;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: PaperPainter((canvas, size) {
      final path = cutPaperPath(
        Rect.fromLTRB(-12, -12, size.width + 12, size.height),
        borderRadius: BorderRadius.zero,
        wobble: 2.2,
        step: 170,
        seed: 6,
      );
      paintPaper(canvas, path, TripsColors.card, shadows: TripsShadows.card);
    }, signature: height),
    child: SizedBox(height: height, child: child),
  );
}

// -----------------------------------------------------------------------------
// Panneau
// -----------------------------------------------------------------------------

/// Ouvre une feuille qui se déplie depuis le haut de l'écran, à droite.
Future<T?> showPaperPanel<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  required String label,
  double top = 84,
  double width = 400,
}) => showGeneralDialog<T>(
  context: context,
  barrierDismissible: true,
  barrierLabel: 'Fermer $label',
  barrierColor: const Color(0x331C2216),
  transitionDuration: const Duration(milliseconds: 380),
  transitionBuilder: (context, animation, _, child) {
    if (reduceMotion(context)) {
      return FadeTransition(opacity: animation, child: child);
    }
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final closing = animation.status == AnimationStatus.reverse;
        final t = closing
            ? Curves.easeIn.transform(animation.value)
            : spring(animation.value);
        return Opacity(
          opacity: (animation.value * 4).clamp(0, 1),
          child: Transform(
            alignment: Alignment.topRight,
            transform: Matrix4.identity()
              ..setEntry(3, 2, .0012)
              ..rotateX((1 - t) * -1.35),
            child: child,
          ),
        );
      },
    );
  },
  pageBuilder: (context, _, _) {
    final size = MediaQuery.sizeOf(context);
    final compact = size.width < 560;
    return Align(
      alignment: Alignment.topRight,
      child: Padding(
        padding: EdgeInsets.fromLTRB(12, top, compact ? 12 : 28, 16),
        child: SizedBox(
          width: compact ? double.infinity : width,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: size.height - top - 24),
            child: Material(
              type: MaterialType.transparency,
              child: builder(context),
            ),
          ),
        ),
      ),
    );
  },
);

/// Fait apparaître un bloc comme une feuille qu'on pose sur le tapis.
class PaperDrop extends StatelessWidget {
  const PaperDrop({super.key, required this.child, this.angle = .05});

  final Widget child;
  final double angle;

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 720),
      builder: (context, t, child) {
        final s = spring(t);
        return Opacity(
          opacity: (t * 5).clamp(0, 1),
          child: Transform.translate(
            offset: Offset(0, -46 * (1 - s)),
            child: Transform.rotate(
              angle: angle * (1 - s),
              child: Transform.scale(scale: 1 + .06 * (1 - s), child: child),
            ),
          ),
        );
      },
      child: child,
    );
  }
}
