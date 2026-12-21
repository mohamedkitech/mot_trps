import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/espace_membre.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/controller/verification_service.dart';
import 'package:trips/dashboard/app_drawer.dart';
import 'package:trips/dashboard/profil/carte_membre.dart';
import 'package:trips/dashboard/profil/etats.dart';
import 'package:trips/dashboard/profil/informations.dart';
import 'package:trips/dashboard/profil/voitures.dart';
import 'package:trips/dashboard/verification_compte.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/papier/scenes.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/avis.dart';
import 'package:trips/widgets/membre.dart';
import 'package:trips/widgets/navigation.dart';
import 'package:trips/widgets/trips_motion.dart';

/// Le profil du membre connecté : sa carte, ses vérifications, ses
/// informations, ses voitures, ses avis et ses derniers trajets.
class Profil extends StatefulWidget {
  const Profil({super.key});

  @override
  State<Profil> createState() => _ProfilState();
}

class _ProfilState extends State<Profil> {
  final _infoKey = GlobalKey();
  final _checksKey = GlobalKey();
  bool _editing = false;

  void _show(GlobalKey key) {
    final context = key.currentContext;
    if (context == null) return;
    Scrollable.ensureVisible(
      context,
      alignment: .12,
      duration: reduceMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 700),
      curve: Curves.easeInOutCubic,
    );
  }

  void _edit() {
    setState(() => _editing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) => _show(_infoKey));
  }

  void _verify({bool permis = false}) => unawaited(
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => VerificationCompte(permis: permis)),
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: TripsSession.instance,
    builder: (context, _) => SuiviEspace(
      builder: (context, espace) {
        final session = TripsSession.instance;
        final checks = Verifications.de(session);
        return PagePapier(
          route: profilRoute,
          nom: 'Profil',
          espace: 56,
          entete: EnTetePage(
            titre: session.name.isEmpty ? 'Votre profil' : session.name,
            texte:
                'Ce que les autres membres savent de vous avant de prendre la '
                'route.',
            decor: Decor.profil,
          ),
          children: [
            if (!session.loaded)
              const Chargement(nombre: 1, hauteur: 320, label: 'Votre profil')
            else ...[
              _Entree(
                session: session,
                espace: espace,
                checks: checks,
                onEdit: _edit,
                onChecks: () => _show(_checksKey),
                onIdentity: _verify,
              ),
              // Tout est contrôlé : la carte le dit déjà, sans autre feuille.
              if (!checks.completes)
                RevealOnScroll(
                  child: _Controles(
                    key: _checksKey,
                    session: session,
                    checks: checks,
                    onVerify: _verify,
                  ),
                ),
              DeuxColonnes(
                gauche: InformationsPersonnelles(
                  key: _infoKey,
                  modifie: _editing,
                  onModifier: (value) => setState(() => _editing = value),
                ),
                droite: const PreferencesVoyage(),
              ),
              MesVoitures(espace),
              _AvisRecus(espace),
              DeuxColonnes(
                gauche: _Historique(espace),
                droite: _Securite(session),
              ),
            ],
          ],
        );
      },
    ),
  );
}

// -----------------------------------------------------------------------------
// La carte et ce qui lui manque
// -----------------------------------------------------------------------------

class _Entree extends StatelessWidget {
  const _Entree({
    required this.session,
    required this.espace,
    required this.checks,
    required this.onEdit,
    required this.onChecks,
    required this.onIdentity,
  });

  final TripsSession session;
  final EspaceMembre espace;
  final Verifications checks;
  final VoidCallback onEdit;
  final VoidCallback onChecks;
  final VoidCallback onIdentity;

