import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/administrateur/admin_widgets.dart';
import 'package:trips/administrateur/reservation.dart';
import 'package:trips/controller/base.dart';
import 'package:trips/controller/espace_admin.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/controller/souhait_service.dart';
import 'package:trips/controller/trajet_service.dart';
import 'package:trips/dashboard/voyages/commun.dart'
    show GesteVoiture, SceneVoiture;
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/papier/scenes.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/billets.dart';
import 'package:trips/widgets/voyageurs.dart';

/// Le registre des trajets : retrouver une annonce, lire sa fiche, la corriger,
/// la suspendre ou l'annuler.
class TrajetsAdmin extends StatefulWidget {
  const TrajetsAdmin({super.key});

  @override
  State<TrajetsAdmin> createState() => _TrajetsAdminState();
}

class _TrajetsAdminState extends State<TrajetsAdmin> {
  String _query = '';

  /// `null` montre tous les trajets.
  EtatTrajet? _filter;

  static String _summary(EspaceAdmin espace) {
    final trips = espace.trajets;
    if (trips.isEmpty) return 'Aucun trajet n’a encore été publié.';
    final driving = trips.where((trip) => trip.enRoute).length;
    final online = trips.where((trip) => trip.enLigne).length;
    final late = trips.where(_enRetard).length;
    return '${[if (driving > 0) '${pluriel(driving, 'voiture')} sur la route', '${online == 0 ? 'aucun trajet' : pluriel(online, 'trajet')} en ligne', if (late > 0) '${pluriel(late, 'départ')} dont l’heure est passée'].join(', ')}.'
        .replaceFirstMapped(RegExp('^.'), (m) => m[0]!.toUpperCase());
  }

  /// Ce qui roule, puis les prochains départs, puis les derniers passés.
  static List<Trajet> _sorted(List<Trajet> trips) {
    int rank(Trajet trip) => trip.enRoute
        ? 0
        : trip.actif && !trip.heurePassee
        ? 1
        : 2;
    return [...trips]..sort((a, b) {
      final order = rank(a).compareTo(rank(b));
      if (order != 0) return order;
      final dates = (a.departLe ?? DateTime(1970)).compareTo(
        b.departLe ?? DateTime(1970),
      );
      return rank(a) == 1 ? dates : -dates;
    });
  }

