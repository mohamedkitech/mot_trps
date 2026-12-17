import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/dashboard/annonce/brouillon.dart';
import 'package:trips/dashboard/recherche/voiture.dart';
import 'package:trips/papier/champs.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/billets.dart';

/// Le billet qui s'imprime pendant qu'on répond. Ce qui manque reste en
/// pointillés, avec le nom de ce qu'on attend.
class BilletVivant extends StatefulWidget {
  const BilletVivant(this.brouillon, {super.key});

  final Brouillon brouillon;

  @override
  State<BilletVivant> createState() => _BilletVivantState();
}

class _BilletVivantState extends State<BilletVivant>
    with SingleTickerProviderStateMixin {
  late final _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    value: 1,
  );

  @override
  void initState() {
    super.initState();
    widget.brouillon.addListener(_print);
  }

  @override
  void dispose() {
    widget.brouillon.removeListener(_print);
    _shake.dispose();
    super.dispose();
  }

  /// La machine tremble un peu à chaque réponse imprimée.
  void _print() {
    if (mounted && !reduceMotion(context)) _shake.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: 'Aperçu de votre billet',
    child: Stack(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 9, 14, 0),
          child: ClipRect(
            clipper: const _SousLaFente(),
            child: AnimatedBuilder(
              animation: _shake,
              builder: (context, child) => Transform.translate(
                offset: Offset(
                  0,
                  -4 + math.sin(_shake.value * 22) * 3 * (1 - _shake.value),
                ),
                child: child,
              ),
              child: RepaintBoundary(
                child: ListenableBuilder(
                  listenable: widget.brouillon,
                  builder: (context, _) => _ticket(context),
                ),
              ),
            ),
          ),
        ),
        const Positioned(top: 0, left: 0, right: 0, child: FenteBillet()),
      ],
    ),
  );

  Widget _ticket(BuildContext context) {
    final b = widget.brouillon;
    final plate = b.plaque.text.trim();
    final name = b.nom.text.trim();
    final price = b.prixSaisi;
    final preferences = b.preferences;
    return PaperTicket(
      compact: true,
      stubColor: TripsColors.sageMist,
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Reponse(
                      b.heure == null ? null : PaperHeure.texte(b.heure!),
                      attente: 'Heure',
                      style: TripsType.display(46, height: 1, width: 82),
                    ),
                    const SizedBox(height: 6),
                    Reponse(
                      b.date == null ? null : majuscule(jourRelatif(b.date)),
                      attente: 'Date du départ',
                      style: const TextStyle(
                        color: TripsColors.tomatoDark,
                        fontSize: 16,
                        height: 1.25,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              PaperTag(
                b.paiement == Brouillon.comptant ? 'Comptant' : 'En ligne',
                tone: b.paiement == Brouillon.comptant
                    ? TagTone.sage
                    : TagTone.kraft,
                icon: b.paiement == Brouillon.comptant
                    ? Icons.payments_outlined
                    : Icons.credit_card_rounded,
                hole: false,
              ),
            ],
          ),
          const SizedBox(height: 20),
          _route(b),
          const SizedBox(height: 20),
          VoitureDessinee(
            // Sans couleur choisie, celle du kraft, comme sur la carte.
            couleur: b.voiture == null
                ? null
                : b.couleur.isEmpty
                ? 'beige'
                : b.couleur,
            bagages: !b.aucunBagage,
            hauteur: 104,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Reponse(
                  name.isEmpty ? null : name,
                  attente: 'Voiture',
                  style: const TextStyle(
                    color: TripsColors.ink,
                    fontSize: 16,
                    height: 1.3,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Reponse(
                plate.isEmpty ? null : plate,
                attente: 'Plaque',
                style: TripsType.data(14.5, color: TripsColors.inkSoft),
              ),
            ],
          ),
          if (preferences.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final text in preferences)
                  PaperTag(text, tone: TagTone.paper, hole: false),
              ],
            ),
          ],
        ],
      ),
      stub: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Reponse(
                  price == null ? null : montant(price),
                  attente: 'Prix',
                  style: TripsType.display(32, height: 1, width: 86),
                ),
                const SizedBox(height: 4),
                const Text(
                  'par place',
                  style: TextStyle(color: TripsColors.inkSoft, fontSize: 14.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: b.voiture == null
                ? const Reponse(
                    null,
                    attente: 'Places',
                    style: TextStyle(fontSize: 16, height: 1.3),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Sieges(
                        key: ValueKey(b.places),
                        prises: 0,
                        total: b.places,
                        taille: b.places > 5 ? 19 : 25,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        pluriel(b.places, 'place'),
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _route(Brouillon b) {
    Widget stop(
      String city,
      String? place,
      String cityHint,
      String placeHint,
    ) => SizedBox(
      height: 56,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Reponse(
            city.isEmpty ? null : city,
            attente: cityHint,
            style: TripsType.display(26, height: 1.1, width: 88),
          ),
          const SizedBox(height: 3),
          Reponse(
            place,
            attente: placeHint,
            style: const TextStyle(
              color: TripsColors.muted,
              fontSize: 14,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
    return CustomPaint(
      painter: PaperPainter((canvas, size) {
        const top = Offset(10, 15);
        final bottom = Offset(10, size.height - 41);
        final path = Path()
          ..moveTo(top.dx, top.dy)
          ..quadraticBezierTo(
            4,
            (top.dy + bottom.dy) / 2,
            bottom.dx,
            bottom.dy,
          );
        final ready = b.villeDepart.isNotEmpty && b.villeArrivee.isNotEmpty;
        final pen = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round
          ..color = ready
              ? TripsColors.tomato
              : TripsColors.ink.withValues(alpha: .35);
        for (final metric in path.computeMetrics()) {
          final dash = ready ? metric.length : 5.0;
          for (var at = 0.0; at < metric.length; at += dash + 6) {
            canvas.drawPath(metric.extractPath(at, at + dash), pen);
          }
        }
        paintPin(
          canvas,
          top,
          radius: 7,
          color: b.villeDepart.isEmpty ? TripsColors.line : TripsColors.sageMid,
        );
        paintPin(
          canvas,
          bottom,
          radius: 7,
          color: b.villeArrivee.isEmpty ? TripsColors.line : TripsColors.tomato,
        );
      }, signature: (b.villeDepart, b.villeArrivee)),
      child: Padding(
        padding: const EdgeInsets.only(left: 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            stop(
              b.villeDepart,
              b.lieuDepart,
              'Ville de départ',
              'Point de rendez-vous',
            ),
            const SizedBox(height: 10),
            stop(
              b.villeArrivee,
              b.lieuArrivee,
              'Ville d’arrivée',
              'Point d’arrivée',
            ),
          ],
        ),
      ),
    );
  }
}

/// La fente de la machine d'où sort le billet.
class FenteBillet extends StatelessWidget {
  const FenteBillet({super.key});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 20,
    child: CustomPaint(
      size: Size.infinite,
      painter: PaperPainter(peindreFente, signature: 'fente'),
    ),
  );
}

void peindreFente(Canvas canvas, Size size) {
  PaperPen(canvas)
      .rect(Offset.zero & size, TripsColors.moss, radius: 6, lift: 5, seed: 3);
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTRB(10, size.height / 2 - 1, size.width - 10, size.height - 4),
      const Radius.circular(4),
    ),
    Paint()..color = TripsColors.night,
  );
}

class _SousLaFente extends CustomClipper<Rect> {
  const _SousLaFente();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-40, 4, size.width + 40, size.height + 60);

  @override
  bool shouldReclip(_SousLaFente oldClipper) => false;
}

/// Une réponse. Vide : son nom sur une ligne pointillée. Donnée : elle
/// s'imprime de gauche à droite.
class Reponse extends StatelessWidget {
  const Reponse(
    this.texte, {
    super.key,
    required this.attente,
    required this.style,
  });

  final String? texte;
  final String attente;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final size = style.fontSize ?? 16;
    final text = texte;
    if (text == null) {
      return Semantics(
        label: '$attente : à remplir',
        excludeSemantics: true,
        child: CustomPaint(
          painter: const _Vide(),
          child: SizedBox(
            height: size * (style.height ?? 1.3),
            child: Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Align(
                alignment: Alignment.bottomLeft,
                widthFactor: 1,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    attente,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: TripsColors.muted,
                      fontSize: math.min(15, math.max(13, size * .5)),
                      height: 1,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return TweenAnimationBuilder<double>(
      key: ValueKey(text),
      tween: Tween(begin: 0, end: 1),
      duration: reduceMotion(context)
          ? Duration.zero
          : Duration(milliseconds: (260 + text.length * 22).clamp(260, 700)),
      builder: (context, t, child) => CustomPaint(
        foregroundPainter: _Tete(t),
        child: ClipRect(clipper: _Imprime(t), child: child),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      ),
    );
  }
}

class _Vide extends CustomPainter {
  const _Vide();

  @override
  void paint(Canvas canvas, Size size) => paintCutLine(
    canvas,
    [Offset(0, size.height), Offset(size.width, size.height)],
    width: 1.6,
    dash: 5,
    gap: 4,
    opacity: .45,
  );

  @override
  bool shouldRepaint(_Vide oldDelegate) => false;
}

class _Imprime extends CustomClipper<Rect> {
  const _Imprime(this.t);

  final double t;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-2, -6, (size.width + 4) * t, size.height + 6);

  @override
  bool shouldReclip(_Imprime old) => old.t != t;
}

/// La tête d'impression, visible seulement pendant qu'elle passe.
class _Tete extends CustomPainter {
  const _Tete(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    if (t >= 1) return;
    canvas.drawRect(
      Rect.fromLTWH((size.width + 4) * t, 0, 3, size.height),
      Paint()..color = TripsColors.tomato,
    );
  }

  @override
  bool shouldRepaint(_Tete old) => old.t != t;
}

/// Version repliée, pour les petits écrans : l'essentiel sur une languette.
class BilletReplie extends StatefulWidget {
  const BilletReplie(this.brouillon, {super.key});

  final Brouillon brouillon;

  @override
  State<BilletReplie> createState() => _BilletReplieState();
}

class _BilletReplieState extends State<BilletReplie> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final duration = reduceMotion(context)
        ? Duration.zero
        : TripsDurations.medium;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: _open,
          child: PaperSheet(
            seed: 6,
            padding: const EdgeInsets.fromLTRB(18, 13, 10, 13),
            onTap: () => setState(() => _open = !_open),
            child: Row(
              children: [
                const Icon(Icons.confirmation_number_outlined, size: 24),
                const SizedBox(width: 13),
                Expanded(
                  child: ListenableBuilder(
                    listenable: widget.brouillon,
                    builder: (context, _) {
                      final b = widget.brouillon;
                      final detail = [
                        if (b.date != null) jourRelatif(b.date),
                        if (b.heure != null) PaperHeure.texte(b.heure!),
                        if (b.prixSaisi case final price?) montant(price),
                      ].join(', ');
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            b.villeDepart.isEmpty && b.villeArrivee.isEmpty
                                ? 'Votre billet'
                                : '${b.villeDepart.isEmpty ? '…' : b.villeDepart}'
                                      ' → '
                                      '${b.villeArrivee.isEmpty ? '…' : b.villeArrivee}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TripsType.display(20, height: 1.15),
                          ),
                          Text(
                            detail.isEmpty
                                ? 'Il s’imprime à mesure que vous répondez'
                                : majuscule(detail),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: TripsColors.inkSoft,
                              fontSize: 14.5,
                              height: 1.35,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                AnimatedRotation(
                  turns: _open ? .5 : 0,
                  duration: duration,
                  child: const Padding(
                    padding: EdgeInsets.all(8),
                    child: Icon(Icons.expand_more_rounded),
                  ),
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: duration,
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _open
              ? Padding(
                  padding: const EdgeInsets.only(top: 14, bottom: 10),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: BilletVivant(widget.brouillon),
                    ),
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}
