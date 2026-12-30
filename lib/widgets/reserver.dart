import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/apres_connexion.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/recherche_en_attente.dart';
import 'package:trips/controller/reservation_service.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/dashboard/app_drawer.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/defilement.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/billets.dart';
import 'package:trips/widgets/connexion_requise.dart';
import 'package:trips/widgets/embarquement.dart';
import 'package:trips/widgets/membre.dart';
import 'package:trips/widgets/navigation.dart';
import 'package:trips/widgets/verification_requise.dart';
import 'package:trips/widgets/voyageurs.dart';

/// Réserver une place : on choisit combien, on confirme, et le billet se
/// détache. Renvoie `true` si la réservation est faite.
Future<bool> reserverTrajet(
  BuildContext context,
  Trajet trajet, {
  int places = 1,
}) async {
  if (!TripsSession.instance.signedIn) {
    await demanderConnexion(
      context,
      titre: 'Connectez-vous pour réserver',
      texte:
          '${trajet.route}, ${trajet.quand}. Une fois connecté, vous '
          'retrouvez ce trajet et vous choisissez vos places.',
      suite: RechercheInterrompue(
        RechercheEnAttente(
          depart: trajet.villeDepart,
          arrivee: trajet.villeArrivee,
          places: places,
        ),
        trajetId: trajet.id,
      ),
    );
    return false;
  }
  // La carte d'identité du passager doit être vérifiée par l'équipe.
  if (!await exigerVerification(context, conducteur: false) ||
      !context.mounted) {
    return false;
  }
  final ticket = await montrerFeuille<(String, int)>(
    context,
    label: 'la réservation',
    largeur: 560,
    builder: (_) => _FeuilleReservation(trajet, places: places),
  );
  if (ticket == null) return false;
  if (!context.mounted) return true;
  final open = await montrerFeuille<bool>(
    context,
    label: 'le billet',
    largeur: 520,
    ruban: false,
    couleur: TripsColors.sageMist,
    builder: (context) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _BilletEmis(trajet: trajet, numero: ticket.$1, places: ticket.$2),
        const SizedBox(height: 22),
        Text(
          'Bon voyage, ${TripsSession.instance.firstName}.',
          textAlign: TextAlign.center,
          style: TripsType.display(34, height: 1.04),
        ),
        const SizedBox(height: 10),
        Text(
          'Votre place est gardée. Vous pouvez maintenant écrire au '
          'conducteur pour convenir du point de rendez-vous.',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: TripsColors.inkSoft,
            fontSize: 16.5,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 20),
        PaperSheet(
          seed: 6,
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 16),
          child: CodeEmbarquement(
            Resa(ticket.$1, {'nombre_places': ticket.$2}),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          ticket.$2 > 1
              ? 'Un seul code pour vous ${ticket.$2}. Il reste sur votre billet.'
              : 'Il reste sur votre billet.',
          textAlign: TextAlign.center,
          style: styleAide,
        ),
        const SizedBox(height: 24),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 12,
          children: [
            PaperButton(
              label: 'Voir mes réservations',
              onPressed: () => Navigator.of(context).pop(true),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Fermer'),
            ),
          ],
        ),
      ],
    ),
  );
  if ((open ?? false) && context.mounted) {
    allerA(context, reservationRoute);
  }
  return true;
}

class _FeuilleReservation extends StatefulWidget {
  const _FeuilleReservation(this.trajet, {required this.places});

  final Trajet trajet;
  final int places;

  @override
  State<_FeuilleReservation> createState() => _FeuilleReservationState();
}

