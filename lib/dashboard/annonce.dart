import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/apres_connexion.dart';
import 'package:trips/controller/base.dart';
import 'package:trips/controller/espace_membre.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/dashboard/annonce/billet_vivant.dart';
import 'package:trips/dashboard/annonce/brouillon.dart';
import 'package:trips/dashboard/annonce/etapes.dart';
import 'package:trips/dashboard/annonce/publie.dart';
import 'package:trips/dashboard/app_drawer.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/champs.dart';
import 'package:trips/papier/defilement.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/papier/scenes.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/billets.dart';
import 'package:trips/widgets/connexion_requise.dart';
import 'package:trips/widgets/membre.dart';
import 'package:trips/widgets/navigation.dart';
import 'package:trips/widgets/souhaits.dart';
import 'package:trips/widgets/trips_motion.dart';
import 'package:trips/widgets/verification_requise.dart';

/// Publier un trajet : quatre étapes, et le billet qui s'imprime à côté.
class Annonce extends StatefulWidget {
  const Annonce({super.key});

  @override
  State<Annonce> createState() => _AnnonceState();
}

class _AnnonceState extends State<Annonce> {
  static const _titres = [
    'Le trajet',
    'La voiture et le prix',
    'À bord',
    'Relire et publier',
  ];

  final _scroll = SmoothScrollController();
  late final Brouillon _draft;
  final _forms = [for (var i = 0; i < 4; i++) GlobalKey<FormState>()];
  final _sheets = [for (var i = 0; i < 4; i++) GlobalKey()];
  final _top = GlobalKey();

  /// Garde les ciseaux là où ils en étaient quand on change d'étape.
  final _line = GlobalKey();

  int _step = 0;

  /// L'étape la plus avancée déjà ouverte.
  int _reached = 0;
  bool _checked = false;
  bool _sending = false;
  Trajet? _published;

  @override
  void initState() {
    super.initState();
    EspaceMembre.instance
      ..ouvrirVilles()
      ..ouvrirOffres()
      ..ouvrirSouhaites();
    souhaitAProposer.addListener(_onWish);
    // L'annonce écrite avant de se connecter reprend à la même étape.
    final resumed = EspaceMembre.instance.visiteur
        ? null
        : ApresConnexion.prendre<AnnonceEnAttente>();
    _draft = resumed?.brouillon ?? Brouillon();
    _step = _reached = resumed?.etape ?? 0;
    if (souhaitAProposer.value != null) scheduleMicrotask(_onWish);
  }

  /// Un trajet demandé par des passagers, choisi ici ou sur une autre page.
  void _onWish() {
    final wish = souhaitAProposer.value;
    if (wish == null || !mounted || _sending) return;
    // On ne vide pas la demande pendant qu'elle prévient ses abonnés.
    scheduleMicrotask(() => souhaitAProposer.value = null);
    _draft
      ..choisirDepart(wish.depart)
      ..choisirArrivee(wish.arrivee)
      ..changer(() => _draft.date = wish.jour);
    setState(() {
      _published = null;
      _step = 0;
      _checked = false;
    });
    _reveal(_top, always: true);
  }

  @override
  void dispose() {
    souhaitAProposer.removeListener(_onWish);
    _scroll.dispose();
    _draft.dispose();
    super.dispose();
  }

