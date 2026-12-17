import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/avis_service.dart';
import 'package:trips/controller/espace_membre.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/membre.dart';
import 'package:trips/widgets/trips_motion.dart';

/// Les avis, dans les deux sens. Le passager et le conducteur ont exactement
/// les mêmes écrans : seuls les critères changent.

const _mots = [
  'Touchez une étoile',
  'Décevant',
  'Moyen',
  'Bien',
  'Très bien',
  'Parfait',
];

/// Un trajet terminé en avance garde sa date de départ prévue : on ne dit pas
/// « demain » d'un voyage qui a déjà eu lieu.
String _jourDuVoyage(DateTime? date) {
  final now = DateTime.now();
  return jourRelatif(date != null && date.isAfter(now) ? now : date);
}

/// Ouvre la fiche de notation, puis publie l'avis. Renvoie `true` si l'avis
/// est parti.
Future<bool> noter(BuildContext context, AvisAFaire avis) async {
  final note = await montrerFeuille<int>(
    context,
    label: 'la fiche de notation',
    largeur: 560,
    builder: (context) => _FicheNotation(avis),
  );
  if (note == null || !context.mounted) return note != null;
  await montrerFeuille<void>(
    context,
    label: 'la confirmation',
    largeur: 420,
    ruban: false,
    builder: (context) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 10),
        const PaperStamp('PUBLIÉ', size: 40, animate: true),
        const SizedBox(height: 26),
        PaperStars(note.toDouble(), size: 34),
        const SizedBox(height: 18),
        Text(
          'Merci. Votre avis est visible sur son profil.',
          textAlign: TextAlign.center,
          style: TripsType.display(23, height: 1.15),
        ),
        const SizedBox(height: 24),
        PaperButton(
          label: 'Fermer',
          tone: PaperTone.forest,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    ),
  );
  return true;
}

class _FicheNotation extends StatefulWidget {
  const _FicheNotation(this.avis);

  final AvisAFaire avis;

  @override
  State<_FicheNotation> createState() => _FicheNotationState();
}

class _FicheNotationState extends State<_FicheNotation> {
  final _comment = TextEditingController();
  late final _criteria = {for (final name in widget.avis.criteres) name: 0};
  final _touched = <String>{};
  int _note = 0;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  // Les critères suivent la note générale tant qu'on ne les change pas.
  void _setNote(int value) => setState(() {
    _note = value;
    _error = null;
    for (final name in widget.avis.criteres) {
      if (!_touched.contains(name)) _criteria[name] = value;
    }
  });