  @override
  Widget build(BuildContext context) {
    final profile = session.profile;
    bool has(String key) => texteDe(profile[key]).isNotEmpty;
    final parts = <(bool, String, VoidCallback?)>[
      (has('bio'), 'Écrire votre présentation', onEdit),
      (has('city'), 'Indiquer votre ville', onEdit),
      (
        naissanceDe(profile['birthDate']) != null || has('birthDate'),
        'Donner votre date de naissance',
        onEdit,
      ),
      (has('language'), 'Dire quelles langues vous parlez', onEdit),
      (checks.email.ok, 'Confirmer votre e-mail', onChecks),
      (checks.telephone.ok, 'Confirmer votre téléphone', onChecks),
      (
        checks.identite.ok,
        switch (checks.identite) {
          EtatVerif.enAttente => 'Identité en cours d’examen',
          EtatVerif.absente => 'Faire vérifier votre identité',
          _ => 'Corriger votre dossier d’identité',
        },
        checks.identite == EtatVerif.enAttente ? null : onIdentity,
      ),
    ];
    final missing = [
      for (final part in parts)
        if (!part.$1) part,
    ];
    final done = (parts.length - missing.length) / parts.length;
    return DeuxColonnes(
      flexGauche: 10,
      flexDroite: 7,
      gap: 46,
      sous: 960,
      gauche: CarteMembre(
        nom: session.name,
        ville: texteDe(profile['city']),
        depuis: dateDe(profile['createdAt']),
        roles: rolesDe(profile),
        verifie: session.isVerified,
        note: espace.note,
        avis: espace.avisRecus.length,
        conduits: espace.charge(Flux.trajets) ? espace.trajets.length : null,
        voyages: espace.charge(Flux.billets) ? espace.billets.length : null,
        photo: texteDe(profile['photoUrl']),
      ),
      droite: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TitreBloc(
            missing.isEmpty
                ? 'Votre carte est complète'
                : 'Votre carte est remplie à ${(done * 100).round()} %',
            texte: missing.isEmpty
                ? 'Les autres membres savent avec qui ils voyagent.'
                : 'Une carte complète rassure ceux qui hésitent à partir avec '
                      'vous.',
          ),
          const SizedBox(height: 10),
          LigneCoupee(valeur: done),
          if (missing.isNotEmpty) const SizedBox(height: 10),
          for (final (_, label, onTap) in missing)
            _Manque(label: label, onTap: onTap),
          if (checks.completes) ...[
            const SizedBox(height: 14),
            for (final (icon, label, value) in [
              (Icons.mail_outline_rounded, 'E-mail vérifié', session.email),
              (Icons.phone_outlined, 'Téléphone vérifié', session.phone),
              (Icons.badge_outlined, 'Identité vérifiée', ''),
              (Icons.directions_car_outlined, 'Permis vérifié', ''),
            ])
              _Acquis(icone: icon, label: label, valeur: value),
          ],
        ],
      ),
    );
  }
}

/// Une vérification réussie, en une ligne.
class _Acquis extends StatelessWidget {
  const _Acquis({
    required this.icone,
    required this.label,
    required this.valeur,
  });

  final IconData icone;
  final String label;
  final String valeur;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      children: [
        Icon(icone, size: 24, color: TripsColors.ink),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: TripsColors.ink,
                  fontSize: 17,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (valeur.isNotEmpty)
                Text(
                  valeur,
                  style: const TextStyle(
                    color: TripsColors.ink,
                    fontSize: 15.5,
                    height: 1.4,
                  ),
                ),
            ],
          ),
        ),
        const Icon(Icons.check_rounded, size: 26, color: TripsColors.ink),
      ],
    ),
  );
}

class _Manque extends StatelessWidget {
  const _Manque({required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            Icon(
              onTap == null ? Icons.hourglass_top_rounded : Icons.add_rounded,
              size: 21,
              color: TripsColors.ink,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: TripsColors.ink,
                  fontSize: 17,
                  height: 1.3,
                  fontWeight: onTap == null ? FontWeight.w500 : FontWeight.w700,
                ),
              ),
            ),
            if (onTap != null)
              const Icon(
                Icons.chevron_right_rounded,
                color: TripsColors.ink,
                size: 22,
              ),
          ],
        ),
      ),
    ),
  );
}

// -----------------------------------------------------------------------------
// Vérifications
// -----------------------------------------------------------------------------

class _Controles extends StatefulWidget {
  const _Controles({
    super.key,
    required this.session,
    required this.checks,
    required this.onVerify,
  });

  final TripsSession session;
  final Verifications checks;
  final void Function({bool permis}) onVerify;

