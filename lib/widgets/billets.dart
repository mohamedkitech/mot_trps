import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/espace_membre.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/defilement.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/membre.dart';
import 'package:trips/widgets/trips_motion.dart';

/// Les voyages, imprimés sur des billets : l'offre qu'on peut réserver, le
/// billet du passager et la feuille de route du conducteur.

const largeurBilletCompact = 640.0;

// -----------------------------------------------------------------------------
// Petites pièces communes
// -----------------------------------------------------------------------------

/// Un siège par place : occupé, une silhouette y est assise ; libre, il reste
/// en pointillés.
class Sieges extends StatelessWidget {
  const Sieges({
    super.key,
    required this.prises,
    required this.total,
    this.taille = 26,
    this.encre = TripsColors.ink,
  });

  final int prises;
  final int total;
  final double taille;
  final Color encre;

  @override
  Widget build(BuildContext context) {
    final free = math.max(0, total - prises);
    return Semantics(
      label: free == 0
          ? 'Complet'
          : '${pluriel(free, 'place libre', plusieurs: 'places libres')} sur $total',
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: reduceMotion(context)
            ? Duration.zero
            : Duration(milliseconds: 420 + 110 * total),
        builder: (context, t, _) => Wrap(
          spacing: taille * .18,
          runSpacing: taille * .22,
          children: [
            for (var i = 0; i < total; i++)
              CustomPaint(
                size: Size(taille, taille * 1.12),
                painter: _SiegePainter(
                  occupe: i < prises,
                  entree: spring(
                    interval(t, i / (total + 2), (i + 3) / (total + 2)),
                  ),
                  encre: encre,
                  seed: i,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SiegePainter extends CustomPainter {
  const _SiegePainter({
    required this.occupe,
    required this.entree,
    required this.encre,
    required this.seed,
  });

  final bool occupe;
  final double entree;
  final Color encre;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    if (entree <= .02) return;
    final s = size.width / 26 * entree;
    canvas
      ..save()
      ..translate(size.width / 2, size.height)
      ..scale(s);
    final pen = PaperPen(canvas);
    // Dossier et assise, vus de face.
    final back = RRect.fromRectAndCorners(
      const Rect.fromLTRB(-10, -22, 10, -5),
      topLeft: const Radius.circular(7),
      topRight: const Radius.circular(7),
      bottomLeft: const Radius.circular(2),
      bottomRight: const Radius.circular(2),
    );
    final cushion = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-12, -8, 12, 0),
      const Radius.circular(3),
    );
    if (occupe) {
      pen
        ..piece(Path()..addRRect(back), TripsColors.tomato, lift: 1.6)
        ..circle(const Offset(0, -21), 5.6, TripsColors.ink, lift: 1.4)
        ..piece(
          Path()
            ..moveTo(-7.5, -5)
            ..quadraticBezierTo(-7.5, -15, 0, -15)
            ..quadraticBezierTo(7.5, -15, 7.5, -5)
            ..close(),
          TripsColors.kraft,
          lift: 1,
        )
        ..piece(Path()..addRRect(cushion), TripsColors.tomatoDark, lift: 1.4);
    } else {
      final line = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = encre.withValues(alpha: .55);
      for (final shape in [back, cushion]) {
        for (final metric in (Path()..addRRect(shape)).computeMetrics()) {
          for (var at = 0.0; at < metric.length; at += 5.6) {
            canvas.drawPath(metric.extractPath(at, at + 3.2), line);
          }
        }
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SiegePainter old) =>
      old.occupe != occupe || old.entree != entree || old.encre != encre;
}

/// La route d'un trajet en cours : la voiture y roule sans s'arrêter.
class RouteVivante extends StatefulWidget {
  const RouteVivante({super.key, this.hauteur = 64, this.passagers = 1});

  final double hauteur;
  final int passagers;

  @override
  State<RouteVivante> createState() => _RouteVivanteState();
}

class _RouteVivanteState extends State<RouteVivante>
    with SingleTickerProviderStateMixin {
  late final _drive = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 9),
  );
  final _car = CarSprites();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _drive.value = .5;
    } else if (!_drive.isAnimating) {
      _drive.repeat();
    }
  }

  @override
  void dispose() {
    _drive.dispose();
    _car.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ratio = spriteRatio(context);
    return Semantics(
      label: 'Trajet en cours',
      child: RepaintBoundary(
        child: SizedBox(
          height: widget.hauteur,
          width: double.infinity,
          child: CustomPaint(
            painter: PaperPainter(repaint: _drive, (canvas, size) {
              final ground = size.height * .74;
              final s = size.height / 190;
              final t = _drive.value;
              canvas
                ..save()
                ..clipRect(Offset.zero & size);
              // Les arbres défilent plus lentement que les pointillés.
              for (var i = 0; i < 8; i++) {
                final x =
                    size.width * 1.2 -
                    (i * size.width / 5 + t * size.width * 1.6) %
                        (size.width * 1.6) +
                    size.width * .1;
                canvas
                  ..save()
                  ..translate(x, ground)
                  ..scale(s * (i.isEven ? .5 : .38));
                PaperPen(canvas)
                  ..rect(
                    const Rect.fromLTRB(-5, -46, 5, 2),
                    TripsColors.kraftDark,
                    lift: 0,
                  )
                  ..circle(
                    const Offset(0, -86),
                    46,
                    i.isEven ? TripsColors.sage : TripsColors.sageMid,
                    lift: 0,
                  );
                canvas.restore();
              }
              canvas.drawRect(
                Rect.fromLTRB(0, ground, size.width, size.height),
                Paint()..color = TripsColors.forest,
              );
              final dash = Paint()
                ..color = TripsColors.paper
                ..strokeWidth = 2.4;
              final y = (ground + size.height) / 2 + 2;
              const step = 30.0;
              final shift = (t * size.width * 3) % step;
              for (var x = -shift; x < size.width; x += step) {
                canvas.drawLine(Offset(x, y), Offset(x + step * .5, y), dash);
              }
              canvas
                ..translate(size.width * .44, ground + size.height * .07)
                ..scale(s);
              _car.paint(
                canvas,
                scale: s * ratio,
                roll: t * size.width * 3 / s,
                bounce: math.sin(t * math.pi * 60) * 1.6,
                passengers: math.min(3, widget.passagers),
              );
              canvas.restore();
            }),
          ),
        ),
      ),
    );
  }
}

/// L'heure en grand, le jour en petit.
class HeureDepart extends StatelessWidget {
  const HeureDepart({
    super.key,
    required this.heure,
    required this.jour,
    this.taille = 42,
    this.encre = TripsColors.ink,
    this.encreJour = TripsColors.tomatoDark,
  });

  final String heure;
  final String jour;
  final double taille;
  final Color encre;
  final Color encreJour;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        heure,
        style: TripsType.display(taille, color: encre, height: 1, width: 82),
      ),
      const SizedBox(height: 4),
      Text(
        majuscule(jour),
        style: TextStyle(
          color: encreJour,
          fontSize: 15,
          height: 1.25,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );
}

Widget _pointilles(BuildContext context) => const Padding(
  padding: EdgeInsets.symmetric(vertical: 16),
  child: SizedBox(
    height: 2,
    width: double.infinity,
    child: CustomPaint(painter: _Pointilles()),
  ),
);

class _Pointilles extends CustomPainter {
  const _Pointilles();

  @override
  void paint(Canvas canvas, Size size) => paintCutLine(canvas, [
    Offset(0, size.height / 2),
    Offset(size.width, size.height / 2),
  ], opacity: .3);

  @override
  bool shouldRepaint(_Pointilles oldDelegate) => false;
}

// -----------------------------------------------------------------------------
// Une offre
// -----------------------------------------------------------------------------

/// Un trajet proposé par un conducteur, avec sa souche à réserver.
class BilletOffre extends StatelessWidget {
  const BilletOffre(
    this.trajet, {
    super.key,
    required this.onReserver,
    this.onDetails,
    this.places = 1,
    this.enCours = false,
  });

  final Trajet trajet;

  /// `null` quand la réservation est impossible.
  final VoidCallback? onReserver;
  final VoidCallback? onDetails;

  /// Places demandées : le total s'affiche au-delà d'une.
  final int places;

  /// Une réservation est en train de partir.
  final bool enCours;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < largeurBilletCompact;
      final mine = EspaceMembre.instance.estLeMien(trajet);
      final booked = EspaceMembre.instance.billets.any(
        (resa) => resa.trajetId == trajet.id && resa.active,
      );
      final free = trajet.placesLibres;
      final tags = [
        if (booked)
          const PaperTag(
            'Déjà réservé',
            tone: TagTone.solidSage,
            icon: Icons.check_rounded,
            hole: false,
          ),
        PaperTag(
          trajet.paiementEnLigne ? 'En ligne' : 'Comptant',
          tone: trajet.paiementEnLigne ? TagTone.kraft : TagTone.sage,
          icon: trajet.paiementEnLigne
              ? Icons.credit_card_rounded
              : Icons.payments_outlined,
          hole: false,
        ),
        for (final preference in trajet.preferences.take(compact ? 2 : 4))
          PaperTag(preference, tone: TagTone.paper, hole: false),
      ];
      final route = RouteThread(
        from: trajet.villeDepart,
        to: trajet.villeArrivee,
        fromDetail: trajet.lieuDepart,
        toDetail: trajet.lieuArrivee,
        size: compact ? 22 : 25,
      );
      final when = HeureDepart(
        heure: trajet.heure,
        jour: jourRelatif(trajet.departLe),
        taille: compact ? 36 : 42,
      );
      final car = [
        trajet.voiture,
        if (trajet.couleur.isNotEmpty) trajet.couleur.toLowerCase(),
      ].join(' ');
      final driver = LigneMembre(
        id: trajet.conducteurId,
        role: 'Conducteur',
        secours: trajet.conducteurEmail,
        detail: EspaceMembre.instance.visiteur ? profilApresConnexion : null,
      );
      final body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (compact) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: when),
                tags.first,
              ],
            ),
            const SizedBox(height: 16),
            route,
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 148, child: when),
                Expanded(child: route),
              ],
            ),
          _pointilles(context),
          if (compact)
            driver
          else
            Row(
              children: [
                Expanded(child: driver),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    car,
                    textAlign: TextAlign.end,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: TripsColors.inkSoft,
                      fontSize: 14.5,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          if (compact) ...[
            const SizedBox(height: 12),
            Text(
              car,
              style: const TextStyle(
                color: TripsColors.inkSoft,
                fontSize: 14.5,
              ),
            ),
          ],
          if (tags.length > (compact ? 1 : 0)) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: compact ? tags.skip(1).toList() : tags,
            ),
          ],
        ],
      );
      final price = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: nombre(trajet.prix),
                  style: TripsType.display(compact ? 36 : 40, height: 1),
                ),
                TextSpan(
                  text: ' FCFA',
                  style: TripsType.display(17, height: 1),
                ),
              ],
            ),
          ),
          const SizedBox(height: 3),
          Text(
            places > 1
                ? 'par place, ${nombre(trajet.prix * places)} pour $places'
                : 'par place',
            style: const TextStyle(
              color: TripsColors.inkSoft,
              fontSize: 14,
              height: 1.3,
            ),
          ),
        ],
      );
      final seats = Column(
        crossAxisAlignment: compact
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Sieges(
            prises: trajet.placesPrises,
            total: trajet.placesTotal,
            taille: trajet.placesTotal > 5 ? 20 : 25,
          ),
          const SizedBox(height: 7),
          Text(
            free == 0
                ? 'Complet'
                : pluriel(free, 'place libre', plusieurs: 'places libres'),
            style: const TextStyle(
              color: TripsColors.ink,
              fontSize: 14,
              height: 1.3,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      );
      final action = mine
          ? const Text(
              'C’est votre trajet',
              style: TextStyle(
                color: TripsColors.inkSoft,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            )
          : PaperButton(
              label: booked ? 'Réserver encore' : 'Réserver',
              expanded: true,
              tone: booked ? PaperTone.paper : PaperTone.tomato,
              loading: enCours,
              onPressed: free < places ? null : onReserver,
            );
      return RepaintBoundary(
        child: HoverLift(
          showShadow: false,
          child: PaperTicket(
            compact: compact,
            onTap: onDetails,
            stubExtent: 218,
            stubColor: TripsColors.sageMist,
            padding: EdgeInsets.all(compact ? 18 : 24),
            body: body,
            stub: compact
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: price),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Align(
                              alignment: Alignment.topRight,
                              child: seats,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      action,
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      price,
                      const SizedBox(height: 16),
                      seats,
                      const Spacer(),
                      const SizedBox(height: 16),
                      action,
                    ],
                  ),
          ),
        ),
      );
    },
  );
}