  @override
  Widget build(BuildContext context) => PageAdmin(
    titre: 'Trajets',
    decor: Decor.adminTrajets,
    flux: const [
      FluxAdmin.trajets,
      FluxAdmin.comptes,
      FluxAdmin.reservations,
      FluxAdmin.avis,
    ],
    texte: _summary,
    builder: (context, espace) {
      final found = [
        for (final trip in _sorted(espace.trajets))
          if (trouve(_query, [
            trip.villeDepart,
            trip.villeArrivee,
            espace.nomDe(trip.conducteurId, secours: trip.conducteurEmail),
            trip.immatriculation,
            trip.immatriculation.replaceAll(' ', ''),
          ]))
            trip,
      ];
      return [
        OutilsAdmin<EtatTrajet?>(
          indice: 'Ville, conducteur ou plaque',
          onRecherche: (text) => setState(() => _query = text),
          filtre: _filter,
          onFiltre: (value) => setState(() => _filter = value),
          filtres: [
            (null, 'Tous', found.length),
            for (final state in EtatTrajet.values)
              (
                state,
                switch (state) {
                  EtatTrajet.ouvert => 'Places libres',
                  EtatTrajet.complet => 'Complets',
                  EtatTrajet.cloture => 'Clôturés',
                  EtatTrajet.enRoute => 'En route',
                  EtatTrajet.termine => 'Terminés',
                  EtatTrajet.suspendu => 'Suspendus',
                  EtatTrajet.annule => 'Annulés',
                },
                found.where((trip) => trip.etat == state).length,
              ),
          ],
        ),
        ValueListenableBuilder(
          valueListenable: adminOccupe,
          builder: (context, busy, _) => Registre<Trajet>(
            // Une autre recherche reprend au début de la liste.
            key: ValueKey((_query, _filter)),
            elements: [
              for (final trip in found)
                if (_filter == null || trip.etat == _filter) trip,
            ],
            nom: 'trajet',
            sous: 720,
            colonnes: const [
              ('Conducteur', 6),
              ('Trajet', 7),
              ('Places prises', 4),
              ('Prix', 4),
              ('État', 5),
            ],
            cellules: (trip) => [
              CelluleCompte(
                trip.conducteurId,
                secours: texteOu(trip.conducteurEmail, 'Conducteur inconnu'),
                detail: trip.immatriculation,
              ),
              CelluleTexte(
                trip.route,
                detail: _enRetard(trip)
                    ? '${majuscule(trip.quand)}, pas commencé'
                    : majuscule(trip.quand),
              ),
              Sieges(
                prises: trip.placesPrises,
                total: trip.placesTotal,
                taille: 18,
              ),
              CelluleTexte(montant(trip.prix)),
              PaperTag(
                trip.etat.label,
                tone: FeuilleDeRoute.toneDe(trip.etat),
                hole: false,
              ),
            ],
            occupe: (trip) => busy == trip.id,
            actions: (trip) => [
              ActionLigne(
                Icons.description_outlined,
                'Ouvrir la fiche',
                () => ouvrirTrajet(context, trip.id),
              ),
              ..._actions(context, trip),
            ],
            onOuvrir: (trip) => ouvrirTrajet(context, trip.id),
            vide: espace.trajets.isEmpty
                ? const EtatVide(
                    titre: 'Aucun trajet publié',
                    texte: 'Les annonces des conducteurs apparaîtront ici.',
                  )
                : const EtatVide(
                    titre: 'Aucun trajet trouvé',
                    texte:
                        'Essayez une autre ville, un autre nom, ou choisissez '
                        'un autre état.',
                  ),
          ),
        ),
        if (espace.souhaits.isNotEmpty) ...[
          TitreBloc(
            'Trajets souhaités',
            texte:
                '${pluriel(espace.souhaits.fold(0, (total, wish) => total + wish.places), 'place demandée', plusieurs: 'places demandées')} '
                'par des passagers qui n’ont pas trouvé de départ.',
            taille: 26,
          ),
          ValueListenableBuilder(
            valueListenable: adminOccupe,
            builder: (context, busy, _) => Registre<Souhait>(
              elements: espace.souhaits,
              nom: 'trajet souhaité',
              noms: 'trajets souhaités',
              sous: 720,
              colonnes: const [('Passager', 6), ('Trajet', 7), ('Places', 3)],
              cellules: (wish) => [
                CelluleCompte(wish.membreId, secours: 'Membre inconnu'),
                CelluleTexte(
                  wish.route,
                  detail: majuscule(jourRelatif(wish.jour)),
                ),
                CelluleTexte(pluriel(wish.places, 'place')),
              ],
              occupe: (wish) => busy == wish.id,
              actions: (wish) => [
                ActionLigne(
                  Icons.close_rounded,
                  'Retirer ce souhait',
                  () => _retirerSouhait(context, wish),
                  danger: true,
                ),
              ],
              vide: const SizedBox.shrink(),
            ),
          ),
        ],
      ];
    },
  );
}

Future<void> _retirerSouhait(BuildContext context, Souhait wish) async {
  final sure = await confirmer(
    context,
    titre: 'Retirer ce trajet souhaité ?',
    texte: '${wish.route}, ${jourRelatif(wish.jour)}.',
    action: 'Retirer',
    danger: true,
  );
  if (!sure || !context.mounted) return;
  await executerSur(
    context,
    wish.id,
    () => SouhaitService().retirer(wish),
    succes: 'Trajet souhaité retiré.',
  );
}

/// L'heure du départ est passée et le conducteur n'a rien commencé.
bool _enRetard(Trajet trip) => trip.heurePassee && trip.enAttenteDeDepart;

// -----------------------------------------------------------------------------
// Pièces communes aux registres des trajets et des réservations
// -----------------------------------------------------------------------------

/// Le document sur lequel une action est en cours.
final adminOccupe = ValueNotifier<String>('');