class _FeuilleReservationState extends State<_FeuilleReservation> {
  late int _places = widget.places.clamp(
    1,
    math.max(1, widget.trajet.placesLibres),
  );
  final _form = GlobalKey<FormState>();
  late final _names = [
    for (var i = 0; i < _places; i++)
      TextEditingController(
        text: i == 0 ? TripsSession.instance.firstName : '',
      ),
  ];
  late final _kinds = List.filled(
    _places,
    CategorieVoyageur.adulte,
    growable: true,
  );
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    for (final name in _names) {
      name.dispose();
    }
    super.dispose();
  }

  /// Une personne par place. Baisser puis remonter le nombre retrouve ce qui
  /// était écrit.
  void _setPlaces(int value) => setState(() {
    _places = value;
    _error = null;
    while (_names.length < value) {
      _names.add(TextEditingController());
      _kinds.add(CategorieVoyageur.adulte);
    }
  });

  Future<void> _confirm() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    final session = TripsSession.instance;
    try {
      final id = await ReservationService().reserver(
        tripId: widget.trajet.id,
        places: _places,
        passengerId: session.uid,
        passengerEmail: session.email,
        voyageurs: [
          for (var i = 0; i < _places; i++)
            Voyageur(prenom: _names[i].text.trim(), categorie: _kinds[i]),
        ],
      );
      if (mounted) Navigator.of(context).pop((id, _places));
    } on StateError catch (error) {
      _fail(error.message);
    } on FirebaseException catch (error) {
      _fail(
        error.code == 'permission-denied'
            ? 'La réservation a été refusée. Le trajet vient peut-être de '
                  'partir ou d’être complété, ou votre identité n’est pas '
                  'encore vérifiée.'
            : 'La réservation n’est pas partie (${error.message ?? error.code}). '
                  'Réessayez dans un instant.',
      );
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _sending = false;
      _error = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final trip = widget.trajet;
    return CorpsFeuille(
      titre: 'Votre place',
      texte: '${majuscule(trip.quand)}, avec ${trip.voiture}.',
      actions: [
        TextButton(
          onPressed: _sending ? null : () => Navigator.of(context).pop(),
          child: const Text('Retour'),
        ),
        PaperButton(
          label: 'Confirmer la réservation',
          loading: _sending,
          onPressed: _confirm,
        ),
      ],
      children: [
        RouteThread(
          from: trip.villeDepart,
          to: trip.villeArrivee,
          fromDetail: trip.lieuDepart,
          toDetail: trip.lieuArrivee,
          size: 24,
        ),
        const CutDivider(height: 38),
        LigneMembre(
          id: trip.conducteurId,
          role: 'Conducteur',
          secours: trip.conducteurEmail,
        ),
        const SizedBox(height: 22),
        PaperSheet(
          color: TripsColors.sageMist,
          shadows: TripsShadows.soft,
          seed: 3,
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 20,
            runSpacing: 16,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Combien de places ?',
                    style: TripsType.display(20, height: 1.15),
                  ),
                  const SizedBox(height: 10),
                  Sieges(
                    key: ValueKey(_places),
                    prises: trip.placesPrises + _places,
                    total: trip.placesTotal,
                    taille: trip.placesTotal > 6 ? 20 : 26,
                  ),
                ],
              ),
              PaperStepper(
                label: 'places',
                value: _places,
                max: math.max(1, trip.placesLibres),
                onChanged: (value) {
                  if (!_sending) _setPlaces(value);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        Text('Qui voyage ?', style: TripsType.display(20, height: 1.15)),
        const SizedBox(height: 6),
        const Text(
          'Le conducteur voit les prénoms et prépare les places. Vous recevrez '
          'un seul code d’embarquement pour tout le groupe.',
          style: styleAide,
        ),
        const SizedBox(height: 14),
        Form(
          key: _form,
          child: SaisieVoyageurs(
            prenoms: _names.sublist(0, _places),
            categories: _kinds.sublist(0, _places),
            actif: !_sending,
            onCategorie: (i, value) => setState(() {
              _kinds[i] = value;
              _error = null;
            }),
          ),
        ),
        const SizedBox(height: 22),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            const Expanded(
              child: Text(
                'À régler directement au conducteur. YaPlace ne prend aucune '
                'commission.',
                style: TextStyle(
                  color: TripsColors.inkSoft,
                  fontSize: 15.5,
                  height: 1.35,
                ),
              ),
            ),
            const SizedBox(width: 16),
            TweenAnimationBuilder<double>(
              tween: Tween(end: trip.prix.toDouble() * _places),
              duration: reduceMotion(context)
                  ? Duration.zero
                  : TripsDurations.slow,
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => Text(
                montant(value.round()),
                style: TripsType.display(34, height: 1),
              ),
            ),
          ],
        ),
        if (_error case final error?) ...[
          const SizedBox(height: 18),
          NoteScotchee(
            ton: NoteTon.alerte,
            icone: Icons.error_outline_rounded,
            ruban: false,
            texte: error,
          ),
        ],
      ],
    );
  }
}

/// Le billet sort, les ciseaux suivent la perforation, la souche se détache.
class _BilletEmis extends StatefulWidget {
  const _BilletEmis({
    required this.trajet,
    required this.numero,
    required this.places,
  });

  final Trajet trajet;
  final String numero;
  final int places;

  @override
  State<_BilletEmis> createState() => _BilletEmisState();
}

