import 'package:material_ui/material_ui.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/papier/scenes.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/navigation.dart';

class LegalSection {
  const LegalSection({
    required this.title,
    required this.body,
    this.bullets = const [],
  });

  final String title;
  final String body;
  final List<String> bullets;
}

/// Un texte à lire : le sommaire à gauche, la feuille à droite.
class LegalPage extends StatefulWidget {
  const LegalPage({
    super.key,
    required this.route,
    required this.title,
    required this.updatedAt,
    required this.introduction,
    required this.sections,
  });

  final String route;
  final String title;
  final String updatedAt;
  final String introduction;
  final List<LegalSection> sections;

  @override
  State<LegalPage> createState() => _LegalPageState();
}

class _LegalPageState extends State<LegalPage> {
  static const _indexWidth = 290.0;

  late final _keys = [for (final _ in widget.sections) GlobalKey()];
  final _current = ValueNotifier(0);
  ScrollPosition? _position;
  bool _measuring = false;

  int get _minutes {
    final words = [
      widget.introduction,
      for (final section in widget.sections) ...[
        section.title,
        section.body,
        ...section.bullets,
      ],
    ].join(' ').split(RegExp(r'\s+')).length;
    return (words / 200).ceil();
  }

  void _attach(ScrollPosition? position) {
    if (position == _position) return;
    _position?.removeListener(_follow);
    _position = position?..addListener(_follow);
  }

  @override
  void dispose() {
    _position?.removeListener(_follow);
    _current.dispose();
    super.dispose();
  }

  /// La section lue est la dernière dont le titre a passé le haut de l'écran.
  /// On mesure après la mise en page : pendant la notification, les positions
  /// sont encore celles de l'image précédente.
  void _follow() {
    if (_measuring) return;
    _measuring = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measuring = false;
      if (mounted) _measure();
    });
  }

  void _measure() {
    final line = MediaQuery.sizeOf(context).height * .38;
    var current = 0;
    for (final (i, key) in _keys.indexed) {
      final box = key.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.hasSize) continue;
      if (box.localToGlobal(Offset.zero).dy <= line) current = i;
    }
    _current.value = current;
  }

  void _goTo(int index) {
    final target = _keys[index].currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      alignment: .12,
      duration: reduceMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 650),
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) => PagePapier(
    route: widget.route,
    nom: widget.title,
    publique: true,
    entete: EnTetePage(
      titre: widget.title,
      texte: widget.introduction,
      decor: Decor.regles,
      avant: Text(
        'Mis à jour le ${widget.updatedAt} · $_minutes min de lecture',
        style: TripsType.data(13.5),
      ),
    ),
    children: [
      Builder(
        builder: (context) {
          _attach(Scrollable.maybeOf(context)?.position);
          return LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 900) return _buildText();
              return Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: _indexWidth + 44),
                    child: _buildText(),
                  ),
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: _indexWidth,
                    child: _Suiveur(
                      position: _position,
                      child: _Sommaire(
                        sections: widget.sections,
                        current: _current,
                        onSelected: _goTo,
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    ],
  );

  Widget _buildText() => GrandeFeuille(
    child: LargeurTexte(
      child: SelectionArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, section) in widget.sections.indexed) ...[
              if (i > 0)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 26),
                  child: CutDivider(scissors: false),
                ),
              _Section(key: _keys[i], section: section),
            ],
            const SizedBox(height: 36),
            Align(
              alignment: Alignment.centerLeft,
              child: PaperButton(
                label: 'Nous poser une question',
                tone: PaperTone.sage,
                icon: Icons.mail_outline_rounded,
                onPressed: () => allerA(context, '/contact'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Section extends StatelessWidget {
  const _Section({super.key, required this.section});

  final LegalSection section;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: 17, height: 1.62);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            section.title,
            style: TripsType.display(30, height: 1.08),
          ),
        ),
        const SizedBox(height: 14),
        Text(section.body, style: style),
        for (final bullet in section.bullets)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 10, right: 14),
                  child: CustomPaint(
                    size: Size(11, 11),
                    painter: PaperPainter(_chute, signature: 'chute'),
                  ),
                ),
                Expanded(child: Text(bullet, style: style)),
              ],
            ),
          ),
      ],
    );
  }

  /// La puce : une petite chute de papier tomate.
  static void _chute(Canvas canvas, Size size) => canvas.drawPath(
    Path()
      ..moveTo(0, size.height * .12)
      ..lineTo(size.width, 0)
      ..lineTo(size.width * .78, size.height)
      ..close(),
    Paint()..color = TripsColors.tomato,
  );
}

/// Garde son enfant en vue pendant que la colonne voisine défile.
class _Suiveur extends StatelessWidget {
  const _Suiveur({required this.position, required this.child});

  final ScrollPosition? position;
  final Widget child;

  @override
  Widget build(BuildContext context) => switch (position) {
    final position? => Flow(
      delegate: _SuiveurDelegate(position, context),
      clipBehavior: Clip.none,
      children: [child],
    ),
    null => Align(alignment: Alignment.topLeft, child: child),
  };
}

class _SuiveurDelegate extends FlowDelegate {
  _SuiveurDelegate(this.position, this.anchor) : super(repaint: position);

  final ScrollPosition position;
  final BuildContext anchor;

  /// Sous l'en-tête, avec un peu d'air.
  static const _top = 104.0;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      BoxConstraints.tightFor(width: constraints.maxWidth);

  @override
  void paintChildren(FlowPaintingContext context) {
    final box = anchor.findRenderObject();
    var shift = 0.0;
    if (box is RenderBox && box.attached) {
      final room = context.size.height - (context.getChildSize(0)?.height ?? 0);
      final top = box.localToGlobal(Offset.zero).dy;
      shift = (_top - top).clamp(0.0, room < 0 ? 0.0 : room);
    }
    context.paintChild(0, transform: Matrix4.translationValues(0, shift, 0));
  }

  @override
  bool shouldRepaint(_SuiveurDelegate oldDelegate) =>
      position != oldDelegate.position;
}

class _Sommaire extends StatelessWidget {
  const _Sommaire({
    required this.sections,
    required this.current,
    required this.onSelected,
  });

  final List<LegalSection> sections;
  final ValueNotifier<int> current;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: current,
    builder: (context, selected, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, section) in sections.indexed)
          Semantics(
            button: true,
            selected: i == selected,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onSelected(i),
                child: AnimatedPadding(
                  duration: TripsDurations.medium,
                  curve: Curves.easeOutCubic,
                  padding: EdgeInsets.only(left: i == selected ? 12 : 0),
                  child: CustomPaint(
                    painter: i == selected
                        ? PaperPainter(_languette, signature: i)
                        : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      child: Text(
                        section.title,
                        style: TextStyle(
                          fontSize: 16,
                          height: 1.25,
                          fontWeight: i == selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: TripsColors.ink,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  static void _languette(Canvas canvas, Size size) => paintPaper(
    canvas,
    cutPaperPath(Offset.zero & size, wobble: 1.2, seed: 7),
    TripsColors.card,
    lift: 3,
  );
}
