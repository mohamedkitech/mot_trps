import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/espace_membre.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/avis_service.dart';
import 'package:trips/controller/trajet_service.dart';
import 'package:trips/dashboard/app_drawer.dart';
import 'package:trips/dashboard/voyages/commun.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/papier/scenes.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/avis.dart';
import 'package:trips/widgets/billets.dart';
import 'package:trips/widgets/ecrire.dart';
import 'package:trips/widgets/embarquement.dart';
import 'package:trips/widgets/membre.dart';
import 'package:trips/widgets/navigation.dart';
import 'package:trips/widgets/partage_whatsapp.dart';

/// Les voyages du conducteur : ses feuilles de route, le départ, l'arrivée, et
/// les avis échangés avec ses passagers.
class Trajets extends StatefulWidget {
  const Trajets({super.key});

  @override
  State<Trajets> createState() => _TrajetsState();
}

class _TrajetsState extends State<Trajets> {
  // Les avis avant l'historique : sur un téléphone, les derniers onglets
  // sortent de l'écran.
  static const _tabs = ['À venir', 'En route', 'Avis', 'Terminés', 'Annulés'];
  static const _enRoute = 1;
  static const _avis = 2;

  final _binder = GlobalKey();
  int _tab = 0;

  /// Le trajet dont le départ ou l'arrivée est en cours d'enregistrement.
  String? _busy;