  Future<void> _send() async {
    if (_note == 0) {
      setState(() => _error = 'Choisissez d’abord une note, de 1 à 5 étoiles.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    try {
      await AvisService().publier(
        avis: widget.avis,
        auteurId: EspaceMembre.instance.uid,
        note: _note,
        criteres: Map.of(_criteria),
        commentaire: _comment.text,
      );
      if (mounted) navigator.pop(_note);
    } on StateError catch (error) {
      _fail(error.message);
    } on FirebaseException catch (error) {
      _fail(
        error.code == 'permission-denied'
            ? 'Cet avis a été refusé. Le trajet doit être terminé avant de '
                  'pouvoir être noté.'
            : 'L’avis n’est pas parti (${error.message ?? error.code}). '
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
    final avis = widget.avis;
    final role = avis.cibleConduisait ? 'Conducteur' : 'Passager';
    return SuiviEspace(
      builder: (context, espace) {
        final name = espace.membre(avis.cibleId).nomOu(role);
        return CorpsFeuille(
          titre: 'Comment était ${name.split(' ').first} ?',
          texte:
              '${avis.cibleConduisait ? 'Votre conducteur' : 'Votre passager'}, '
              '${avis.route}, ${_jourDuVoyage(avis.le)}',
          actions: [
            TextButton(
              onPressed: _sending ? null : () => Navigator.of(context).pop(),
              child: const Text('Plus tard'),
            ),
            PaperButton(
              label: 'Publier l’avis',
              loading: _sending,
              onPressed: _send,
            ),
          ],
          children: [
            Center(
              child: Column(
                children: [
                  PaperStars(
                    _note.toDouble(),
                    size: 46,
                    label: 'Note générale',
                    onChanged: _sending ? null : _setNote,
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 28,
                    child: AnimatedSwitcher(
                      duration: TripsDurations.medium,
                      child: Text(
                        _mots[_note],
                        key: ValueKey(_note),
                        style: TripsType.display(
                          21,
                          height: 1.1,
                          color: _note == 0
                              ? TripsColors.muted
                              : TripsColors.tomatoDark,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            AnimatedSize(
              duration: TripsDurations.medium,
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _note == 0
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final name in avis.criteres)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 5),
                              child: Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 12,
                                children: [
                                  Text(
                                    name,
                                    style: const TextStyle(
                                      color: TripsColors.ink,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  PaperStars(
                                    _criteria[name]!.toDouble(),
                                    size: 25,
                                    label: name,
                                    onChanged: _sending
                                        ? null
                                        : (value) => setState(() {
                                            _touched.add(name);
                                            _criteria[name] = value;
                                          }),
                                  ),
                                ],
                              ),
                            ),
                          const SizedBox(height: 14),
                          TextField(
                            controller: _comment,
                            enabled: !_sending,
                            minLines: 3,
                            maxLines: 5,
                            maxLength: AvisService.longueurMax,
                            decoration: InputDecoration(
                              labelText: 'Un mot pour les autres (facultatif)',
                              hintText: avis.cibleConduisait
                                  ? 'À l’heure, conduite calme, voiture propre…'
                                  : 'À l’heure au rendez-vous, agréable…',
                              alignLabelWithHint: true,
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
            if (_error case final error?) ...[
              const SizedBox(height: 12),
              NoteScotchee(
                texte: error,
                ton: NoteTon.alerte,
                icone: Icons.error_outline_rounded,
                ruban: false,
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Une personne qu'il reste à noter, sur un papier kraft épinglé.
class CarteANoter extends StatelessWidget {
  const CarteANoter(this.avis, {super.key});

  final AvisAFaire avis;

  @override
  Widget build(BuildContext context) => SuiviEspace(
    builder: (context, espace) {
      final role = avis.cibleConduisait ? 'Conducteur' : 'Passager';
      final name = espace.membre(avis.cibleId).nomOu(role);
      return HoverLift(
        child: PaperSheet(
          color: TripsColors.kraftSoft,
          pin: true,
          seed: avis.cle.length,
          angle: paperNoise(avis.cle.hashCode % 97, 1) * .012,
          padding: const EdgeInsets.fromLTRB(20, 26, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  PaperAvatar(name, size: 52),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TripsType.display(22, height: 1.1),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${avis.cibleConduisait ? 'vous a conduit' : 'a voyagé avec vous'}, '
                          '${_jourDuVoyage(avis.le)}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: TripsColors.inkSoft,
                            fontSize: 14.5,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                avis.route,
                style: const TextStyle(
                  color: TripsColors.ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 16),
              PaperButton(
                label: 'Donner mon avis',
                icon: Icons.star_rounded,
                onPressed: () => noter(context, avis),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Un avis publié. [versMoi] : montre l'auteur ; sinon, la personne notée.
class CarteAvis extends StatelessWidget {
  const CarteAvis(
    this.avis, {
    super.key,
    this.versMoi = true,
    this.plat = false,
  });

  final Avis avis;
  final bool versMoi;

  /// Presque sans relief, à l'intérieur d'une autre feuille.
  final bool plat;

  @override
  Widget build(BuildContext context) => SuiviEspace(
    builder: (context, espace) {
      final shown = versMoi ? avis.auteurId : avis.cibleId;
      final drove = versMoi == avis.parConducteur;
      final name = espace
          .membre(shown)
          .nomOu(drove ? 'Conducteur' : 'Passager');
      final trip = espace.trajetDe(avis.trajetId);
      return PaperSheet(
        color: plat ? TripsColors.paper : TripsColors.card,
        shadows: plat ? TripsShadows.soft : TripsShadows.card,
        seed: avis.id.length + avis.note,
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PaperAvatar(name, size: 42),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: TripsColors.ink,
                          fontSize: 16,
                          height: 1.25,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      PaperStars(avis.note.toDouble(), size: 18),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  dateCourte(avis.le),
                  style: const TextStyle(
                    color: TripsColors.muted,
                    fontSize: 13.5,
                    height: 1.5,
                  ),
                ),
              ],
            ),
            if (avis.commentaire.isNotEmpty) ...[
              const SizedBox(height: 13),
              Text(
                '« ${avis.commentaire} »',
                style: const TextStyle(
                  color: TripsColors.ink,
                  fontSize: 16.5,
                  height: 1.45,
                ),
              ),
            ],
            const SizedBox(height: 11),
            Text(
              [
                if (versMoi)
                  drove ? 'Vous a conduit' : 'A voyagé avec vous'
                else
                  drove ? 'Était au volant' : 'Était passager',
                if (trip != null) trip.route,
              ].join(', '),
              style: const TextStyle(color: TripsColors.muted, fontSize: 14),
            ),
          ],
        ),
      );
    },
  );
}

/// La moyenne, la répartition des notes et le détail par critère.
class BilanAvis extends StatelessWidget {
  const BilanAvis(this.avis, {super.key, this.compact = false});

  final List<Avis> avis;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final average = moyenneDe(avis);
    final counts = [
      for (var star = 5; star >= 1; star--)
        (star, avis.where((item) => item.note == star).length),
    ];
    final most = counts.map((item) => item.$2).fold(1, math.max);
    final criteria = <String, List<int>>{};
    for (final item in avis) {
      item.criteres.forEach(
        (name, value) => criteria.putIfAbsent(name, () => []).add(value),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  noteSur5(average),
                  style: TripsType.display(compact ? 58 : 80, height: .9),
                ),
                const SizedBox(height: 10),
                PaperStars(average, size: compact ? 20 : 24),
                const SizedBox(height: 6),
                Text(
                  'sur ${pluriel(avis.length, 'avis', plusieurs: 'avis')}',
                  style: const TextStyle(
                    color: TripsColors.muted,
                    fontSize: 14.5,
                  ),
                ),
              ],
            ),
            SizedBox(width: compact ? 22 : 34),
            Expanded(
              child: Column(
                children: [
                  for (final (star, count) in counts)
                    Semantics(
                      label: '$star étoiles : $count avis',
                      excludeSemantics: true,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 20,
                              child: Text('$star', style: TripsType.data(14)),
                            ),
                            Expanded(
                              child: _Bande(part: count / most, seed: star),
                            ),
                            SizedBox(
                              width: 32,
                              child: Text(
                                '$count',
                                textAlign: TextAlign.end,
                                style: TripsType.data(
                                  14,
                                  color: TripsColors.muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        if (!compact && criteria.isNotEmpty) ...[
          const SizedBox(height: 24),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final MapEntry(:key, :value) in criteria.entries)
                PaperTag(
                  '$key : ${noteSur5(value.reduce((a, b) => a + b) / value.length)}',
                  hole: false,
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Une bande de papier dont la longueur dit la part.
class _Bande extends StatelessWidget {
  const _Bande({required this.part, required this.seed});

  final double part;
  final int seed;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: part),
    duration: reduceMotion(context)
        ? Duration.zero
        : Duration(milliseconds: 1000 - seed * 60),
    curve: Curves.easeOutCubic,
    builder: (context, t, _) => CustomPaint(
      size: const Size(double.infinity, 13),
      painter: PaperPainter((canvas, size) {
        final y = size.height / 2;
        canvas.drawLine(
          Offset(2, y),
          Offset(size.width, y),
          Paint()
            ..color = TripsColors.line
            ..strokeWidth = 2,
        );
        if (t <= 0) return;
        PaperPen(canvas).rect(
          Rect.fromLTWH(0, 1, math.max(8, size.width * t), size.height - 2),
          TripsColors.tomato,
          lift: 1.5,
          radius: 2,
          seed: seed,
        );
      }, signature: t),
    ),
  );
}
