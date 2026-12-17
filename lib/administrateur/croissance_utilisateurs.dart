import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/defilement.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';

enum PeriodeCroissance {
  semaine('7 jours', 7, 'd'),
  mois('30 jours', 30, 'd'),
  annee('12 mois', 12, 'm');

  const PeriodeCroissance(this.libelle, this.nombre, this.unite);

  final String libelle;
  final int nombre;
  final String unite;

  bool get parMois => unite == 'm';
}

/// Nombre d'utilisateurs à la fin d'un jour ou d'un mois.
class PointCroissance {
  const PointCroissance({
    required this.debut,
    required this.total,
    required this.nouveaux,
  });

  final DateTime debut;
  final int total;
  final int nouveaux;
}

/// Calcule la croissance à partir des dates d'inscription.
///
/// Les comptes sans date (`null`) sont comptés dans le total de départ : ils
/// existent, mais on ne peut pas dire quand ils sont arrivés.
List<PointCroissance> calculerCroissance(
  List<DateTime?> inscriptions,
  PeriodeCroissance periode,
  DateTime maintenant,
) {
  final starts = [
    for (var i = periode.nombre - 1; i >= 0; i--)
      periode.parMois
          ? DateTime(maintenant.year, maintenant.month - i)
          : DateTime(maintenant.year, maintenant.month, maintenant.day - i),
  ];
  var total = inscriptions
      .where((date) => date == null || date.isBefore(starts.first))
      .length;
  final points = <PointCroissance>[];
  for (var i = 0; i < starts.length; i++) {
    final end = i + 1 < starts.length ? starts[i + 1] : null;
    final added = inscriptions
        .where(
          (date) =>
              date != null &&
              !date.isBefore(starts[i]) &&
              (end == null || date.isBefore(end)),
        )
        .length;
    total += added;
    points.add(
      PointCroissance(debut: starts[i], total: total, nouveaux: added),
    );
  }
  return points;
}

/// Graduations rondes de 0 à [max] inclus, quatre intervalles au plus.
List<int> graduations(int max) {
  final top = math.max(1, max);
  var step = 1;
  while (step * 4 < top) {
    final power = math.pow(10, (math.log(step) / math.ln10 + 1e-9).floor());
    step = switch (step ~/ power) {
      1 => step * 2,
      2 => step ~/ 2 * 5,
      _ => step * 2,
    };
  }
  return [for (var value = 0; value < top + step; value += step) value];
}

/// L'augmentation du nombre d'utilisateurs : une colline de papier que la
/// voiture gravit. Elle s'arrête au point survolé.
class CroissanceUtilisateurs extends StatefulWidget {
  const CroissanceUtilisateurs({required this.inscriptions, super.key});

  final List<DateTime?> inscriptions;

  @override
  State<CroissanceUtilisateurs> createState() => _CroissanceUtilisateursState();
}

