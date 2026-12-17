import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';

/// Les prochains jours, un bloc de feuillets par jour. Choisir un jour arrache
/// son feuillet.
class Ephemeride extends StatefulWidget {
  const Ephemeride({
    super.key,
    required this.comptes,
    required this.choisi,
    required this.onChoisir,
  });

  /// Nombre de trajets de chaque jour, à minuit.
  final Map<DateTime, int> comptes;
  final DateTime? choisi;

  /// Reçoit `null` quand on touche le jour déjà choisi.
  final ValueChanged<DateTime?> onChoisir;

  static const jours = 14;
  static const hauteur = 146.0;

  @override
  State<Ephemeride> createState() => _EphemerideState();
}

class _EphemerideState extends State<Ephemeride> {
  final _scroll = ScrollController();
  double _step = 96;

  List<DateTime> get _days {
    final today = DateUtils.dateOnly(DateTime.now());
    final days = {
      for (var i = 0; i < Ephemeride.jours; i++)
        DateUtils.addDaysToDate(today, i),
      // Plus loin, seulement les jours où quelqu'un part.
      for (final day in widget.comptes.keys)
        if (!day.isBefore(today)) day,
      if (widget.choisi case final day? when !day.isBefore(today)) day,
    };
    return days.toList()..sort();
  }