  @override
  State<_Controles> createState() => _ControlesState();
}

class _ControlesState extends State<_Controles> {
  bool _busy = false;
  bool _linkSent = false;

  Future<void> _run(Future<String> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    String? message, problem;
    try {
      message = await action();
    } catch (error) {
      problem = raisonDe(error);
    }
    if (!mounted) return;
    setState(() => _busy = false);
    annoncer(context, message ?? majuscule(problem!), erreur: message == null);
  }

  static User get _user =>
      TripsSession.instance.user ??
      (throw StateError('reconnectez-vous, puis réessayez.'));

  Future<String> _sendLink() async {
    await _user.sendEmailVerification();
    if (mounted) setState(() => _linkSent = true);
    return 'Lien envoyé à ${TripsSession.instance.email}. Pensez à regarder '
        'dans les indésirables.';
  }

  Future<String> _confirm() async {
    await _user.reload();
    final fresh = FirebaseAuth.instance.currentUser;
    if (fresh == null || !fresh.emailVerified) {
      throw StateError(
        'l’e-mail n’est pas encore confirmé. Ouvrez le lien reçu, puis '
        'revenez ici.',
      );
    }
    // Les règles de la base lisent la confirmation dans le jeton.
    await fresh.getIdToken(true);
    await VerificationService().confirmerEmail(fresh.uid);
    return 'Votre e-mail est confirmé.';
  }

  @override
  Widget build(BuildContext context) {
    final checks = widget.checks;
    final session = widget.session;
    String about(EtatVerif state, {required String todo, required String ok}) =>
        switch (state) {
          EtatVerif.faite => ok,
          EtatVerif.enAttente =>
            'L’équipe YaPlace examine votre dossier. Le résultat s’affichera '
                'ici.',
          EtatVerif.absente => todo,
          _ => 'Votre dossier vous est revenu, à corriger.',
        };
    Widget file(EtatVerif state, String start, {bool permis = false}) =>
        PaperButton(
          label: switch (state) {
            EtatVerif.enAttente => 'Voir où il en est',
            EtatVerif.absente => start,
            _ => 'Corriger le dossier',
          },
          tone: state == EtatVerif.enAttente ? PaperTone.paper : PaperTone.sage,
          onPressed: () => widget.onVerify(permis: permis),
        );
    final rows = [
      _Controle(
        icone: Icons.mail_outline_rounded,
        titre: 'E-mail',
        texte: checks.email.ok
            ? session.email
            : session.email.isEmpty
            ? 'Aucune adresse sur ce compte.'
            : '${session.email}. Ouvrez le lien reçu, puis confirmez ici.',
        etat: checks.email,
        action: checks.email.ok || session.email.isEmpty
            ? null
            : Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  PaperButton(
                    label: _linkSent ? 'Renvoyer le lien' : 'Envoyer le lien',
                    tone: _linkSent ? PaperTone.paper : PaperTone.sage,
                    onPressed: _busy ? null : () => unawaited(_run(_sendLink)),
                  ),
                  PaperButton(
                    label: 'J’ai ouvert le lien',
                    tone: _linkSent ? PaperTone.sage : PaperTone.paper,
                    onPressed: _busy ? null : () => unawaited(_run(_confirm)),
                  ),
                ],
              ),
      ),
      _Controle(
        icone: Icons.phone_outlined,
        titre: 'Téléphone',
        texte: checks.telephone.ok
            ? session.phone.isEmpty
                  ? 'Votre numéro est confirmé.'
                  : session.phone
            : 'Votre numéro est confirmé par SMS à votre prochaine connexion.',
        etat: checks.telephone,
      ),
      _Controle(
        icone: Icons.badge_outlined,
        titre: 'Identité',
        texte: about(
          checks.identite,
          todo: 'Une pièce d’identité et un selfie suffisent.',
          ok: 'Votre pièce d’identité a été contrôlée.',
        ),
        etat: checks.identite,
        motif: checks.motifIdentite,
        action: checks.identite.ok
            ? null
            : file(checks.identite, 'Vérifier mon identité'),
      ),
      _Controle(
        icone: Icons.directions_car_outlined,
        titre: 'Permis de conduire',
        texte: about(
          checks.permis,
          todo: 'Utile si vous conduisez : recto et verso du permis.',
          ok: 'Votre permis a été contrôlé.',
        ),
        etat: checks.permis,
        motif: checks.motifPermis,
        action: checks.permis.ok
            ? null
            : file(checks.permis, 'Vérifier mon permis', permis: true),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TitreBloc('Vos vérifications'),
        const SizedBox(height: 18),
        PaperSheet(
          seed: 27,
          padding: EdgeInsets.symmetric(
            horizontal: MediaQuery.sizeOf(context).width < 600 ? 18 : 30,
            vertical: 8,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, row) in rows.indexed) ...[
                if (index > 0)
                  const Divider(height: 1, color: TripsColors.line),
                row,
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Controle extends StatelessWidget {
  const _Controle({
    required this.icone,
    required this.titre,
    required this.texte,
    required this.etat,
    this.motif = '',
    this.action,
  });

  final IconData icone;
  final String titre;
  final String texte;
  final EtatVerif etat;
  final String motif;
  final Widget? action;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= 760;
      final tag = PaperTag(
        etat.label,
        icon: switch (etat) {
          EtatVerif.faite => Icons.check_rounded,
          EtatVerif.enAttente => Icons.hourglass_top_rounded,
          EtatVerif.absente => null,
          _ => Icons.undo_rounded,
        },
        tone: switch (etat) {
          EtatVerif.faite => TagTone.solidSage,
          EtatVerif.enAttente => TagTone.kraft,
          EtatVerif.absente => TagTone.paper,
          _ => TagTone.tomato,
        },
      );
      final words = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 14,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(titre, style: TripsType.display(22)),
              tag,
            ],
          ),
          const SizedBox(height: 7),
          Text(
            insecable(texte),
            style: const TextStyle(
              color: TripsColors.inkSoft,
              fontSize: 16,
              height: 1.45,
            ),
          ),
          if (etat.rendu && motif.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Motif : $motif',
              style: const TextStyle(
                color: TripsColors.danger,
                fontSize: 16,
                height: 1.45,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          if (!wide && action != null) ...[const SizedBox(height: 14), action!],
        ],
      );
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Row(
          crossAxisAlignment: wide
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
          children: [
            Icon(icone, size: 30, color: TripsColors.moss),
            SizedBox(width: wide ? 24 : 16),
            Expanded(child: words),
            if (wide && action != null) ...[const SizedBox(width: 24), action!],
          ],
        ),
      );
    },
  );
}