class _CroissanceUtilisateursState extends State<CroissanceUtilisateurs>
    with TickerProviderStateMixin {
  PeriodeCroissance _period = PeriodeCroissance.annee;
  bool _table = false;
  int? _aimed;
  final _car = CarSprites();

  /// La colline sort de terre.
  late final _rise = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  /// Position de la voiture, de 0 (premier point) à 1 (dernier).
  late final _drive = AnimationController(vsync: this);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _rise.value = 1;
      _drive.value = 1;
    } else if (_rise.isDismissed) {
      _start();
    }
  }

  void _start() {
    _rise.forward(from: 0);
    _drive.value = 0;
    _drive.animateTo(
      1,
      duration: const Duration(milliseconds: 1900),
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  void dispose() {
    _rise.dispose();
    _drive.dispose();
    _car.dispose();
    super.dispose();
  }

  void _choose(PeriodeCroissance period) {
    setState(() {
      _period = period;
      _aimed = null;
    });
    if (!reduceMotion(context)) _start();
  }

  void _aim(int? index, int count) {
    if (index == _aimed) return;
    setState(() => _aimed = index);
    final target = index == null ? 1.0 : index / (count - 1);
    if (reduceMotion(context)) {
      _drive.value = target;
      return;
    }
    _drive.animateTo(
      target,
      duration: Duration(
        milliseconds: 260 + (900 * (target - _drive.value).abs()).round(),
      ),
      curve: Curves.easeOutCubic,
    );
  }

  String _label(PointCroissance point) => _period.parMois
      ? majuscule(moisAnnee(point.debut))
      : dateLongue(point.debut);

  @override
  Widget build(BuildContext context) {
    final points = calculerCroissance(
      widget.inscriptions,
      _period,
      DateTime.now(),
    );
    final added = points.fold(0, (sum, point) => sum + point.nouveaux);
    final before = points.last.total - added;
    final undated = widget.inscriptions.where((date) => date == null).length;
    final growth = before > 0
        ? ', soit +${(added * 100 / before).toStringAsFixed(0)} %'
        : '';
    final shown = points[_aimed ?? points.length - 1];
    return GrandeFeuille(
      seed: 21,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TitreBloc(
            'La communauté grandit',
            texte:
                '${pluriel(added, 'nouveau compte', plusieurs: 'nouveaux comptes')} sur '
                '${_period.libelle}$growth.',
            action: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final period in PeriodeCroissance.values)
                  PaperChoice(
                    label: period.libelle,
                    selected: period == _period,
                    onTap: () => _choose(period),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          if (_table)
            _Tableau(points: points, label: _label)
          else ...[
            Semantics(
              liveRegion: _aimed != null,
              child: Wrap(
                spacing: 14,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.end,
                children: [
                  Text(
                    nombre(shown.total),
                    style: TripsType.display(58, height: 1),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: Text(
                      '${shown.total > 1 ? 'utilisateurs' : 'utilisateur'} · '
                      '${_label(shown)}'
                      '${shown.nouveaux > 0 ? ' · +${shown.nouveaux}' : ''}',
                      style: const TextStyle(
                        color: TripsColors.inkSoft,
                        fontSize: 15.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            _buildChart(points),
          ],
          const SizedBox(height: 16),
          Wrap(
            spacing: 20,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              CutLink(
                label: _table ? 'Voir la colline' : 'Voir les chiffres',
                onTap: () => setState(() {
                  _table = !_table;
                  _aimed = null;
                }),
              ),
              if (undated > 0)
                Text(
                  '${pluriel(undated, 'compte', plusieurs: 'comptes')} sans date '
                  'd’inscription, compté${undated > 1 ? 's' : ''} dès le '
                  'départ.',
                  style: const TextStyle(
                    color: TripsColors.muted,
                    fontSize: 13.5,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildChart(List<PointCroissance> points) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 560;
      final ticks = graduations(points.map((p) => p.total).reduce(math.max));
      final plot = Rect.fromLTRB(
        44,
        compact ? 40 : 56,
        constraints.maxWidth - (compact ? 22 : 40),
        (compact ? 270 : 350) - 34,
      );
      int at(Offset position) =>
          ((position.dx - plot.left) / plot.width * (points.length - 1))
              .round()
              .clamp(0, points.length - 1);
      return Semantics(
        image: true,
        label:
            'Courbe du nombre d’utilisateurs sur ${_period.libelle}, de '
            '${points.first.total} à ${points.last.total}.',
        child: MouseRegion(
          onHover: (event) => _aim(at(event.localPosition), points.length),
          onExit: (_) => _aim(null, points.length),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (details) =>
                _aim(at(details.localPosition), points.length),
            onHorizontalDragUpdate: (details) =>
                _aim(at(details.localPosition), points.length),
            onHorizontalDragEnd: (_) => _aim(null, points.length),
            child: SizedBox(
              height: plot.bottom + 34,
              child: CustomPaint(
                painter: _Colline(
                  points: points,
                  period: _period,
                  plot: plot,
                  ticks: ticks,
                  aimed: _aimed,
                  rise: _rise,
                  drive: _drive,
                  car: _car,
                  ratio: spriteRatio(context),
                  compact: compact,
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _Colline extends CustomPainter {
  _Colline({
    required this.points,
    required this.period,
    required this.plot,
    required this.ticks,
    required this.aimed,
    required this.rise,
    required this.drive,
    required this.car,
    required this.ratio,
    required this.compact,
  }) : super(repaint: Listenable.merge([rise, drive]));

  final List<PointCroissance> points;
  final PeriodeCroissance period;
  final Rect plot;
  final List<int> ticks;
  final int? aimed;
  final Animation<double> rise;
  final Animation<double> drive;
  final CarSprites car;
  final double ratio;
  final bool compact;

  static const _months = [
    'janv.',
    'févr.',
    'mars',
    'avr.',
    'mai',
    'juin',
    'juil.',
    'août',
    'sept.',
    'oct.',
    'nov.',
    'déc.',
  ];

  void _text(
    Canvas canvas,
    String text,
    Offset anchor, {
    double align = .5,
    Color color = TripsColors.muted,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TripsType.data(12.5, color: color),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, anchor.translate(-painter.width * align, 0));
    painter.dispose();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final grown = Curves.easeOutBack.transform(rise.value);
    final top = ticks.last;
    Offset at(int i) => Offset(
      plot.left + plot.width * i / (points.length - 1),
      plot.bottom - plot.height * points[i].total / top * grown,
    );
    // Hauteur de la route à n'importe quelle abscisse.
    double road(double x) {
      final t = ((x - plot.left) / plot.width * (points.length - 1)).clamp(
        0.0,
        points.length - 1.0,
      );
      final i = math.min(t.floor(), points.length - 2);
      return at(i).dy + (at(i + 1).dy - at(i).dy) * (t - i);
    }

    // Graduations.
    for (final tick in ticks) {
      final y = plot.bottom - plot.height * tick / top;
      canvas.drawLine(
        Offset(plot.left, y),
        Offset(plot.right, y),
        Paint()
          ..color = TripsColors.lineSoft
          ..strokeWidth = 1,
      );
      _text(canvas, nombre(tick), Offset(plot.left - 10, y - 9), align: 1);
    }

    // La colline.
    final hill = Path()..moveTo(plot.left, plot.bottom);
    for (var i = 0; i < points.length; i++) {
      hill.lineTo(at(i).dx, at(i).dy);
    }
    hill
      ..lineTo(plot.right, plot.bottom)
      ..close();
    paintPaper(canvas, hill, TripsColors.sage, lift: 5);

    // Le fil rouge : la route suivie, au ras du papier.
    final line = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < points.length; i++) {
      line.lineTo(at(i).dx, at(i).dy);
    }
    canvas.drawPath(
      line,
      Paint()
        ..color = TripsColors.forest
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 3,
    );

    // Dates, une sur deux ou plus selon la place.
    final room = compact ? 62.0 : 78.0;
    final every = math.max(
      1,
      (room / (plot.width / (points.length - 1))).ceil(),
    );
    for (var i = points.length - 1; i >= 0; i -= every) {
      final date = points[i].debut;
      _text(
        canvas,
        period.parMois
            ? _months[date.month - 1]
            : '${date.day} ${_months[date.month - 1]}',
        Offset(at(i).dx, plot.bottom + 12),
        align: i == points.length - 1 && compact ? .8 : .5,
      );
    }

    // Le point visé.
    if (aimed case final i? when i < points.length) {
      final p = at(i);
      paintCutLine(canvas, [p, Offset(p.dx, plot.bottom)], width: 1.6);
    }

    // La voiture, posée sur la pente.
    final x = plot.left + plot.width * drive.value;
    final s = compact ? .25 : .34;
    final half = 62 * s;
    final back = Offset(x - half, road(x - half));
    final front = Offset(x + half, road(x + half));
    canvas
      ..save()
      ..translate(x, math.min(road(x), (back.dy + front.dy) / 2))
      ..rotate(math.atan2(front.dy - back.dy, front.dx - back.dx))
      ..translate(0, -2)
      ..scale(s);
    car.paint(canvas, scale: s * ratio, roll: x / s, bounce: 0, passengers: 4);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Colline oldDelegate) => true;
}

/// Les mêmes chiffres, à lire ou à copier.
class _Tableau extends StatelessWidget {
  const _Tableau({required this.points, required this.label});

  final List<PointCroissance> points;
  final String Function(PointCroissance point) label;

  @override
  Widget build(BuildContext context) => SelectionArea(
    child: Table(
      columnWidths: const {
        0: FlexColumnWidth(2),
        1: FlexColumnWidth(),
        2: FlexColumnWidth(),
      },
      border: const TableBorder(
        horizontalInside: BorderSide(color: TripsColors.lineSoft),
      ),
      children: [
        _row('Période', 'Arrivées', 'Total', header: true),
        for (final point in points.reversed)
          _row(label(point), nombre(point.nouveaux), nombre(point.total)),
      ],
    ),
  );

  TableRow _row(String a, String b, String c, {bool header = false}) {
    Widget cell(String text, {bool right = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
      child: Text(
        text,
        textAlign: right ? TextAlign.end : TextAlign.start,
        style: TextStyle(
          fontSize: 15,
          color: header ? TripsColors.muted : TripsColors.ink,
          fontWeight: header ? FontWeight.w600 : FontWeight.w500,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
    return TableRow(
      children: [cell(a), cell(b, right: true), cell(c, right: true)],
    );
  }
}

/// Sept jours d'activité en bandes de papier.
class SemainePapier extends StatefulWidget {
  const SemainePapier({
    super.key,
    required this.titre,
    required this.dates,
    required this.nom,
    required this.noms,
    this.couleur = TripsColors.sage,
    this.onTap,
  });

  final String titre;
  final List<DateTime?> dates;
  final String nom;
  final String noms;
  final Color couleur;
  final VoidCallback? onTap;

  @override
  State<SemainePapier> createState() => _SemainePapierState();
}

class _SemainePapierState extends State<SemainePapier>
    with SingleTickerProviderStateMixin {
  late final _rise = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );
  int? _aimed;

  static const _days = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _rise.value = 1;
    } else if (_rise.isDismissed) {
      _rise.forward();
    }
  }

  @override
  void dispose() {
    _rise.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final days = [
      for (var i = 6; i >= 0; i--) DateTime(now.year, now.month, now.day - i),
    ];
    final counts = [
      for (final day in days)
        widget.dates
            .where(
              (date) =>
                  date != null &&
                  date.year == day.year &&
                  date.month == day.month &&
                  date.day == day.day,
            )
            .length,
    ];
    final total = counts.fold(0, (sum, count) => sum + count);
    final aimed = _aimed;
    return PaperSheet(
      seed: widget.titre.length,
      padding: const EdgeInsets.fromLTRB(26, 24, 26, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.titre, style: TripsType.display(25, height: 1.05)),
          const SizedBox(height: 6),
          Text(
            aimed == null
                ? '${pluriel(total, widget.nom, plusieurs: widget.noms)} en sept jours'
                : '${majuscule(dateLongue(days[aimed]))} : '
                      '${pluriel(counts[aimed], widget.nom, plusieurs: widget.noms)}',
            style: const TextStyle(color: TripsColors.inkSoft, fontSize: 15),
          ),
          const SizedBox(height: 16),
          Semantics(
            image: true,
            label: [
              for (final (i, count) in counts.indexed)
                '${dateLongue(days[i])} : $count',
            ].join(', '),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final slot = constraints.maxWidth / 7;
                int at(Offset p) => (p.dx ~/ slot).clamp(0, 6);
                return MouseRegion(
                  onHover: (event) =>
                      setState(() => _aimed = at(event.localPosition)),
                  onExit: (_) => setState(() => _aimed = null),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (details) =>
                        setState(() => _aimed = at(details.localPosition)),
                    child: SizedBox(
                      height: 168,
                      child: CustomPaint(
                        painter: PaperPainter(
                          (canvas, size) =>
                              _paint(canvas, size, days, counts, aimed),
                          repaint: _rise,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          if (widget.onTap != null) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: CutLink(label: 'Ouvrir le registre', onTap: widget.onTap!),
            ),
          ],
        ],
      ),
    );
  }

  void _paint(
    Canvas canvas,
    Size size,
    List<DateTime> days,
    List<int> counts,
    int? aimed,
  ) {
    void write(String text, double x, double y, {bool strong = false}) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: TripsType.data(
            12.5,
            color: strong ? TripsColors.ink : TripsColors.muted,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(canvas, Offset(x - painter.width / 2, y));
      painter.dispose();
    }

    final slot = size.width / 7;
    final base = size.height - 26;
    final highest = math.max(1, counts.reduce(math.max));
    final bar = math.min(slot - 10, 46.0);
    canvas.drawLine(
      Offset(0, base),
      Offset(size.width, base),
      Paint()
        ..color = TripsColors.line
        ..strokeWidth = 1,
    );
    for (final (i, count) in counts.indexed) {
      final x = slot * (i + .5);
      write(
        _days[days[i].weekday - 1],
        x,
        base + 8,
        strong: i == 6 || i == aimed,
      );
      if (count == 0) continue;
      final t = spring(interval(_rise.value, i * .07, .5 + i * .07));
      final height = (base - 24) * count / highest * t;
      if (height < 1) continue;
      PaperPen(canvas).piece(
        cutPaperPath(
          Rect.fromLTRB(x - bar / 2, base - height, x + bar / 2, base),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
          wobble: 1.4,
          seed: 4 + i,
        ),
        i == aimed ? TripsColors.forest : widget.couleur,
        lift: i == aimed ? 5 : 3,
      );
      if (count == highest || i == aimed) {
        write('$count', x, base - height - 20, strong: true);
      }
    }
  }
}