/// Exécute une action sur un document, et le marque occupé pendant ce temps.
Future<bool> executerSur(
  BuildContext context,
  String id,
  Future<void> Function() operation, {
  required String succes,
}) async {
  if (adminOccupe.value.isNotEmpty) return false;
  adminOccupe.value = id;
  try {
    return await executer(context, operation, succes: succes);
  } finally {
    adminOccupe.value = '';
  }
}

/// Chaque mot de [query] se trouve quelque part dans [values], sans se soucier
/// des accents, des majuscules ni de la forme des apostrophes.
bool trouve(String query, Iterable<String> values) {
  String plain(String text) => sansAccents(text.replaceAll('’', "'"));
  final text = values.map(plain).join(' ');
  return plain(query).split(' ').every(text.contains);
}

/// Ce que l'équipe doit savoir d'un membre : qui il est, comment le joindre, ce
/// qu'on dit de lui.
class FicheMembre extends StatelessWidget {
  const FicheMembre({
    super.key,
    required this.titre,
    required this.id,
    required this.email,
    required this.conducteur,
  });

  final String titre;
  final String id;

  /// L'adresse notée sur l'annonce ou la réservation, si le compte a disparu.
  final String email;

  /// Le rôle sur ce voyage. Il choisit les avis qui comptent.
  final bool conducteur;

  @override
  Widget build(BuildContext context) {
    final espace = EspaceAdmin.instance;
    final account = espace.compte(id);
    final reviews = [
      for (final review in espace.avisSur(id))
        if (review.parConducteur != conducteur) review,
    ];
    final mail = texteOu(account?.email, email);
    return SectionFiche(
      titre,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: CelluleCompte(
            id,
            secours: texteOu(email, 'Compte inconnu'),
            detail: account == null ? 'Compte introuvable' : account.etat.label,
            taille: 48,
          ),
        ),
        Donnee(
          label: conducteur ? 'Note comme conducteur' : 'Note comme passager',
          valeur: reviews.isEmpty
              ? 'Aucun avis'
              : '${noteSur5(moyenneDe(reviews))} sur 5, ${pluriel(reviews.length, 'avis', plusieurs: 'avis')}',
        ),
        Donnee(
          label: 'Téléphone',
          valeur: texteOu(account?.telephone, 'Non renseigné'),
        ),
        Donnee(
          label: 'Adresse e-mail',
          valeur: mail.isEmpty ? 'Non renseignée' : mail,
        ),
        if (account?.depuis case final since?)
          Donnee(label: 'Inscription', valeur: dateLongue(since)),
      ],
    );
  }
}

/// Un avis, avec son auteur et la personne dont il parle.
class AvisLu extends StatelessWidget {
  const AvisLu(this.avis, {super.key});

  final Avis avis;

  @override
  Widget build(BuildContext context) {
    final espace = EspaceAdmin.instance;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PaperStars(avis.note.toDouble(), size: 19),
          const SizedBox(height: 8),
          CelluleTexte(
            '${espace.nomDe(avis.auteurId)} à ${espace.nomDe(avis.cibleId)}',
            detail: avis.le == null ? 'Non daté' : dateLongue(avis.le),
          ),
          if (avis.commentaire.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              insecable('« ${avis.commentaire} »'),
              style: const TextStyle(fontSize: 15.5, height: 1.5),
            ),
          ],
        ],
      ),
    );
  }
}

/// Un moment de la vie d'un trajet ou d'une réservation.
typedef Evenement = ({DateTime? le, String titre, String par, String texte});

/// Les décisions de l'équipe, telles que `adminHistory` les garde.
List<Evenement> decisionsDe(
  Map<String, dynamic> data,
  String Function(Map<String, dynamic> entry) titre,
) {
  final espace = EspaceAdmin.instance;
  return [
    if (data['adminHistory'] case final List<dynamic> entries)
      for (final entry in entries.map(carteDe))
        (
          le: dateDe(entry['date']),
          titre: titre(entry),
          par: espace.nomDe(
            texteDe(entry['adminUid']),
            secours: 'l’administration',
          ),
          texte: texteDe(entry['commentaire']),
        ),
  ];
}

/// L'histoire, du plus récent au plus ancien, le long d'un fil.
class Historique extends StatelessWidget {
  const Historique(this.evenements, {super.key});

  final List<Evenement> evenements;