  /// Ramène [target] sous la barre quand il est sorti de l'écran.
  void _reveal(GlobalKey target, {bool always = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final box = target.currentContext?.findRenderObject();
      if (!mounted || box is! RenderBox || !_scroll.hasClients) return;
      final position = _scroll.position;
      final viewport = RenderAbstractViewport.of(box);
      final top = viewport.getOffsetToReveal(box, 0).offset - 26;
      final shown =
          top >= position.pixels &&
          top < position.pixels + position.viewportDimension * .45;
      if (shown && !always) return;
      final end = top.clamp(0.0, position.maxScrollExtent);
      if (reduceMotion(context)) {
        position.jumpTo(end);
      } else {
        unawaited(
          position.animateTo(
            end,
            duration: const Duration(milliseconds: 650),
            curve: Curves.easeInOutCubic,
          ),
        );
      }
    });
  }

  void _open(int step) {
    if (_sending) return;
    setState(() {
      _step = step;
      _reached = math.max(_reached, step);
      _checked = false;
    });
    // Une seule voiture : inutile de la faire choisir.
    final cars = EspaceMembre.instance.vehicules;
    if (step == 1 && _draft.voiture == null && cars.length == 1) {
      _draft.choisirVoiture(cars.single);
    }
    _reveal(_sheets[step]);
  }

  void _next() {
    FocusScope.of(context).unfocus();
    if (!(_forms[_step].currentState?.validate() ?? true)) {
      setState(() => _checked = true);
      _reveal(_sheets[_step]);
      return;
    }
    _open(_reached > _step ? _reached : _step + 1);
  }

  /// Un visiteur prépare son annonce librement. Il se connecte au moment de la
  /// publier, puis la retrouve telle quelle.
  Future<void> _askSignIn({required String titre}) => demanderConnexion(
    context,
    titre: titre,
    texte:
        'Votre annonce est gardée : vous la retrouvez telle quelle une fois '
        'connecté.',
    suite: AnnonceEnAttente(_draft.copie(), etape: _step),
  );

  Future<void> _publish() async {
    if (_sending) return;
    final session = TripsSession.instance;
    if (!session.signedIn) {
      await _askSignIn(titre: 'Connectez-vous pour publier');
      return;
    }
    if (session.email.isEmpty) {
      annoncer(
        context,
        'Ajoutez une adresse e-mail à votre profil pour publier un trajet.',
        erreur: true,
      );
      return;
    }
    // Carte d'identité et permis vérifiés par l'équipe.
    if (!await exigerVerification(context, conducteur: true) || !mounted) {
      return;
    }
    // L'heure a pu passer, une ville ou un lieu être retirés entre-temps.
    if (_draft.etapeIncomplete case final step?) {
      _open(step);
      setState(() => _checked = true);
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _forms[step].currentState?.validate(),
      );
      annoncer(
        context,
        step == 0
            ? 'Le trajet est à revoir : une réponse n’est plus valable.'
            : 'La voiture ou le prix est à compléter.',
        erreur: true,
      );
      return;
    }
    setState(() => _sending = true);
    final data = _draft.document(uid: session.uid, email: session.email);
    try {
      final saved = await Base.firestore.collection('annonces').add(data);
      if (!mounted) return;
      setState(() => _published = Trajet(saved.id, data));
      _reveal(_top, always: true);
    } on Object catch (error) {
      debugPrint('Publication impossible : $error');
      if (mounted) {
        final refused =
            error is FirebaseException && error.code == 'permission-denied';
        annoncer(
          context,
          refused
              ? 'La publication a été refusée : le prix maximum de ce trajet '
                    'a peut-être changé. Vérifiez votre prix, puis réessayez.'
              : 'La publication a échoué. Vérifiez votre connexion et '
                    'réessayez.',
          erreur: true,
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// Rouvre le formulaire. [filled] : tout est déjà rempli, sauf la date.
  void _restart(VoidCallback fill, {required bool filled}) {
    fill();
    setState(() {
      _published = null;
      _step = 0;
      _reached = filled && _draft.complete(1) ? 3 : 0;
      _checked = false;
    });
    _reveal(_top, always: true);
  }

  @override
  Widget build(BuildContext context) => SuiviEspace(
    builder: (context, espace) => PagePapier(
      route: annonceRoute,
      nom: 'Publier',
      publique: true,
      controller: _scroll,
      entete: const EnTetePage(
        titre: 'Publiez votre trajet',
        texte:
            'Vous prenez la route de toute façon. Remplissez les places '
            'libres et partagez les frais.',
        decor: Decor.annonce,
      ),
      children: [
        if (espace.visiteur)
          const NoteScotchee(
            icone: Icons.edit_note_rounded,
            titre: 'Préparez votre annonce sans compte',
            texte:
                'Vous vous connecterez au moment de la publier. Tout ce que '
                'vous écrivez ici sera gardé.',
          )
        else if (_published == null)
          const BandeauVerification(conducteur: true),
        KeyedSubtree(
          key: _top,
          child: switch (_published) {
            final trip? => TrajetPublie(
              key: ValueKey(trip.id),
              trajet: trip,
              onRetour: () => _restart(_draft.retour, filled: true),
              onAutre: () => _restart(_draft.vider, filled: false),
            ),
            null => LayoutBuilder(
              builder: (context, constraints) => constraints.maxWidth < 940
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        BilletReplie(_draft),
                        const SizedBox(height: 20),
                        _form(),
                      ],
                    )
                  : _Collant(
                      controller: _scroll,
                      gauche: _form(),
                      droite: BilletVivant(_draft),
                    ),
            ),
          },
        ),
        if (espace.souhaites.isNotEmpty)
          TrajetsDemandes(onProposer: (wish) => souhaitAProposer.value = wish),
        if (_recent(espace) case final trips when trips.isNotEmpty)
          _recents(trips),
      ],
    ),
  );

  // ---------------------------------------------------------------------------
  // Le formulaire
  // ---------------------------------------------------------------------------

  Widget _form() => ListenableBuilder(
    listenable: _draft,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < 4; i++) ...[
          if (i > 0) const SizedBox(height: 16),
          KeyedSubtree(
            key: _sheets[i],
            child: i == _step
                ? _current(i)
                : i <= _reached && i < 3
                ? _done(i)
                : _later(i),
          ),
        ],
      ],
    ),
  );

  Widget _title(int i, {Color color = TripsColors.ink, double size = 30}) =>
      Semantics(
        header: true,
        child: Text(
          _titres[i],
          style: TripsType.display(size, color: color, height: 1.05),
        ),
      );

  Widget _current(int i) => FadeSlideIn(
    key: ValueKey('étape $i'),
    offset: const Offset(0, 30),
    duration: TripsDurations.slow,
    child: GrandeFeuille(
      seed: i + 2,
      tape: true,
      child: Form(
        key: _forms[i],
        autovalidateMode: _checked
            ? AutovalidateMode.always
            : AutovalidateMode.disabled,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _title(i, size: MediaQuery.sizeOf(context).width < 600 ? 28 : 34),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 10),
                    child: LigneCoupee(
                      key: _line,
                      valeur: _draft.avance(_step),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Text(
                  'Étape ${i + 1} sur 4',
                  style: const TextStyle(
                    color: TripsColors.inkSoft,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            switch (i) {
              0 => EtapeTrajet(
                _draft,
                onConnexion: EspaceMembre.instance.visiteur
                    ? () => _askSignIn(
                        titre: 'Connectez-vous pour ajouter un lieu',
                      )
                    : null,
              ),
              1 => EtapeVoiture(_draft),
              2 => EtapeBord(_draft),
              _ => EtapeRelire(_draft),
            },
            const SizedBox(height: 30),
            if (i == 3)
              PaperButton(
                label: _sending ? 'Publication' : 'Publier le trajet',
                large: true,
                expanded: true,
                loading: _sending,
                onPressed: _publish,
              )
            else
              Align(
                alignment: Alignment.centerLeft,
                child: PaperButton(
                  label: 'Continuer',
                  large: true,
                  onPressed: _next,
                ),
              ),
          ],
        ),
      ),
    ),
  );

  String _summary(int i) => switch (i) {
    0 => [
      '${_draft.villeDepart} → ${_draft.villeArrivee}',
      if (_draft.date != null) jourRelatif(_draft.date),
      if (_draft.heure != null) PaperHeure.texte(_draft.heure!),
    ].join(', '),
    1 => [
      _draft.nom.text.trim(),
      pluriel(_draft.places, 'place'),
      if (_draft.prixSaisi case final price?) montant(price),
    ].join(', '),
    _ => _draft.preferences.join(', '),
  };

  Widget _done(int i) => PaperSheet(
    seed: i + 8,
    color: TripsColors.paper,
    padding: const EdgeInsets.fromLTRB(20, 15, 12, 15),
    onTap: () => _open(i),
    child: Row(
      children: [
        if (_draft.complete(i))
          const Icon(Icons.check_rounded, color: TripsColors.moss, size: 24)
        else
          const Icon(
            Icons.edit_outlined,
            color: TripsColors.tomatoDark,
            size: 24,
          ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title(i, size: 20),
              const SizedBox(height: 2),
              Text(
                _draft.complete(i) ? _summary(i) : 'À compléter',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: TripsColors.inkSoft,
                  fontSize: 15,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        CutLink(label: 'Modifier', onTap: () => _open(i)),
        const SizedBox(width: 8),
      ],
    ),
  );

  /// Une étape à venir : seulement son contour, comme une feuille pas encore
  /// découpée.
  Widget _later(int i) => CustomPaint(
    painter: PaperPainter((canvas, size) {
      final path = cutPaperPath(
        (Offset.zero & size).deflate(1),
        borderRadius: BorderRadius.circular(6),
        seed: i + 4,
      );
      final pen = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..color = TripsColors.ink.withValues(alpha: .42);
      for (final metric in path.computeMetrics()) {
        for (var at = 0.0; at < metric.length; at += 17) {
          canvas.drawPath(metric.extractPath(at, at + 10), pen);
        }
      }
    }, signature: i),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 17),
      child: _title(i, size: 20, color: TripsColors.inkSoft),
    ),
  );

  // ---------------------------------------------------------------------------
  // Les trajets récents
  // ---------------------------------------------------------------------------

  List<Trajet> _recent(EspaceMembre espace) {
    final epoch = DateTime(2000);
    return ([
          for (final trip in espace.trajets)
            if (trip.id != _published?.id) trip,
        ]..sort((a, b) => (b.publieLe ?? epoch).compareTo(a.publieLe ?? epoch)))
        .take(4)
        .toList();
  }

  Widget _recents(List<Trajet> trips) => Padding(
    padding: const EdgeInsets.only(top: 26),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TitreBloc(
          'Vos derniers trajets publiés',
          texte: 'Reprenez-en un : il ne restera que la date à choisir.',
          action: CutLink(
            label: 'Voir tous mes trajets',
            onTap: () => allerA(context, trajetsRoute),
          ),
        ),
        const SizedBox(height: 20),
        PaperSheet(
          seed: 21,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          child: Column(
            children: [
              for (final (i, trip) in trips.indexed) ...[
                if (i > 0) const CutDivider(height: 10),
                _recentLine(trip),
              ],
            ],
          ),
        ),
      ],
    ),
  );

  Widget _recentLine(Trajet trip) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 620;
      final route = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            trip.route,
            style: TripsType.display(21, height: 1.15, width: 88),
          ),
          const SizedBox(height: 3),
          Text(
            [
              majuscule(trip.quand),
              montant(trip.prix),
              if (trip.placesTotal > 0)
                '${trip.placesPrises} sur ${trip.placesTotal} '
                    '${trip.placesTotal > 1 ? 'places réservées' : 'place réservée'}',
            ].join(', '),
            style: const TextStyle(
              color: TripsColors.inkSoft,
              fontSize: 15,
              height: 1.4,
            ),
          ),
        ],
      );
      // Un départ passé que le conducteur n'a pas encore clos.
      final state = PaperTag(
        trip.actif && trip.heurePassee && trip.etat != EtatTrajet.enRoute
            ? 'Heure passée'
            : trip.etat.label,
        tone: FeuilleDeRoute.toneDe(trip.etat),
        hole: false,
      );
      final again = CutLink(
        label: 'Reprendre ce trajet',
        icon: Icons.replay_rounded,
        onTap: () => _restart(() => _draft.reprendre(trip), filled: true),
      );
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 15),
        child: compact
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  route,
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 16,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [state, again],
                  ),
                ],
              )
            : Row(
                children: [
                  Expanded(child: route),
                  const SizedBox(width: 16),
                  state,
                  const SizedBox(width: 24),
                  again,
                ],
              ),
      );
    },
  );
}