  @override
  void didUpdateWidget(Ephemeride old) {
    super.didUpdateWidget(old);
    if (widget.choisi != null && widget.choisi != old.choisi) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
    }
  }

  /// Amène le jour choisi dans la vue quand il vient d'ailleurs.
  void _reveal() {
    final day = widget.choisi;
    if (!mounted || day == null || !_scroll.hasClients) return;
    final at = _days.indexOf(day) * _step;
    final position = _scroll.position;
    if (at >= position.pixels &&
        at + _step <= position.pixels + position.viewportDimension) {
      return;
    }
    position.animateTo(
      (at - position.viewportDimension / 2 + _step / 2).clamp(
        0,
        position.maxScrollExtent,
      ),
      duration: TripsDurations.slow,
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final days = _days;
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 11.0;
        final width = constraints.maxWidth;
        // Sur grand écran, deux semaines tiennent exactement.
        final leaf = width > 1060
            ? (width - gap * (Ephemeride.jours - 1)) / Ephemeride.jours
            : 84.0;
        _step = leaf + gap;
        return SizedBox(
          height: Ephemeride.hauteur + 16,
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(
              scrollbars: false,
              dragDevices: PointerDeviceKind.values.toSet(),
            ),
            child: ListView.separated(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              padding: const EdgeInsets.only(top: 2, bottom: 14),
              itemCount: days.length,
              separatorBuilder: (_, _) => const SizedBox(width: gap),
              itemBuilder: (context, i) {
                final day = days[i];
                final selected = day == widget.choisi;
                return SizedBox(
                  width: leaf,
                  child: _Feuillet(
                    key: ValueKey(day),
                    jour: day,
                    compte: widget.comptes[day] ?? 0,
                    choisi: selected,
                    seed: i,
                    onTap: () => widget.onChoisir(selected ? null : day),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _Feuillet extends StatefulWidget {
  const _Feuillet({
    super.key,
    required this.jour,
    required this.compte,
    required this.choisi,
    required this.seed,
    required this.onTap,
  });

  final DateTime jour;
  final int compte;
  final bool choisi;
  final int seed;
  final VoidCallback onTap;

  @override
  State<_Feuillet> createState() => _FeuilletState();
}

class _FeuilletState extends State<_Feuillet>
    with SingleTickerProviderStateMixin {
  late final _tear = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 820),
    reverseDuration: const Duration(milliseconds: 260),
    value: widget.choisi ? 1 : 0,
  );
  bool _hovered = false;

  @override
  void didUpdateWidget(_Feuillet old) {
    super.didUpdateWidget(old);
    if (old.choisi == widget.choisi) return;
    if (reduceMotion(context)) {
      _tear.value = widget.choisi ? 1 : 0;
    } else if (widget.choisi) {
      _tear.forward(from: 0);
    } else {
      _tear.reverse();
    }
  }

  @override
  void dispose() {
    _tear.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = majuscule(jourRelatif(widget.jour));
    final count = widget.compte == 0
        ? 'aucun trajet'
        : pluriel(widget.compte, 'trajet');
    return Semantics(
      button: true,
      selected: widget.choisi,
      label: '$name, $count',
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
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: _hovered && !widget.choisi ? 1 : 0),
            duration: TripsDurations.medium,
            curve: Curves.easeOutBack,
            builder: (context, lift, _) => CustomPaint(
              size: Size.infinite,
              painter: PaperPainter(
                repaint: _tear,
                signature: (widget.compte, widget.choisi, lift),
                (canvas, size) => _paint(canvas, size, lift),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _write(
    Canvas canvas,
    String text,
    TextStyle style,
    double y,
    double width,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      maxLines: 1,
    )..layout(maxWidth: 200);
    final scale = math.min(1.0, (width - 8) / painter.width);
    canvas
      ..save()
      ..translate(width / 2 - painter.width * scale / 2, y)
      ..scale(scale);
    painter
      ..paint(canvas, Offset.zero)
      ..dispose();
    canvas.restore();
  }

  void _page(Canvas canvas, Size size, {required bool chosen}) {
    final today = DateUtils.dateOnly(DateTime.now());
    final away = DateUtils.dateOnly(widget.jour).difference(today).inHours;
    final weekday = away < 12
        ? 'auj.'
        : away < 36
        ? 'demain'
        : dateCourte(widget.jour).split(' ').first;
    final empty = widget.compte == 0;
    final ink = chosen ? TripsColors.card : TripsColors.ink;
    final soft = chosen
        ? TripsColors.card
        : empty
        ? TripsColors.muted
        : TripsColors.tomatoDark;
    final width = size.width;
    _write(
      canvas,
      weekday,
      TextStyle(
        fontFamily: TripsType.family,
        color: ink,
        fontSize: 15,
        height: 1.1,
        fontWeight: FontWeight.w600,
      ),
      29,
      width,
    );
    _write(
      canvas,
      '${widget.jour.day}',
      TripsType.display(50, color: ink, height: 1, width: 80),
      47,
      width,
    );
    _write(
      canvas,
      empty ? 'aucun' : pluriel(widget.compte, 'trajet'),
      TextStyle(
        fontFamily: TripsType.family,
        color: soft,
        fontSize: 14.5,
        height: 1.1,
        fontWeight: empty ? FontWeight.w500 : FontWeight.w700,
      ),
      108,
      width,
    );
  }

  void _paint(Canvas canvas, Size size, double lift) {
    final t = _tear.value;
    final forward = _tear.status != AnimationStatus.reverse;
    final pen = PaperPen(canvas);
    final sheet = Offset.zero & size;
    Path cut(Rect rect, int seed) => cutPaperPath(
      rect,
      borderRadius: BorderRadius.circular(4),
      seed: seed + widget.seed,
      wobble: 1,
    );

    // L'épaisseur du bloc.
    pen
      ..piece(cut(sheet.translate(2, 4), 3), TripsColors.line, lift: 3)
      ..piece(cut(sheet.translate(1, 2), 5), TripsColors.lineSoft, lift: 1);

    // Dessous, le feuillet du jour choisi.
    if (t > 0) {
      pen.piece(cut(sheet, 7), TripsColors.tomato, lift: 1);
      _page(canvas, size, chosen: true);
    }

    // Dessus, celui qu'on arrache : le coin droit lâche d'abord.
    final pull = Curves.easeInCubic.transform(interval(t, .08, 1));
    final opacity = forward ? 1 - interval(t, .62, 1) : 1 - t;
    if (opacity > 0) {
      canvas.save();
      if (opacity < 1) {
        canvas.saveLayer(
          sheet.inflate(120),
          Paint()..color = Color.fromRGBO(0, 0, 0, opacity),
        );
      }
      if (forward && t > 0) {
        final loose = smooth(interval(t, 0, .3));
        canvas
          ..translate(0, 22)
          ..translate(-10 * pull, 96 * pull)
          ..rotate(.1 * loose + .5 * pull)
          ..translate(0, -22);
      } else if (lift > 0) {
        // Au survol, le bas du feuillet se soulève.
        canvas
          ..translate(0, 22)
          ..rotate(.035 * lift)
          ..translate(0, -22);
      }
      final page = cut(sheet, 7);
      final torn = t == 0
          ? page
          : Path.combine(
              PathOperation.difference,
              page,
              Path()..addRect(Rect.fromLTWH(-9, -9, size.width + 18, 32)),
            );
      pen.piece(
        torn,
        widget.compte == 0 ? TripsColors.paper : TripsColors.card,
        lift: 1.2 + 4 * lift + 9 * interval(t, 0, .5),
      );
      _page(canvas, size, chosen: false);
      if (opacity < 1) canvas.restore();
      canvas.restore();
    }

    // La reliure, et ses deux agrafes.
    pen.rect(
      Rect.fromLTWH(-1, -1, size.width + 2, 22),
      t > .5 ? TripsColors.tomatoDark : TripsColors.moss,
      radius: 3,
      lift: 2,
      seed: widget.seed,
    );
    _write(
      canvas,
      dateCourte(widget.jour).split(' ').last,
      const TextStyle(
        fontFamily: TripsType.family,
        color: TripsColors.card,
        fontSize: 13,
        height: 1.1,
        fontWeight: FontWeight.w600,
      ),
      3,
      size.width - 22,
    );
    for (final x in [9.0, size.width - 9]) {
      canvas.drawCircle(
        Offset(x, 10),
        2.6,
        Paint()..color = TripsColors.ink.withValues(alpha: .45),
      );
    }
  }
}