// -----------------------------------------------------------------------------
// Le billet du passager
// -----------------------------------------------------------------------------

/// Une place réservée. [actions] : écrire, noter, voir le détail.
class BilletPassager extends StatelessWidget {
  const BilletPassager(
    this.resa, {
    super.key,
    this.actions = const [],
    this.souche,
  });

  final Resa resa;
  final List<Widget> actions;

  /// Remplace le bas de la souche, par exemple par un bouton.
  final Widget? souche;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < largeurBilletCompact;
      final trip = EspaceMembre.instance.trajetDe(resa.trajetId);
      final rolling = resa.active && (trip?.enRoute ?? false);
      final upcoming = resa.active && !rolling;
      final stubColor = resa.annulee
          ? TripsColors.kraftSoft
          : resa.terminee
          ? TripsColors.paper
          : TripsColors.tomato;
      final onStub = stubColor == TripsColors.tomato
          ? TripsColors.card
          : TripsColors.ink;
      final route = RouteThread(
        from: resa.villeDepart,
        to: resa.villeArrivee,
        fromDetail: resa.lieuDepart,
        toDetail: resa.lieuArrivee,
        size: compact ? 22 : 25,
      );
      final when = HeureDepart(
        heure: resa.heure,
        jour: jourRelatif(resa.departLe),
        taille: compact ? 36 : 42,
      );
      final Widget? status = rolling
          ? const PaperTag('En route', tone: TagTone.solidTomato, hole: false)
          : upcoming && resa.departLe != null && !resa.heurePassee
          ? PaperTag(dansCombien(resa.departLe!), tone: TagTone.tomato)
          : upcoming
          ? PaperTag(
              // Au-delà d'une heure de retard, le départ n'est plus imminent.
              resa.departLe != null &&
                      DateTime.now().difference(resa.departLe!).inHours >= 1
                  ? 'Départ dépassé'
                  : 'Départ imminent',
              tone: TagTone.tomato,
            )
          : null;
      final body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (compact) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: when),
                ?status,
              ],
            ),
            const SizedBox(height: 16),
            route,
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 148, child: when),
                Expanded(child: route),
                ?status,
              ],
            ),
          if (rolling) ...[
            const SizedBox(height: 16),
            RouteVivante(passagers: math.min(3, trip?.placesPrises ?? 1)),
          ],
          if (resa.annulee) ...[
            const SizedBox(height: 16),
            Text(
              resa.motifAnnulation.isEmpty
                  ? '${resa.annulePar}.'
                  : '${resa.annulePar} : ${resa.motifAnnulation}',
              style: const TextStyle(
                color: TripsColors.tomatoDark,
                fontSize: 15.5,
                height: 1.4,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          _pointilles(context),
          LigneMembre(
            id: resa.conducteurId,
            role: 'Conducteur',
            secours: resa.conducteurEmail,
          ),
          if (trip != null) ...[
            const SizedBox(height: 12),
            Text(
              [
                trip.voiture,
                if (trip.couleur.isNotEmpty) trip.couleur.toLowerCase(),
                if (trip.immatriculation.isNotEmpty) trip.immatriculation,
              ].join(', '),
              style: const TextStyle(
                color: TripsColors.inkSoft,
                fontSize: 15,
                height: 1.35,
              ),
            ),
          ],
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 18),
            Wrap(spacing: 12, runSpacing: 12, children: actions),
          ],
        ],
      );
      Widget line(String label, String value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              color: onStub.withValues(alpha: .86),
              fontSize: 13.5,
              height: 1.3,
            ),
          ),
          Text(
            value,
            style: TripsType.display(compact ? 21 : 24, color: onStub),
          ),
        ],
      );
      final details = [
        line('Billet', resa.numero),
        line('Places', '${resa.places}'),
        line('Total', resa.total > 0 ? montant(resa.total) : 'À voir'),
      ];
      return RepaintBoundary(
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            HoverLift(
              showShadow: false,
              child: PaperTicket(
                compact: compact,
                stubExtent: 206,
                stubColor: stubColor,
                padding: EdgeInsets.all(compact ? 18 : 24),
                body: body,
                stub: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (compact)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: details,
                      )
                    else
                      for (final (i, detail) in details.indexed) ...[
                        if (i > 0) const SizedBox(height: 13),
                        detail,
                      ],
                    if (souche != null) ...[
                      const SizedBox(height: 16),
                      souche!,
                    ],
                  ],
                ),
              ),
            ),
            if (!resa.active)
              Positioned(
                right: compact ? 16 : 150,
                top: compact ? 58 : null,
                bottom: compact ? null : 26,
                child: IgnorePointer(
                  child: PaperStamp(
                    resa.annulee ? 'ANNULÉ' : 'ARRIVÉ',
                    size: compact ? 20 : 25,
                    color: resa.annulee
                        ? TripsColors.kraftDark
                        : TripsColors.tomato,
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

// -----------------------------------------------------------------------------
// La feuille de route du conducteur
// -----------------------------------------------------------------------------

/// Un trajet publié, vu par son conducteur : qui monte, combien de places
/// restent, et l'action du moment.
class FeuilleDeRoute extends StatelessWidget {
  const FeuilleDeRoute(
    this.trajet, {
    super.key,
    this.actions = const [],
    this.detail,
  });

  final Trajet trajet;
  final List<Widget> actions;

  /// Contenu en plus sous les passagers.
  final Widget? detail;

  static TagTone toneDe(EtatTrajet etat) => switch (etat) {
    EtatTrajet.ouvert => TagTone.sage,
    EtatTrajet.complet => TagTone.solidSage,
    EtatTrajet.cloture => TagTone.forest,
    EtatTrajet.enRoute => TagTone.solidTomato,
    EtatTrajet.termine => TagTone.paper,
    EtatTrajet.suspendu => TagTone.kraft,
    EtatTrajet.annule => TagTone.tomato,
  };

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 530;
      final riders = EspaceMembre.instance.passagersDe(trajet.id);
      final rolling = trajet.etat == EtatTrajet.enRoute;
      final seats = riders.fold(0, (sum, resa) => sum + resa.places);
      final earned = riders.fold<num>(0, (sum, resa) => sum + resa.total);
      final head = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: HeureDepart(
              heure: trajet.heure,
              jour: jourRelatif(trajet.departLe),
              taille: compact ? 36 : 42,
            ),
          ),
          PaperTag(trajet.etat.label, tone: toneDe(trajet.etat), hole: false),
        ],
      );
      final route = RouteThread(
        from: trajet.villeDepart,
        to: trajet.villeArrivee,
        fromDetail: trajet.lieuDepart,
        toDetail: trajet.lieuArrivee,
        size: compact ? 22 : 25,
      );
      final load = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Sieges(
            prises: trajet.placesPrises,
            total: trajet.placesTotal,
            taille: trajet.placesTotal > 6 ? 22 : 30,
          ),
          const SizedBox(height: 10),
          Text(
            trajet.placesPrises == 0
                ? 'Personne à bord pour l’instant'
                : '${pluriel(trajet.placesPrises, 'place réservée', plusieurs: 'places réservées')} '
                      'sur ${trajet.placesTotal}',
            style: const TextStyle(
              color: TripsColors.ink,
              fontSize: 15.5,
              height: 1.35,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            seats > 0 && earned > 0
                ? '${montant(earned)} à partager, ${montant(trajet.prix)} la place'
                : '${montant(trajet.prix)} la place',
            style: const TextStyle(
              color: TripsColors.muted,
              fontSize: 14.5,
              height: 1.4,
            ),
          ),
        ],
      );
      return RepaintBoundary(
        child: HoverLift(
          showShadow: false,
          child: PaperSheet(
            seed: trajet.id.hashCode % 23,
            padding: EdgeInsets.all(compact ? 18 : 26),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                head,
                const SizedBox(height: 18),
                if (compact) ...[
                  route,
                  const SizedBox(height: 22),
                  load,
                ] else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 6, child: route),
                      const SizedBox(width: 26),
                      Expanded(flex: 5, child: load),
                    ],
                  ),
                if (rolling) ...[
                  const SizedBox(height: 20),
                  RouteVivante(passagers: math.min(3, trajet.placesPrises)),
                ],
                if (riders.isNotEmpty) ...[
                  _pointilles(context),
                  Wrap(
                    spacing: 26,
                    runSpacing: 14,
                    children: [
                      for (final resa in riders)
                        SizedBox(
                          width: compact
                              ? double.infinity
                              : math.min(290, constraints.maxWidth * .42),
                          child: LigneMembre(
                            id: resa.passagerId,
                            role: 'Passager',
                            secours: resa.passagerEmail,
                            detail: pluriel(resa.places, 'place'),
                          ),
                        ),
                    ],
                  ),
                ],
                ?detail,
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  Wrap(spacing: 12, runSpacing: 12, children: actions),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
}