  /// Redessine la page chaque minute : le bouton « Commencer le trajet »
  /// s'active à l'heure du départ.
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SuiviEspace(
    builder: (context, espace) {
      final trips = [...espace.trajets]
        ..sort((a, b) => _date(a).compareTo(_date(b)));
      List<Trajet> only(bool Function(Trajet trip) test) => [
        for (final trip in trips)
          if (test(trip)) trip,
      ];
      final rolling = only((trip) => trip.enRoute);
      final upcoming = only((trip) => trip.actif && !trip.enRoute);
      final finished = only((trip) => trip.termine && !trip.annule);
      final cancelled = only((trip) => trip.annule);
      final toRate = espace.avisADonner
          .where((avis) => !avis.cibleConduisait)
          .length;
      final counts = [
        upcoming.length,
        rolling.length,
        toRate,
        finished.length,
        cancelled.length,
      ];
      final wait = lectureEnCours(espace, const [
        Flux.trajets,
        Flux.demandes,
      ], 'Vos trajets');
      final bookings = espace.demandes.length;
      return PagePapier(
        route: trajetsRoute,
        nom: 'Mes trajets',
        entete: EnTetePage(
          titre: 'Mes trajets',
          decor: Decor.trajets,
          texte: _phrase(rolling, upcoming),
          action: Wrap(
            spacing: 22,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              PaperButton(
                label: 'Publier un trajet',
                icon: Icons.add_rounded,
                onPressed: () => allerA(context, annonceRoute),
              ),
              CutLink(
                label: bookings > 0
                    ? 'Réservations reçues ($bookings)'
                    : 'Réservations reçues',
                size: 16,
                onTap: () => allerA(context, reservationCondRoute),
              ),
            ],
          ),
        ),
        children: [
          ClasseurVoyages(
            key: _binder,
            onglets: [
              for (final (i, label) in _tabs.indexed)
                PaperTab(label, count: counts[i] > 0 ? counts[i] : null),
            ],
            choisi: _tab,
            onChange: (tab) => setState(() => _tab = tab),
            children: _tab == _avis
                ? blocsAvis(
                    context,
                    espace,
                    passager: false,
                    autreRoute: reservationRoute,
                  )
                : [
                    if (wait != null)
                      wait
                    else
                      switch (_tab) {
                        0 =>
                          upcoming.isEmpty
                              ? EtatVide(
                                  titre: 'Aucun départ prévu',
                                  texte:
                                      'Publiez un trajet : il s’affichera ici '
                                      'avec ses passagers, et vous donnerez le '
                                      'départ le jour venu.',
                                  action: PaperButton(
                                    label: 'Publier un trajet',
                                    onPressed: () =>
                                        allerA(context, annonceRoute),
                                  ),
                                )
                              : _list(espace, upcoming),
                        _enRoute =>
                          rolling.isEmpty
                              ? const EtatVide(
                                  titre: 'Vous n’êtes pas sur la route',
                                  texte:
                                      'Le jour du départ, touchez « Commencer '
                                      'le trajet » dans l’onglet À venir. Vous '
                                      'le suivrez ici jusqu’à l’arrivée.',
                                )
                              : _list(espace, rolling),
                        3 =>
                          finished.isEmpty
                              ? const EtatVide(
                                  titre: 'Aucun trajet terminé',
                                  texte:
                                      'Vos feuilles de route se rangent ici à '
                                      'l’arrivée. C’est aussi là que vous '
                                      'notez vos passagers.',
                                )
                              : _list(espace, finished.reversed.toList()),
                        _ =>
                          cancelled.isEmpty
                              ? const EtatVide(
                                  titre: 'Rien d’annulé',
                                  texte:
                                      'Si un de vos trajets est annulé, vous '
                                      'trouverez ici par qui et pourquoi.',
                                )
                              : _list(espace, cancelled.reversed.toList()),
                      },
                  ],
          ),
        ],
      );
    },
  );

  static DateTime _date(Trajet trip) =>
      trip.departLe ?? trip.publieLe ?? DateTime(2000);

  String _phrase(List<Trajet> rolling, List<Trajet> upcoming) {
    if (rolling.isNotEmpty) {
      return 'Vous roulez vers ${rolling.first.villeArrivee}. Bonne route.';
    }
    for (final trip in upcoming) {
      if (!trip.heurePassee && !trip.suspendu) {
        return 'Prochain départ ${trip.quand}, pour ${trip.villeArrivee}.';
      }
    }
    return 'Vos départs, vos passagers et vos avis.';
  }

  Widget _list(EspaceMembre espace, List<Trajet> items) => ListeVoyages<Trajet>(
    key: ValueKey(_tab),
    elements: items,
    bloc: (shown) =>
        Pile(children: [for (final trip in shown) _sheet(espace, trip)]),
  );

  Widget _sheet(EspaceMembre espace, Trajet trip) {
    final riders = espace.passagersDe(trip.id);
    final pending = _aNoter(trip.id);
    final busy = _busy == trip.id;
    final suspended = trip.etat == EtatTrajet.suspendu;
    // Partir est l'action du moment la veille et le jour même, pas avant.
    final soon =
        trip.departLe?.isBefore(
          DateTime.now().add(const Duration(hours: 24)),
        ) ??
        true;
    final startable = trip.enAttenteDeDepart;
    // Le départ ne se donne qu'à l'heure prévue.
    final time = trip.departLe;
    final early = time != null && time.isAfter(DateTime.now());
    final closable =
        trip.etat == EtatTrajet.ouvert && !trip.heurePassee && !trip.cloture;
    return FeuilleDeRoute(
      trip,
      key: ValueKey(trip.id),
      detail: switch (_note(trip)) {
        final note? => Padding(
          padding: const EdgeInsets.only(top: 22),
          child: note,
        ),
        _ => null,
      },
      actions: [
        if (trip.actif && aEmbarquer(trip).isNotEmpty)
          PaperButton(
            label: 'Faire monter les passagers',
            icon: Icons.pin_outlined,
            onPressed: () => unawaited(embarquerPassagers(context, trip)),
          ),
        if (startable)
          Tooltip(
            message: early
                ? 'Disponible ${jourRelatif(time)} à ${heureMinute(time)}'
                : '',
            child: PaperButton(
              label: early
                  ? 'Commencer à ${heureMinute(time)}'
                  : 'Commencer le trajet',
              icon: early
                  ? Icons.lock_clock_outlined
                  : Icons.play_arrow_rounded,
              tone: soon && !early ? PaperTone.tomato : PaperTone.paper,
              loading: busy,
              onPressed: _busy == null && !early
                  ? () => unawaited(_start(trip))
                  : null,
            ),
          ),
        if (closable)
          PaperButton(
            label: 'Clôturer les réservations',
            icon: Icons.lock_outline_rounded,
            tone: PaperTone.paper,
            loading: busy,
            onPressed: _busy == null ? () => unawaited(_close(trip)) : null,
          ),
        if (trip.enRoute)
          PaperButton(
            label: 'Terminer le trajet',
            icon: Icons.flag_rounded,
            loading: busy,
            onPressed: _busy == null ? () => unawaited(_finish(trip)) : null,
          ),
        if (pending.isNotEmpty)
          PaperButton(
            label: pending.length == 1
                ? 'Noter le passager'
                : 'Noter ${pending.length} passagers',
            icon: Icons.star_rounded,
            onPressed: () => unawaited(_rate(trip.id)),
          ),
        if (riders.isNotEmpty && trip.actif)
          PaperButton(
            label: riders.length == 1
                ? 'Écrire au passager'
                : 'Écrire aux passagers',
            icon: Icons.chat_bubble_outline_rounded,
            tone: PaperTone.paper,
            onPressed: () => unawaited(ecrireAuxPassagers(context, trip)),
          ),
        if (trip.enLigne && trip.placesLibres > 0)
          BoutonWhatsApp(message: () => messageTrajet(trip)),
        PaperButton(
          label: 'Détails',
          tone: PaperTone.paper,
          onPressed: () => unawaited(_open(trip)),
        ),
        if (suspended)
          PaperButton(
            label: 'Écrire à l’équipe',
            tone: PaperTone.paper,
            onPressed: () => allerA(context, '/contact'),
          ),
      ],
    );
  }

  /// Ce que le conducteur doit savoir de ce trajet : suspendu, annulé, oublié.
  Widget? _note(Trajet trip) {
    if (trip.annule) {
      // L'annonce annulée porte les mêmes champs qu'une réservation annulée.
      final cancelled = Resa(trip.id, trip.data);
      return NoteScotchee(
        ton: NoteTon.alerte,
        ruban: false,
        titre: cancelled.annulePar,
        texte: cancelled.motifAnnulation.isEmpty
            ? 'Aucun motif n’a été donné.'
            : cancelled.motifAnnulation,
      );
    }
    if (trip.etat == EtatTrajet.suspendu) {
      return const NoteScotchee(
        ton: NoteTon.attente,
        ruban: false,
        icone: Icons.pause_circle_outline_rounded,
        titre: 'Vous ne pouvez pas partir pour l’instant',
        texte:
            'L’équipe YaPlace a suspendu cette annonce. Le départ redeviendra '
            'possible quand elle l’aura réactivée.',
      );
    }
    if (trip.etat == EtatTrajet.cloture && !trip.heurePassee) {
      return NoteScotchee(
        ruban: false,
        icone: Icons.lock_outline_rounded,
        titre: 'Réservations clôturées',
        texte:
            'Vous partez avec ${trip.placesPrises == 0 ? 'personne à bord' : pluriel(trip.placesPrises, 'passager')}. '
            'L’annonce n’est plus dans la recherche. Le départ se donne à '
            '${trip.heure}.',
      );
    }
    if (trip.actif && !trip.enRoute && trip.heurePassee) {
      return const NoteScotchee(
        ruban: false,
        icone: Icons.schedule_rounded,
        titre: 'L’heure de départ est passée',
        texte:
            'Si le voyage a lieu, commencez-le puis terminez-le à l’arrivée : '
            'c’est ce qui permet à chacun de donner son avis.',
      );
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Départ et arrivée
  // ---------------------------------------------------------------------------

  /// Le conducteur part avec les passagers qu'il a : plus de réservation.
  Future<void> _close(Trajet trip) async {
    final taken = trip.placesPrises;
    final sure = await confirmer(
      context,
      titre: 'Clôturer les réservations ?',
      texte:
          '${taken == 0 ? 'Personne n’a réservé.' : '${pluriel(taken, 'place réservée', plusieurs: 'places réservées')} sur ${trip.placesTotal}.'} '
          'L’annonce quitte la recherche et plus personne ne pourra réserver. '
          'Vous partirez ${trip.quand}${taken == 0 ? '' : ' avec ${taken > 1 ? 'vos passagers' : 'votre passager'}'}. '
          'Seule l’équipe pourra rouvrir l’annonce.',
      action: 'Clôturer',
    );
    if (!sure || !mounted) return;
    final done = await _save(
      trip,
      () => TrajetService().cloturerTrajet(
        tripId: trip.id,
        driverId: EspaceMembre.instance.uid,
      ),
    );
    if (done && mounted) annoncer(context, 'Réservations clôturées.');
  }

  Future<void> _start(Trajet trip) async {
    final departure = trip.departLe;
    if (departure != null && departure.isAfter(DateTime.now())) {
      annoncer(
        context,
        'Le trajet pourra commencer ${jourRelatif(departure)} à '
        '${heureMinute(departure)}.',
        erreur: true,
      );
      return;
    }
    // Des passagers n'ont pas donné leur code : on le dit, sans bloquer.
    final waiting = aEmbarquer(trip);
    if (waiting.isNotEmpty) {
      final names = [
        for (final resa in waiting)
          EspaceMembre.instance
              .membre(resa.passagerId)
              .nomOu(resa.passagerEmail.split('@').first),
      ].join(', ');
      final sure = await confirmer(
        context,
        titre: 'Partir maintenant ?',
        texte:
            '$names : ${waiting.length > 1 ? 'pas encore notés' : 'pas encore noté'} '
            'à bord. Demandez d’abord le code d’embarquement, ou partez si '
            'personne ne vient.',
        action: 'Partir quand même',
      );
      if (!sure || !mounted) return;
    }
    final done = await _save(
      trip,
      () => TrajetService().commencerTrajet(
        tripId: trip.id,
        driverId: EspaceMembre.instance.uid,
      ),
    );
    if (!done || !mounted) return;
    _turnTo(_enRoute);
    await montrerFeuille<void>(
      context,
      label: 'le départ',
      builder: (_) => _Moment(trip, depart: true),
    );
  }

  Future<void> _finish(Trajet trip) async {
    final riders = EspaceMembre.instance.passagersDe(trip.id);
    final sure = await confirmer(
      context,
      titre: 'Vous êtes arrivés ?',
      texte: riders.isEmpty
          ? 'Le trajet sera rangé dans vos trajets terminés. Vous ne pourrez '
                'pas revenir en arrière.'
          : 'Les réservations seront closes, et vous pourrez vous noter entre '
                'voyageurs. Vous ne pourrez pas revenir en arrière.',
      action: 'Terminer',
    );
    if (!sure || !mounted) return;
    final done = await _save(
      trip,
      () => TrajetService().terminerTrajet(
        tripId: trip.id,
        driverId: EspaceMembre.instance.uid,
      ),
    );
    if (!done || !mounted) return;
    final someone = riders.any((resa) => resa.passagerId.isNotEmpty);
    _turnTo(someone ? _avis : 3);
    final rate = await montrerFeuille<bool>(
      context,
      label: 'l’arrivée',
      builder: (_) => _Moment(trip, depart: false, aNoter: someone),
    );
    if ((rate ?? false) && mounted) await _rate(trip.id);
  }

  /// Ouvre un onglet et remonte au classeur : le trajet vient d'y changer de
  /// place, on ne doit pas le chercher.
  void _turnTo(int tab) {
    setState(() => _tab = tab);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _binder.currentContext;
      if (target == null || !target.mounted) return;
      unawaited(
        Scrollable.ensureVisible(
          target,
          alignment: .04,
          duration: reduceMotion(target) ? Duration.zero : TripsDurations.slow,
          curve: Curves.easeOutCubic,
        ),
      );
    });
  }

  /// Enregistre un départ ou une arrivée. En cas de refus, dit pourquoi.
  Future<bool> _save(Trajet trip, Future<void> Function() action) async {
    setState(() => _busy = trip.id);
    String? problem;
    try {
      await action();
    } on StateError catch (error) {
      problem = error.message;
    } on FirebaseException catch (_) {
      problem =
          'L’enregistrement n’a pas abouti. Vérifiez votre connexion, puis '
          'réessayez.';
    }
    if (!mounted) return false;
    setState(() => _busy = null);
    if (problem == null) return true;
    annoncer(context, problem, erreur: true);
    return false;
  }

  static List<AvisAFaire> _aNoter(String tripId) => [
    for (final avis in EspaceMembre.instance.avisADonner)
      if (!avis.cibleConduisait && avis.trajetId == tripId) avis,
  ];

  /// Les passagers du trajet, l'un après l'autre. Fermer une feuille arrête.
  Future<void> _rate(String tripId) async {
    for (final avis in _aNoter(tripId)) {
      if (!mounted || !await noter(context, avis)) return;
    }
  }

  // ---------------------------------------------------------------------------
  // Détail
  // ---------------------------------------------------------------------------

  Future<void> _open(Trajet opened) => montrerFeuille<void>(
    context,
    label: 'le trajet',
    largeur: 620,
    builder: (sheet) => SuiviEspace(
      builder: (sheet, espace) {
        final trip = espace.trajetDe(opened.id) ?? opened;
        final riders = espace.passagersDe(trip.id);
        return DetailVoyage(
          titre: 'Feuille de route',
          villes: (trip.villeDepart, trip.villeArrivee),
          lieux: (trip.lieuDepart, trip.lieuArrivee),
          trajet: trip,
          note: _note(trip),
          donnees: [
            (
              Icons.schedule_rounded,
              'Départ',
              '${dateLongue(trip.departLe)} à ${trip.heure}',
            ),
            (
              Icons.event_seat_outlined,
              'Places réservées',
              '${trip.placesPrises} sur ${trip.placesTotal}',
            ),
            (Icons.sell_outlined, 'Prix par place', montant(trip.prix)),
            if (trip.publieLe case final date?)
              (Icons.edit_calendar_outlined, 'Publié le', dateLongue(date)),
          ],
          personnes: [
            for (final resa in riders)
              LigneMembre(
                id: resa.passagerId,
                role: 'Passager',
                secours: resa.passagerEmail,
                detail: [
                  resa.voyageurs.isEmpty
                      ? pluriel(resa.places, 'place')
                      : resumeVoyageurs(resa.voyageurs),
                  if (resa.total > 0) montant(resa.total),
                  if (resa.aBord) resa.labelABord.toLowerCase(),
                ].join(', '),
                action: IconButton(
                  tooltip: 'Écrire à ce passager',
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 21),
                  onPressed: () {
                    Navigator.of(sheet).pop();
                    unawaited(ecrire(context, resa));
                  },
                ),
              ),
          ],
        );
      },
    ),
  );
}