/// Deux colonnes dont la droite accompagne le défilement, sans jamais
/// descendre plus bas que la gauche.
class _Collant extends StatefulWidget {
  const _Collant({
    required this.controller,
    required this.gauche,
    required this.droite,
  });

  final ScrollController controller;
  final Widget gauche;
  final Widget droite;

  @override
  State<_Collant> createState() => _CollantState();
}

class _CollantState extends State<_Collant> {
  final _row = GlobalKey();
  final _side = GlobalKey();
  final _shift = ValueNotifier<double>(0);

  static const _margin = 24.0;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_follow);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_follow);
    _shift.dispose();
    super.dispose();
  }

  void _follow() {
    final row = _row.currentContext?.findRenderObject();
    final side = _side.currentContext?.findRenderObject();
    if (!mounted ||
        row is! RenderBox ||
        side is! RenderBox ||
        !row.hasSize ||
        !side.hasSize ||
        !widget.controller.hasClients) {
      return;
    }
    final position = widget.controller.position;
    final top = RenderAbstractViewport.of(row).getOffsetToReveal(row, 0).offset;
    final room = math.max(0.0, row.size.height - side.size.height);
    // Un billet plus haut que l'écran montre d'abord son bas.
    final tall = math.max(
      0.0,
      side.size.height + _margin * 2 - position.viewportDimension,
    );
    _shift.value = (position.pixels + _margin - top - tall).clamp(0.0, room);
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _follow());
    return NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _follow());
        return false;
      },
      child: Row(
        key: _row,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 8,
            child: SizeChangedLayoutNotifier(child: widget.gauche),
          ),
          const SizedBox(width: 40),
          Expanded(
            flex: 5,
            child: ValueListenableBuilder<double>(
              valueListenable: _shift,
              builder: (context, shift, child) =>
                  Transform.translate(offset: Offset(0, shift), child: child),
              child: RepaintBoundary(
                key: _side,
                child: SizeChangedLayoutNotifier(child: widget.droite),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