  @override
  Widget build(BuildContext context) {
    final items = [...evenements]
      ..sort(
        (a, b) => (b.le ?? DateTime(1970)).compareTo(a.le ?? DateTime(1970)),
      );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const CutDivider(height: 34),
        Semantics(
          header: true,
          child: Text('Historique', style: TripsType.display(22)),
        ),
        const SizedBox(height: 12),
        for (final (i, item) in items.indexed)
          CustomPaint(
            painter: PaperPainter((canvas, size) {
              if (i < items.length - 1) {
                canvas.drawLine(
                  const Offset(7, 20),
                  Offset(7, size.height + 4),
                  Paint()
                    ..color = TripsColors.sage
                    ..strokeWidth = 2.4,
                );
              }
              canvas.drawCircle(
                const Offset(7, 11),
                6,
                Paint()
                  ..color = i == 0 ? TripsColors.tomato : TripsColors.sageMid,
              );
            }, signature: (i, items.length)),
            child: Padding(
              padding: const EdgeInsets.only(left: 30, bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CelluleTexte(
                    item.titre,
                    detail: item.par.isEmpty
                        ? horodate(item.le)
                        : '${horodate(item.le)}, par ${item.par}',
                  ),
                  if (item.texte.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      insecable(item.texte),
                      style: const TextStyle(fontSize: 15.5, height: 1.45),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Décisions
// -----------------------------------------------------------------------------

/// Ce que l'équipe peut faire d'un trajet dans son état actuel.
List<ActionLigne> _actions(BuildContext context, Trajet trip) {
  final open = trip.enAttenteDeDepart;
  return [
    if (open && trip.placesLibres > 0)
      ActionLigne(
        Icons.event_seat_outlined,
        'Diminuer les places',
        () => montrerFeuille<void>(
          context,
          label: 'les places',
          builder: (_) => _Places(trip, page: context),
        ),
      ),
    if (open) ...[
      ActionLigne(
        Icons.edit_outlined,
        'Modifier le prix ou la plaque',
        () => montrerFeuille<void>(
          context,
          label: 'la modification',
          builder: (_) => _Modifier(trip, page: context),
        ),
      ),
      ActionLigne(
        Icons.pause_circle_outline_rounded,
        'Suspendre',
        () => _suspendre(context, trip, suspendre: true),
      ),
    ],
    if (trip.cloture && trip.actif && !trip.enRoute)
      ActionLigne(
        Icons.lock_open_rounded,
        'Rouvrir les réservations',
        () => _rouvrir(context, trip),
      ),
    if (trip.suspendu && trip.actif && !trip.enRoute)
      ActionLigne(
        Icons.play_circle_outline_rounded,
        'Remettre en ligne',
        () => _suspendre(context, trip, suspendre: false),
      ),
    if (trip.actif)
      ActionLigne(
        Icons.event_busy_outlined,
        'Annuler le trajet',
        () => _annuler(context, trip),
        danger: true,
      ),
  ];
}

DocumentReference<Map<String, dynamic>> _document(Trajet trip) =>
    Base.firestore.collection('annonces').doc(trip.id);

Map<String, dynamic> _entree(String action, {String commentaire = ''}) => {
  'action': action,
  'date': Timestamp.now(),
  'adminUid': TripsSession.instance.uid,
  if (commentaire.isNotEmpty) 'commentaire': commentaire,
};

Future<void> _suspendre(
  BuildContext context,
  Trajet trip, {
  required bool suspendre,
}) async {
  final sure = await confirmer(
    context,
    titre: suspendre ? 'Suspendre ce trajet ?' : 'Remettre en ligne ?',
    texte: suspendre
        ? 'Il disparaît de la recherche et le conducteur ne peut plus le '
              'commencer. Les réservations déjà faites ne changent pas. La '
              'décision reste dans l’historique.'
        : 'Le trajet redevient visible dans la recherche et le conducteur peut '
              'le commencer. La décision reste dans l’historique.',
    action: suspendre ? 'Suspendre le trajet' : 'Remettre en ligne',
    danger: suspendre,
  );
  if (!sure || !context.mounted) return;
  await executerSur(
    context,
    trip.id,
    () => Base.firestore.runTransaction((transaction) async {
      // Le conducteur a pu commencer le trajet entre-temps : on relit l'état.
      final data = (await transaction.get(_document(trip))).data();
      if (data == null) throw StateError('Ce trajet n’existe plus.');
      final current = Trajet(trip.id, data);
      if (!current.actif || current.enRoute) {
        throw StateError(
          'Ce trajet a changé entre-temps : ${current.etat.label.toLowerCase()}.',
        );
      }
      transaction.update(_document(trip), {
        'statut_annonce': {
          ...carteDe(data['statut_annonce']),
          'suspendu': suspendre,
          'activer': !suspendre,
        },
        'date_modification': FieldValue.serverTimestamp(),
        'adminHistory': FieldValue.arrayUnion([
          _entree(suspendre ? 'suspend' : 'reactivate'),
        ]),
      });
    }),
    succes: suspendre ? 'Trajet suspendu.' : 'Trajet remis en ligne.',
  );
}

Future<void> _rouvrir(BuildContext context, Trajet trip) async {
  final sure = await confirmer(
    context,
    titre: 'Rouvrir les réservations ?',
    texte:
        'Le conducteur avait clôturé cette annonce. Elle revient dans la '
        'recherche avec ses places libres.',
    action: 'Rouvrir',
  );
  if (!sure || !context.mounted) return;
  await executerSur(
    context,
    trip.id,
    () => _document(trip).update({
      'statut_annonce.cloture': false,
      'date_modification': FieldValue.serverTimestamp(),
      'adminHistory': FieldValue.arrayUnion([_entree('reopen')]),
    }),
    succes: 'Réservations rouvertes.',
  );
}

Future<void> _annuler(BuildContext context, Trajet trip) async {
  final bookings = EspaceAdmin.instance
      .reservationsDe(trip.id)
      .where((resa) => resa.active)
      .length;
  final reason = await demanderMotif(
    context,
    titre: 'Annuler ce trajet ?',
    texte:
        '${trip.route}, ${trip.quand}. '
        '${switch (bookings) {
          0 => 'Personne n’a réservé.',
          1 => 'La réservation de ce trajet sera annulée aussi.',
          _ => 'Ses $bookings réservations seront annulées aussi.',
        }} '
        'Une annulation est définitive.',
    action: 'Annuler le trajet',
    label: 'Motif de l’annulation',
    suggestions: const [
      'Demande du conducteur',
      'Panne du véhicule',
      'Route coupée',
      'Annonce non conforme',
    ],
  );
  if (reason == null || !context.mounted) return;
  await executerSur(
    context,
    trip.id,
    () => TrajetService().annulerTrajet(
      tripId: trip.id,
      adminId: TripsSession.instance.uid,
      motif: reason,
    ),
    succes: bookings == 0
        ? 'Trajet annulé.'
        : 'Trajet annulé, avec ${pluriel(bookings, 'réservation')}.',
  );
}

/// Retirer des places libres d'une annonce. Les réservations faites restent.
class _Places extends StatefulWidget {
  const _Places(this.trajet, {required this.page});

  final Trajet trajet;
  final BuildContext page;

  @override
  State<_Places> createState() => _PlacesState();
}

class _PlacesState extends State<_Places> {
  late int _free = widget.trajet.placesLibres - 1;
  final _reason = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final trip = widget.trajet;
    setState(() => _busy = true);
    final done = await executerSur(
      widget.page,
      trip.id,
      () => TrajetService().reduirePlaces(
        tripId: trip.id,
        adminId: TripsSession.instance.uid,
        placesLibres: _free,
        motif: _reason.text,
      ),
      succes: _free == 0
          ? 'Plus aucune place libre : le trajet est complet.'
          : 'Il reste ${pluriel(_free, 'place libre', plusieurs: 'places libres')}.',
    );
    if (!mounted) return;
    if (done) {
      Navigator.of(context).pop();
    } else {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final trip = widget.trajet;
    return CorpsFeuille(
      titre: 'Diminuer les places',
      texte:
          '${trip.route}, ${trip.quand}. ${pluriel(trip.placesPrises, 'place réservée', plusieurs: 'places réservées')} '
          '(elles ne changent pas), ${pluriel(trip.placesLibres, 'place libre', plusieurs: 'places libres')} '
          'aujourd’hui.',
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Retour'),
        ),
        PaperButton(
          label: 'Enregistrer',
          tone: PaperTone.forest,
          loading: _busy,
          onPressed: _busy ? null : _save,
        ),
      ],
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Places libres après la modification',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
            PaperStepper(
              label: 'places libres',
              value: _free,
              min: 0,
              max: trip.placesLibres - 1,
              onChanged: (value) => setState(() => _free = value),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Sieges(
          prises: trip.placesPrises,
          total: trip.placesPrises + _free,
          taille: 22,
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _reason,
          enabled: !_busy,
          maxLength: 200,
          decoration: const InputDecoration(labelText: 'Motif (facultatif)'),
        ),
      ],
    );
  }
}

/// Corriger le prix ou la plaque d'une annonce.
class _Modifier extends StatefulWidget {
  const _Modifier(this.trajet, {required this.page});

  final Trajet trajet;
  final BuildContext page;

  @override
  State<_Modifier> createState() => _ModifierState();
}

class _ModifierState extends State<_Modifier> {
  late final _price = TextEditingController(
    text: nombre(widget.trajet.prix).replaceAll(RegExp(r'\s'), ''),
  );
  late final _plate = TextEditingController(
    text: widget.trajet.immatriculation,
  );
  String? _priceError;
  bool _busy = false;

  @override
  void dispose() {
    _price.dispose();
    _plate.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final trip = widget.trajet;
    final price = num.tryParse(
      _price.text.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.'),
    );
    if (price == null || price <= 0) {
      setState(() => _priceError = 'Indiquez un prix supérieur à zéro.');
      return;
    }
    final plate = _plate.text.trim();
    final changes = [
      if (price != trip.prix)
        'Prix : ${montant(trip.prix)}, puis ${montant(price)}.',
      if (plate != trip.immatriculation)
        'Plaque : ${texteOu(trip.immatriculation, 'non précisée')}, puis '
            '${texteOu(plate, 'non précisée')}.',
    ];
    if (changes.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _busy = true);
    final done = await executerSur(
      widget.page,
      trip.id,
      () => _document(trip).update({
        'voiture.prix': price == price.roundToDouble() ? price.toInt() : price,
        'voiture.immatriculation': plate,
        'date_modification': FieldValue.serverTimestamp(),
        'adminHistory': FieldValue.arrayUnion([
          _entree('edit', commentaire: changes.join(' ')),
        ]),
      }),
      succes: 'Trajet modifié.',
    );
    if (!mounted) return;
    if (done) {
      Navigator.of(context).pop();
    } else {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => CorpsFeuille(
    titre: 'Modifier le trajet',
    texte:
        '${widget.trajet.route}, ${widget.trajet.quand}. Les réservations déjà '
        'faites gardent leur montant.',
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Retour'),
      ),
      PaperButton(
        label: 'Enregistrer',
        tone: PaperTone.forest,
        loading: _busy,
        onPressed: _busy ? null : _save,
      ),
    ],
    children: [
      TextField(
        controller: _price,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9., ]')),
        ],
        onChanged: (_) {
          if (_priceError != null) setState(() => _priceError = null);
        },
        decoration: InputDecoration(
          labelText: 'Prix par place',
          suffixText: 'FCFA',
          errorText: _priceError,
        ),
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _plate,
        textCapitalization: TextCapitalization.characters,
        onSubmitted: (_) => _save(),
        decoration: const InputDecoration(labelText: 'Plaque'),
      ),
    ],
  );
}

