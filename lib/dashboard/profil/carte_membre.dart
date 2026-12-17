import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/page.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';

/// La carte de membre : un badge de papier pendu à son cordon. Il s'incline
/// vers le pointeur et son ombre le suit.
class CarteMembre extends StatefulWidget {
  const CarteMembre({
    super.key,
    required this.nom,
    required this.ville,
    required this.depuis,
    required this.roles,
    required this.verifie,
    required this.note,
    required this.avis,
    required this.conduits,
    required this.voyages,
    this.photo = '',
  });

  final String nom;
  final String ville;
  final DateTime? depuis;
  final List<(String, IconData)> roles;
  final bool verifie;
  final double note;
  final int avis;

  /// `null` tant que la liste n'est pas lue.
  final int? conduits;
  final int? voyages;

  /// Adresse d'une photo, vide s'il n'y en a pas.
  final String photo;

  @override
  State<CarteMembre> createState() => _CarteMembreState();
}

class _CarteMembreState extends State<CarteMembre>
    with SingleTickerProviderStateMixin {
  // 1 : le badge vient d'être lâché. 0 : il est immobile.
  late final _swing = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );
  Offset _tilt = Offset.zero;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    reduceMotion(context) ? _swing.value = 1 : _swing.forward();
  }

  @override
  void dispose() {
    _swing.dispose();
    super.dispose();
  }

  void _follow(Offset local, Size size) {
    if (reduceMotion(context) || size.isEmpty) return;
    setState(
      () => _tilt = Offset(
        (local.dx / size.width * 2 - 1).clamp(-1, 1),
        (local.dy / size.height * 2 - 1).clamp(-1, 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => MouseRegion(
      onHover: (event) {
        final box = context.findRenderObject();
        if (box is RenderBox) {
          _follow(box.globalToLocal(event.position), box.size);
        }
      },
      onExit: (_) => setState(() => _tilt = Offset.zero),
      child: TweenAnimationBuilder<Offset>(
        tween: Tween(end: _tilt),
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
        builder: (context, tilt, _) => AnimatedBuilder(
          animation: _swing,
          builder: (context, _) {
            final t = _swing.value;
            final swing = math.sin(t * math.pi * 5) * math.pow(1 - t, 2) * .055;
            return Transform(
              alignment: Alignment.topCenter,
              transform: Matrix4.identity()
                ..setEntry(3, 2, .0007)
                ..rotateZ(swing - .008 + tilt.dx * .006)
                ..rotateX(-tilt.dy * .075)
                ..rotateY(tilt.dx * .1),
              child: _badge(constraints.maxWidth < 520, tilt),
            );
          },
        ),
      ),
    ),
  );

  Widget _badge(bool compact, Offset tilt) => Stack(
    clipBehavior: Clip.none,
    children: [
      PaperSheet(
        padding: EdgeInsets.zero,
        seed: 23,
        // La lumière reste en haut à gauche : l'ombre fuit le pointeur.
        shadows: [
          const BoxShadow(
            color: Color(0x2B1C2216),
            blurRadius: 3,
            offset: Offset(1, 2),
          ),
          BoxShadow(
            color: const Color(0x331C2216),
            blurRadius: 26,
            offset: Offset(9 - tilt.dx * 9, 17 - tilt.dy * 8),
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _Bandeau(),
            Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? 18 : 30,
                compact ? 20 : 28,
                compact ? 18 : 30,
                0,
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Portrait(
                        nom: widget.nom,
                        photo: widget.photo,
                        width: compact ? 98 : 152,
                      ),
                      SizedBox(width: compact ? 18 : 28),
                      Expanded(child: _identity(compact)),
                    ],
                  ),
                  if (widget.verifie)
                    Positioned(
                      right: 0,
                      bottom: compact ? -8 : -14,
                      child: PaperStamp(
                        'Vérifié',
                        size: compact ? 19 : 27,
                        angle: -.16,
                        animate: true,
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 18 : 30,
                vertical: compact ? 12 : 16,
              ),
              child: const CutDivider(),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? 18 : 30,
                0,
                compact ? 18 : 30,
                compact ? 20 : 26,
              ),
              child: _figures(compact),
            ),
          ],
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        top: -38,
        height: 64,
        child: ExcludeSemantics(
          child: CustomPaint(
            painter: PaperPainter((canvas, size) {
              final pen = PaperPen(canvas);
              final x = size.width / 2;
              pen
                ..poly(
                  [
                    Offset(x - 34, 0),
                    Offset(x - 12, 0),
                    Offset(x + 8, 64),
                    Offset(x - 13, 64),
                  ],
                  TripsColors.tomatoDark,
                  lift: 3,
                )
                ..poly(
                  [
                    Offset(x + 12, 0),
                    Offset(x + 34, 0),
                    Offset(x + 13, 64),
                    Offset(x - 8, 64),
                  ],
                  TripsColors.tomato,
                  lift: 4,
                  seed: 4,
                );
            }, signature: 'cordon'),
          ),
        ),
      ),
    ],
  );

  Widget _identity(bool compact) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        widget.nom,
        style: TripsType.display(compact ? 31 : 46, height: .98),
      ),
      SizedBox(height: compact ? 8 : 12),
      for (final line in [
        widget.ville.isEmpty ? 'Ville non renseignée' : widget.ville,
        if (widget.depuis case final depuis?)
          'Membre depuis ${moisAnnee(depuis)}',
      ])
        Text(
          line,
          style: TextStyle(
            color: TripsColors.inkSoft,
            fontSize: compact ? 15 : 17,
            height: 1.45,
          ),
        ),
      SizedBox(height: compact ? 12 : 16),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (label, icon) in widget.roles) PaperTag(label, icon: icon),
        ],
      ),
      // Place du tampon, pour qu'il ne couvre jamais un texte.
      if (widget.verifie) SizedBox(height: compact ? 46 : 56),
    ],
  );

  Widget _figures(bool compact) {
    Widget figure(String value, String label, {Widget? extra}) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(value, style: TripsType.display(compact ? 24 : 30, height: 1)),
            if (extra != null) ...[const SizedBox(width: 8), extra],
          ],
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(
            color: TripsColors.muted,
            fontSize: 13.5,
            height: 1.3,
          ),
        ),
      ],
    );
    final drives = widget.conduits, rides = widget.voyages;
    return Wrap(
      spacing: compact ? 22 : 38,
      runSpacing: 14,
      children: [
        if (widget.avis > 0)
          figure(
            noteSur5(widget.note),
            'sur ${widget.avis} avis',
            extra: compact
                ? const Icon(
                    Icons.star_rounded,
                    color: TripsColors.tomato,
                    size: 22,
                  )
                : PaperStars(widget.note),
          )
        else
          figure('Pas encore de note', 'Elle vient avec le premier avis reçu'),
        if (drives != null && drives > 0)
          figure('$drives', drives > 1 ? 'trajets publiés' : 'trajet publié'),
        if (rides != null && rides > 0)
          figure('$rides', rides > 1 ? 'voyages réservés' : 'voyage réservé'),
      ],
    );
  }
}