// -----------------------------------------------------------------------------
// Avis reçus
// -----------------------------------------------------------------------------

class _AvisRecus extends StatefulWidget {
  const _AvisRecus(this.espace);

  final EspaceMembre espace;

  @override
  State<_AvisRecus> createState() => _AvisRecusState();
}

class _AvisRecusState extends State<_AvisRecus> {
  static const _few = 3;

  /// 0 : mes passagers parlent de moi. 1 : mes conducteurs.
  int? _tab;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final espace = widget.espace;
    final all = espace.avisRecus;
    final ready = espace.charge(Flux.avisRecus);
    final error = espace.erreur(Flux.avisRecus);
    final driving = [
      for (final item in all)
        if (!item.parConducteur) item,
    ];
    final riding = [
      for (final item in all)
        if (item.parConducteur) item,
    ];
    // On ouvre du côté où il y a quelque chose à lire.
    final tab = _tab ?? (driving.isEmpty && riding.isNotEmpty ? 1 : 0);
    final shown = tab == 0 ? driving : riding;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TitreBloc(
          'Avis reçus',
          texte:
              'Conducteurs et passagers se notent après chaque trajet terminé.',
        ),
        const SizedBox(height: 22),
        if (error != null && !ready)
          EtatErreur('Vos avis n’ont pas pu être lus : ${raisonDe(error)}')
        else if (!ready)
          const Chargement(nombre: 1, hauteur: 220, label: 'Vos avis')
        else ...[
          PaperTabs(
            selected: tab,
            tabs: [
              PaperTab('Quand je conduis', count: driving.length),
              PaperTab('En passager', count: riding.length),
            ],
            onChanged: (value) => setState(() {
              _tab = value;
              _all = false;
            }),
          ),
          PaperSheet(
            seed: 19,
            padding: EdgeInsets.all(
              MediaQuery.sizeOf(context).width < 600 ? 18 : 30,
            ),
            child: AnimatedSize(
              duration: reduceMotion(context)
                  ? Duration.zero
                  : TripsDurations.medium,
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: shown.isEmpty
                  ? EtatVide(
                      surPapier: true,
                      titre: 'Pas encore d’avis',
                      texte: tab == 0
                          ? 'Vos passagers pourront vous noter une fois le '
                                'trajet terminé.'
                          : 'Vos conducteurs pourront vous noter une fois le '
                                'trajet terminé.',
                    )
                  : DeuxColonnes(
                      key: ValueKey(tab),
                      flexGauche: 4,
                      flexDroite: 7,
                      gap: 34,
                      gauche: BilanAvis(shown),
                      droite: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final (index, item)
                              in (_all ? shown : shown.take(_few)).indexed) ...[
                            if (index > 0) const SizedBox(height: 14),
                            CarteAvis(item, plat: true),
                          ],
                          if (!_all && shown.length > _few) ...[
                            const SizedBox(height: 14),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton(
                                onPressed: () => setState(() => _all = true),
                                child: Text('Voir les ${shown.length} avis'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
            ),
          ),
        ],
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Derniers trajets
// -----------------------------------------------------------------------------

class _Historique extends StatefulWidget {
  const _Historique(this.espace);

  final EspaceMembre espace;

  @override
  State<_Historique> createState() => _HistoriqueState();
}

class _HistoriqueState extends State<_Historique> {
  int? _tab;

  /// Du plus récent départ au plus ancien.
  static int _latest(DateTime? a, DateTime? b) =>
      (b ?? DateTime(1970)).compareTo(a ?? DateTime(1970));

  @override
  Widget build(BuildContext context) {
    final espace = widget.espace;
    final trips = [...espace.trajets]
      ..sort((a, b) => _latest(a.departLe, b.departLe));
    final rides = [...espace.billets]
      ..sort((a, b) => _latest(a.departLe, b.departLe));
    final tab = _tab ?? (trips.isEmpty && rides.isNotEmpty ? 1 : 0);
    final flow = tab == 0 ? Flux.trajets : Flux.billets;
    final error = espace.erreur(flow);
    final taken = trips.fold(0, (total, trip) => total + trip.placesPrises);
    final rows = tab == 0
        ? [
            for (final trip in trips.take(4))
              _Ligne(
                route: trip.route,
                quand: trip.quand,
                etat: trip.etat.label,
                fini: !trip.actif,
                onTap: () => allerA(context, trajetsRoute),
              ),
          ]
        : [
            for (final ride in rides.take(4))
              _Ligne(
                route: ride.route,
                quand: '${ride.quand}, ${pluriel(ride.places, 'place')}',
                etat: ride.etat.label,
                fini: !ride.active,
                onTap: () => allerA(context, reservationRoute),
              ),
          ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TitreBloc('Vos trajets'),
        const SizedBox(height: 18),
        PaperTabs(
          selected: tab,
          tabs: [
            PaperTab('Publiés', count: trips.length),
            PaperTab('Réservés', count: rides.length),
          ],
          onChanged: (value) => setState(() => _tab = value),
        ),
        PaperSheet(
          seed: 33,
          padding: EdgeInsets.fromLTRB(
            MediaQuery.sizeOf(context).width < 600 ? 18 : 28,
            14,
            MediaQuery.sizeOf(context).width < 600 ? 18 : 28,
            20,
          ),
          child: !espace.charge(flow)
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: error == null
                      ? const Chargement(
                          nombre: 2,
                          hauteur: 60,
                          label: 'Vos trajets',
                        )
                      : EtatErreur(
                          'Vos trajets n’ont pas pu être lus : '
                          '${raisonDe(error)}',
                        ),
                )
              : rows.isEmpty
              ? EtatVide(
                  surPapier: true,
                  titre: tab == 0 ? 'Aucun trajet publié' : 'Aucun voyage',
                  texte: tab == 0
                      ? 'Publiez un trajet : il apparaîtra ici.'
                      : 'Réservez une place : elle apparaîtra ici.',
                  action: PaperButton(
                    label: tab == 0
                        ? 'Publier un trajet'
                        : 'Chercher un trajet',
                    tone: PaperTone.sage,
                    onPressed: () => allerA(
                      context,
                      tab == 0 ? annonceRoute : rechercherRoute,
                    ),
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (index, row) in rows.indexed) ...[
                      if (index > 0)
                        const Divider(height: 1, color: TripsColors.line),
                      row,
                    ],
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 18,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        PaperButton(
                          label: tab == 0
                              ? 'Tous mes trajets'
                              : 'Toutes mes réservations',
                          tone: PaperTone.sage,
                          onPressed: () => allerA(
                            context,
                            tab == 0 ? trajetsRoute : reservationRoute,
                          ),
                        ),
                        if (tab == 0 && taken > 0)
                          Text(
                            '${pluriel(taken, 'place réservée', plusieurs: 'places réservées')} '
                            'dans vos voitures',
                            style: const TextStyle(
                              color: TripsColors.muted,
                              fontSize: 15,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _Ligne extends StatelessWidget {
  const _Ligne({
    required this.route,
    required this.quand,
    required this.etat,
    required this.fini,
    required this.onTap,
  });

  final String route;
  final String quand;
  final String etat;
  final bool fini;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(route, style: TripsType.display(19, height: 1.15)),
                  const SizedBox(height: 4),
                  Text(
                    majuscule(quand),
                    style: const TextStyle(
                      color: TripsColors.muted,
                      fontSize: 15,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            PaperTag(
              etat,
              hole: false,
              tone: fini ? TagTone.paper : TagTone.sage,
            ),
          ],
        ),
      ),
    ),
  );
}

// -----------------------------------------------------------------------------
// Compte et sécurité
// -----------------------------------------------------------------------------

class _Securite extends StatefulWidget {
  const _Securite(this.session);

  final TripsSession session;

  @override
  State<_Securite> createState() => _SecuriteState();
}

class _SecuriteState extends State<_Securite> {
  bool _sending = false;

  Future<void> _password() async {
    final email = widget.session.email;
    setState(() => _sending = true);
    String? problem;
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
    } catch (error) {
      problem = raisonDe(error);
    }
    if (!mounted) return;
    setState(() => _sending = false);
    annoncer(
      context,
      problem == null
          ? 'Lien envoyé à $email. Il permet de choisir un nouveau mot de '
                'passe.'
          : 'Le lien n’est pas parti : $problem',
      erreur: problem != null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final email = widget.session.email;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TitreBloc('Votre compte'),
        const SizedBox(height: 18),
        PaperSheet(
          seed: 41,
          color: TripsColors.forest,
          padding: const EdgeInsets.all(28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Mot de passe',
                style: TripsType.display(22, color: TripsColors.paper),
              ),
              const SizedBox(height: 8),
              Text(
                email.isEmpty
                    ? 'Aucune adresse e-mail n’est associée à ce compte : vous '
                          'vous connectez avec votre téléphone.'
                    : 'Nous envoyons un lien à $email pour en choisir un '
                          'nouveau.',
                style: const TextStyle(
                  color: TripsColors.sageLight,
                  fontSize: 16,
                  height: 1.5,
                ),
              ),
              if (email.isNotEmpty) ...[
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: PaperButton(
                    label: 'Changer mon mot de passe',
                    icon: Icons.lock_reset_rounded,
                    tone: PaperTone.paper,
                    loading: _sending,
                    onPressed: _password,
                  ),
                ),
              ],
              const CutDivider(color: TripsColors.sageLight, height: 46),
              CutLink(
                label: 'Me déconnecter',
                icon: Icons.logout_rounded,
                color: TripsColors.paper,
                onTap: () => unawaited(seDeconnecter(context)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