// -----------------------------------------------------------------------------
// Fiche
// -----------------------------------------------------------------------------

/// Ouvre la fiche d'un trajet. Elle suit la base en direct.
Future<void> ouvrirTrajet(BuildContext context, String id) =>
    montrerFeuille<void>(
      context,
      label: 'la fiche du trajet',
      largeur: 860,
      builder: (_) => ListenableBuilder(
        listenable: Listenable.merge([EspaceAdmin.instance, adminOccupe]),
        builder: (_, _) {
          final trip = EspaceAdmin.instance.trajetDe(id);
          return trip == null
              ? const CorpsFeuille(
                  titre: 'Trajet introuvable',
                  texte: 'Cette annonce n’existe plus.',
                )
              : _Fiche(trip, page: context);
        },
      ),
    );

class _Fiche extends StatelessWidget {
  const _Fiche(this.trajet, {required this.page});

  final Trajet trajet;

  /// La page sous la fiche, pour en ouvrir une autre à sa place.
  final BuildContext page;

  static String _action(Map<String, dynamic> entry) =>
      switch (texteDe(entry['action'])) {
        'cancel' => 'Trajet annulé',
        'suspend' => 'Trajet suspendu',
        'reactivate' => 'Trajet remis en ligne',
        'edit' => 'Annonce corrigée',
        'seats' => 'Places diminuées',
        'reopen' => 'Réservations rouvertes',
        final other => texteOu(majuscule(other), 'Décision'),
      };