class _Bandeau extends StatelessWidget {
  const _Bandeau();

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 58,
    child: CustomPaint(
      painter: PaperPainter((canvas, size) {
        final pen = PaperPen(canvas);
        // La fente du cordon, au milieu du bord.
        pen.hole(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(size.width / 2, 24),
              width: 58,
              height: 11,
            ),
            const Radius.circular(6),
          ).toPath(),
          TripsColors.sageMid,
        );
      }, signature: 'fente'),
      child: const Padding(
        padding: EdgeInsets.fromLTRB(22, 16, 22, 0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TripsLogo(size: 24),
            Text(
              'Carte de membre',
              style: TextStyle(
                color: TripsColors.muted,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

extension on RRect {
  Path toPath() => Path()..addRRect(this);
}

class _Portrait extends StatelessWidget {
  const _Portrait({
    required this.nom,
    required this.photo,
    required this.width,
  });

  final String nom;
  final String photo;
  final double width;

  @override
  Widget build(BuildContext context) {
    final drawn = CustomPaint(
      size: Size(width, width * 1.2),
      painter: PaperPainter(_silhouette, signature: width),
    );
    return Semantics(
      label: 'Portrait de $nom',
      image: true,
      child: Transform.rotate(
        angle: -.025,
        child: DecoratedBox(
          decoration: const PaperBox(
            color: TripsColors.card,
            boxShadow: TripsShadows.card,
            seed: 8,
          ),
          child: Padding(
            padding: EdgeInsets.all(width * .05),
            child: SizedBox(
              width: width,
              height: width * 1.2,
              child: photo.isEmpty
                  ? drawn
                  : Image.network(
                      photo,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => drawn,
                    ),
            ),
          ),
        ),
      ),
    );
  }

  /// Un buste découpé, dans les mêmes papiers que les passants du décor.
  static void _silhouette(Canvas canvas, Size size) {
    final s = size.width / 150;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..scale(s);
    final pen = PaperPen(canvas)
      ..rect(
        const Rect.fromLTWH(-4, -4, 160, 190),
        TripsColors.sageLight,
        lift: 0,
      )
      ..circle(const Offset(112, 46), 25, TripsColors.card, lift: 3)
      ..piece(
        smoothClosedPath(const [
          Offset(-20, 130),
          Offset(30, 104),
          Offset(80, 122),
          Offset(130, 98),
          Offset(180, 120),
          Offset(180, 210),
          Offset(-20, 210),
        ]),
        TripsColors.sage,
      );
    const skin = Color(0xFF57432C);
    pen
      ..rect(const Rect.fromLTWH(62, 92, 26, 40), skin, radius: 8, lift: 2)
      ..piece(
        smoothClosedPath(const [
          Offset(12, 196),
          Offset(20, 142),
          Offset(54, 124),
          Offset(75, 132),
          Offset(96, 124),
          Offset(130, 142),
          Offset(138, 196),
        ]),
        TripsColors.tomato,
        lift: 6,
      )
      ..poly(
        const [Offset(58, 124), Offset(75, 150), Offset(92, 124)],
        TripsColors.card,
        lift: 2,
      )
      ..rect(const Rect.fromLTWH(64, 92, 22, 40), skin, radius: 10, lift: 1)
      ..circle(const Offset(75, 66), 39, TripsColors.forest, lift: 4, seed: 5)
      ..circle(const Offset(75, 78), 30, skin, lift: 2, seed: 3);
    canvas.restore();
  }
}