/// Le départ ou l'arrivée : la voiture bouge, puis le tampon tombe.
class _Moment extends StatefulWidget {
  const _Moment(this.trip, {required this.depart, this.aNoter = false});

  final Trajet trip;
  final bool depart;

  /// Des passagers attendent un avis.
  final bool aNoter;

  @override
  State<_Moment> createState() => _MomentState();
}

class _MomentState extends State<_Moment> {
  bool _stamped = false;
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_stamped || _timer != null) return;
    if (reduceMotion(context)) {
      _stamped = true;
      return;
    }
    _timer = Timer(
      const Duration(milliseconds: 1700),
      () => setState(() => _stamped = true),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    final start = widget.depart;
    final riders = trip.placesPrises;
    return CorpsFeuille(
      titre: start ? 'Bonne route' : 'Vous voilà à ${trip.villeArrivee}',
      actions: [
        if (start)
          PaperButton(
            label: 'C’est parti',
            onPressed: () => Navigator.of(context).pop(),
          )
        else if (widget.aNoter) ...[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Plus tard'),
          ),
          PaperButton(
            label: riders > 1 ? 'Noter mes passagers' : 'Noter mon passager',
            icon: Icons.star_rounded,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ] else
          PaperButton(
            label: 'Fermer',
            onPressed: () => Navigator.of(context).pop(false),
          ),
      ],
      children: [
        SceneVoiture(
          couleur: trip.couleur,
          ville: start ? trip.villeDepart : trip.villeArrivee,
          geste: start ? GesteVoiture.part : GesteVoiture.arrive,
          passagers: riders,
          hauteur: 210,
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(
              child: Text(
                start
                    ? '${trip.villeArrivee} vous attend. À l’arrivée, terminez '
                          'le trajet depuis l’onglet En route.'
                    : widget.aNoter
                    ? 'Le trajet est terminé. Comment s’est passé le voyage '
                          'avec vos passagers ?'
                    : 'Le trajet est terminé et rangé avec les autres.',
                style: const TextStyle(
                  color: TripsColors.inkSoft,
                  fontSize: 16.5,
                  height: 1.5,
                ),
              ),
            ),
            const SizedBox(width: 18),
            SizedBox(
              width: 138,
              height: 76,
              child: Center(
                child: _stamped
                    ? PaperStamp(
                        start ? 'EN ROUTE' : 'ARRIVÉ',
                        size: 20,
                        animate: true,
                      )
                    : null,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