  List<Evenement> _history(String driver) {
    final data = trajet.data;
    final decisions = decisionsDe(data, _action);
    final cancelled =
        data['adminHistory'] is List &&
        (data['adminHistory'] as List).any(
          (entry) => carteDe(entry)['action'] == 'cancel',
        );
    final edited = dateDe(data['date_modification']);
    Evenement at(DateTime? date, String title, {String by = ''}) =>
        (le: date, titre: title, par: by, texte: '');
    return [
      ...decisions,
      if (trajet.publieLe case final date?)
        at(date, 'Annonce publiée', by: driver),
      if (dateDe(data['commence_le']) case final date?)
        at(date, 'Trajet commencé', by: driver),
      if (dateDe(data['termine_le'] ?? data['date_fin']) case final date?)
        at(date, 'Trajet terminé'),
      if (dateDe(data['annule_le']) case final date? when !cancelled)
        at(date, 'Trajet annulé'),
      // Une décision de l'équipe date aussi la modification : on ne la dit
      // qu'une fois.
      if (edited != null &&
          !decisions.any(
            (item) =>
                item.le != null &&
                item.le!.difference(edited).abs() < const Duration(minutes: 2),
          ))
        at(edited, 'Dernière modification'),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final trip = trajet;
    final espace = EspaceAdmin.instance;
    final driver = espace.nomDe(
      trip.conducteurId,
      secours: texteOu(trip.conducteurEmail, 'Conducteur inconnu'),
    );
    final bookings = espace.reservationsDe(trip.id);
    final reviews = [
      for (final review in espace.avisSur(trip.conducteurId))
        if (!review.parConducteur) review,
    ];
    final reason = texteDe(trip.data['motif_annulation']);
    final busy = adminOccupe.value == trip.id;
    return CorpsFeuille(
      titre: trip.departLe == null
          ? 'Départ à confirmer'
          : 'Départ ${trip.quand}',
      actions: [
        for (final action in _actions(page, trip))
          PaperButton(
            label: action.label,
            icon: action.icone,
            tone: action.danger ? PaperTone.tomato : PaperTone.paper,
            loading: busy && action.danger,
            onPressed: busy ? null : action.onTap,
          ),
      ],
      children: [
        if (trip.annule) ...[
          NoteScotchee(
            ton: NoteTon.alerte,
            ruban: false,
            icone: Icons.event_busy_outlined,
            titre: 'Trajet annulé',
            texte: reason.isEmpty ? 'Aucun motif n’a été noté.' : reason,
          ),
          const SizedBox(height: 22),
        ] else if (trip.etat == EtatTrajet.cloture) ...[
          const NoteScotchee(
            ruban: false,
            icone: Icons.lock_clock_outlined,
            titre: 'Réservations clôturées par le conducteur',
            texte:
                'Il part avec les passagers qui ont déjà réservé. L’annonce '
                'n’apparaît plus dans la recherche.',
          ),
          const SizedBox(height: 22),
        ] else if (trip.etat == EtatTrajet.suspendu) ...[
          const NoteScotchee(
            ton: NoteTon.attente,
            ruban: false,
            icone: Icons.pause_circle_outline_rounded,
            titre: 'Trajet suspendu',
            texte: 'Il n’apparaît plus dans la recherche et ne peut pas commencer.',
          ),
          const SizedBox(height: 22),
        ] else if (_enRetard(trip)) ...[
          const NoteScotchee(
            ton: NoteTon.attente,
            ruban: false,
            icone: Icons.schedule_rounded,
            titre: 'L’heure du départ est passée',
            texte: 'Le conducteur n’a pas encore commencé ce trajet.',
          ),
          const SizedBox(height: 22),
        ],
        DeuxColonnes(
          sous: 640,
          flexGauche: 1,
          flexDroite: 1,
          gauche: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RouteThread(
                from: trip.villeDepart,
                to: trip.villeArrivee,
                fromDetail: trip.lieuDepart,
                toDetail: trip.lieuArrivee,
                size: 25,
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  PaperTag(
                    trip.etat.label,
                    tone: FeuilleDeRoute.toneDe(trip.etat),
                    hole: false,
                  ),
                  for (final preference in trip.preferences)
                    PaperTag(preference, tone: TagTone.paper),
                ],
              ),
            ],
          ),
          droite: SceneVoiture(
            couleur: trip.couleur,
            ville: trip.termine ? trip.villeArrivee : trip.villeDepart,
            passagers: trip.annule ? 0 : trip.placesPrises,
            geste: trip.enRoute
                ? GesteVoiture.part
                : trip.termine
                ? GesteVoiture.arrive
                : GesteVoiture.garee,
          ),
        ),
        SectionFiche(
          'L’annonce',
          children: [
            Donnee(label: 'Prix par place', valeur: montant(trip.prix)),
            Donnee(
              label: 'Places',
              valeur:
                  '${trip.placesPrises} ${trip.placesPrises > 1 ? 'prises' : 'prise'} '
                  'sur ${trip.placesTotal}, '
                  '${trip.placesLibres == 0 ? 'aucune libre' : pluriel(trip.placesLibres, 'libre')}',
            ),
            Donnee(label: 'Date du départ', valeur: horodate(trip.departLe)),
            Donnee(
              label: 'Voiture',
              valeur: [
                trip.voiture,
                if (trip.couleur.isNotEmpty) trip.couleur.toLowerCase(),
              ].join(', '),
            ),
            Donnee(
              label: 'Plaque',
              valeur: texteOu(trip.immatriculation, 'Non précisée'),
            ),
          ],
        ),
        FicheMembre(
          titre: 'Le conducteur',
          id: trip.conducteurId,
          email: trip.conducteurEmail,
          conducteur: true,
        ),
        SectionFiche(
          'Les passagers',
          min: 800,
          children: [
            if (bookings.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'Personne n’a réservé ce trajet.',
                  style: TextStyle(fontSize: 16, height: 1.5),
                ),
              ),
            for (final resa in bookings)
              _Passager(
                resa,
                onTap: () {
                  Navigator.of(context).pop();
                  ouvrirReservation(page, resa.id);
                },
              ),
          ],
        ),
        SectionFiche(
          'Avis sur ${espace.compte(trip.conducteurId)?.prenom ?? 'le conducteur'}',
          min: 260,
          children: [
            if (reviews.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'Aucun passager ne l’a encore noté.',
                  style: TextStyle(fontSize: 16, height: 1.5),
                ),
              ),
            for (final review in reviews.take(6)) AvisLu(review),
          ],
        ),
        Historique(_history(driver)),
      ],
    );
  }
}

/// Un passager du trajet. La ligne ouvre sa réservation.
class _Passager extends StatelessWidget {
  const _Passager(this.resa, {required this.onTap});

  final Resa resa;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(TripsRadii.md),
    hoverColor: TripsColors.greenTint,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
      child: Row(
        children: [
          Expanded(
            child: CelluleCompte(
              resa.passagerId,
              secours: texteOu(resa.passagerEmail, 'Passager inconnu'),
              detail:
                  '${pluriel(resa.places, 'place')}, ${montant(resa.total)}'
                  '${resa.faiteLe == null ? '' : ', réservé le ${dateLongue(resa.faiteLe)}'}',
            ),
          ),
          const SizedBox(width: 12),
          if (resa.aBord && !resa.annulee) ...[
            EtiquetteABord(resa),
            const SizedBox(width: 8),
          ],
          PaperTag(resa.etat.label, tone: toneResa(resa.etat), hole: false),
        ],
      ),
    ),
  );
}