class _BilletEmisState extends State<_BilletEmis>
    with SingleTickerProviderStateMixin {
  late final _play = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _play.value = 1;
    } else if (_play.isDismissed) {
      unawaited(_play.forward());
    }
  }

  @override
  void dispose() {
    _play.dispose();
    super.dispose();
  }

  void _write(
    Canvas canvas,
    String text,
    Offset at,
    double size, {
    Color color = TripsColors.ink,
    double maxWidth = 220,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TripsType.display(size, color: color, width: 86, height: 1.05),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
    painter
      ..paint(canvas, at)
      ..dispose();
  }

  void _paint(Canvas canvas, Size size) {
    final trip = widget.trajet;
    final t = _play.value;
    final s = math.min(size.width / 440, 1.1);
    final out = spring(interval(t, 0, .34));
    final cut = interval(t, .4, .78);
    final apart = spring(interval(t, .78, 1));
    canvas
      ..translate(size.width / 2 - 214 * s, 18)
      ..scale(s);
    const height = 184.0;
    const seam = 300.0;
    final pen = PaperPen(canvas);
    canvas
      ..save()
      ..translate(0, -height * .7 * (1 - out));

    // Le talon reste attaché tant que les ciseaux n'ont pas fini.
    Path half(Rect rect, int seed) {
      var path = cutPaperPath(
        rect,
        borderRadius: BorderRadius.circular(6),
        seed: seed,
      );
      for (var y = 10.0; y < height; y += 12) {
        path = Path.combine(
          PathOperation.difference,
          path,
          Path()..addOval(Rect.fromCircle(center: Offset(seam, y), radius: 2)),
        );
      }
      return path;
    }

    pen.at(Offset(seam, height) + Offset(17, 11) * apart, () {
      canvas.translate(-seam, -height);
      pen.piece(
        half(const Rect.fromLTWH(seam, 0, 128, height), 5),
        TripsColors.tomato,
        lift: 4 + apart * 5,
      );
      _write(
        canvas,
        '${widget.places}',
        const Offset(seam + 20, 20),
        62,
        color: TripsColors.card,
      );
      _write(
        canvas,
        widget.places > 1 ? 'places' : 'place',
        const Offset(seam + 21, 88),
        21,
        color: TripsColors.card,
      );
      _write(
        canvas,
        Resa(widget.numero, const {}).numero,
        const Offset(seam + 21, 140),
        19,
        color: TripsColors.card,
        maxWidth: 96,
      );
    }, angle: .085 * apart);
    pen.piece(
      half(const Rect.fromLTWH(0, 0, seam, height), 2),
      TripsColors.card,
      lift: 5,
    );
    _write(canvas, trip.heure, const Offset(22, 20), 40);
    _write(
      canvas,
      majuscule(jourRelatif(trip.departLe)),
      const Offset(142, 38),
      18,
      color: TripsColors.tomatoDark,
      maxWidth: 140,
    );
    canvas.drawPath(
      Path()
        ..moveTo(32, 98)
        ..quadraticBezierTo(25, 122, 32, 148),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..color = TripsColors.tomato,
    );
    paintPin(
      canvas,
      const Offset(32, 98),
      radius: 7,
      color: TripsColors.sageMid,
    );
    paintPin(canvas, const Offset(32, 148), radius: 7);
    _write(canvas, trip.villeDepart, const Offset(52, 82), 27, maxWidth: 230);
    _write(canvas, trip.villeArrivee, const Offset(52, 132), 27, maxWidth: 230);
    canvas.restore();

    if (cut > 0 && apart < 1) {
      final y = -26 + (height + 60) * cut;
      canvas
        ..save()
        ..translate(seam, y + 260 * interval(t, .8, .94))
        ..rotate(math.pi / 2)
        ..scale(.5);
      paintScissors(canvas, open: .12 + .62 * snip(y, bite: 40), lift: 9);
      canvas.restore();
    }
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Billet ${widget.trajet.route}, ${pluriel(widget.places, 'place')}',
    child: LayoutBuilder(
      builder: (context, constraints) {
        final scale = math.min(constraints.maxWidth / 440, 1.1);
        return SizedBox(
          width: double.infinity,
          height: 226 * scale,
          child: ClipRect(
            clipper: const _SousLeBord(),
            child: CustomPaint(painter: PaperPainter(repaint: _play, _paint)),
          ),
        );
      },
    ),
  );
}

/// Le billet sort d'une fente : il est coupé en haut, libre ailleurs.
class _SousLeBord extends CustomClipper<Rect> {
  const _SousLeBord();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-60, 0, size.width + 60, size.height + 80);

  @override
  bool shouldReclip(_SousLeBord oldClipper) => false;
}
