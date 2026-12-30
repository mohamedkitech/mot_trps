import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:trips/controller/base.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';

/// Cycle de vie d'un trajet : publié → commencé → terminé, ou annulé.
///
/// Le conducteur commence et termine ses trajets. Seul un administrateur peut
/// annuler un trajet ou une réservation. Les mêmes contraintes sont appliquées
/// côté serveur par `firestore.rules`.
class TrajetService {
  TrajetService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? Base.firestore;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _trips =>
      _firestore.collection('annonces');
  CollectionReference<Map<String, dynamic>> get _reservations =>
      _firestore.collection('reservations');

  /// Commence un trajet. Il n'accepte plus de réservation à partir de là.
  Future<void> commencerTrajet({
    required String tripId,
    required String driverId,
  }) async {
    final reference = _trips.doc(tripId);
    await _firestore.runTransaction((transaction) async {
      final data = (await transaction.get(reference)).data();
      _checkDriver(data, driverId);
      final status = data!['statut_annonce'];
      if (trajetEstAnnule(status)) {
        throw StateError('Ce trajet a été annulé.');
      }
      if (trajetEstTermine(status)) {
        throw StateError('Ce trajet est déjà terminé.');
      }
      if (trajetEstSuspendu(status)) {
        throw StateError('Ce trajet est suspendu par l’administration.');
      }
      if (trajetEstCommence(status)) return;
      final departure = Trajet(tripId, data).departLe;
      if (departure != null && departure.isAfter(DateTime.now())) {
        throw StateError(
          'Le trajet ne peut commencer qu’à l’heure du départ, '
          '${heureMinute(departure)}.',
        );
      }
      transaction.update(reference, {
        'statut_annonce': {
          ..._asMap(status),
          'activer': false,
          'annuler': false,
          'terminer': false,
          'commencer': true,
        },
        'commence_le': FieldValue.serverTimestamp(),
      });
    });
  }

  /// Le conducteur clôture son annonce : il part avec les passagers qui ont
  /// déjà réservé. L'annonce quitte la recherche et n'accepte plus de
  /// réservation ; le départ reste à l'heure prévue.
  Future<void> cloturerTrajet({
    required String tripId,
    required String driverId,
  }) async {
    final reference = _trips.doc(tripId);
    await _firestore.runTransaction((transaction) async {
      final data = (await transaction.get(reference)).data();
      _checkDriver(data, driverId);
      final status = data!['statut_annonce'];
      if (trajetEstAnnule(status)) throw StateError('Ce trajet a été annulé.');
      if (trajetEstTermine(status)) {
        throw StateError('Ce trajet est déjà terminé.');
      }
      if (trajetEstCommence(status)) {
        throw StateError('Ce trajet a déjà commencé.');
      }
      if (trajetEstSuspendu(status)) {
        throw StateError('Ce trajet est suspendu par l’administration.');
      }
      if (trajetEstCloture(status)) return;
      transaction.update(reference, {
        'statut_annonce': {..._asMap(status), 'cloture': true},
        'cloture_le': FieldValue.serverTimestamp(),
      });
    });
  }

  /// L'administration retire des places libres d'une annonce. Les places déjà
  /// réservées ne changent pas.
  Future<void> reduirePlaces({
    required String tripId,
    required String adminId,
    required int placesLibres,
    String motif = '',
  }) async {
    final reference = _trips.doc(tripId);
    await _firestore.runTransaction((transaction) async {
      await _checkAdmin(transaction, adminId);
      final data = (await transaction.get(reference)).data();
      if (data == null) throw StateError('Ce trajet n’existe plus.');
      final trip = Trajet(tripId, data);
      if (!trip.actif || trip.enRoute) {
        throw StateError(
          'Ce trajet ne prend plus de réservation : '
          '${trip.etat.label.toLowerCase()}.',
        );
      }
      if (placesLibres < 0 || placesLibres >= trip.placesLibres) {
        throw StateError(
          'Choisissez moins de places libres qu’aujourd’hui '
          '(${trip.placesLibres}).',
        );
      }
      transaction.update(reference, {
        'voiture.nb_places': placesLibres,
        'date_modification': FieldValue.serverTimestamp(),
        'adminHistory': FieldValue.arrayUnion([
          {
            'action': 'seats',
            'date': Timestamp.now(),
            'adminUid': adminId,
            'commentaire':
                'Places libres : ${trip.placesLibres}, puis $placesLibres.'
                '${motif.trim().isEmpty ? '' : ' ${motif.trim()}'}',
          },
        ]),
      });
    });
  }

  /// Termine un trajet commencé et toutes ses réservations, en une seule
  /// opération. C'est ce statut qui ouvre la notation des deux côtés.
  Future<void> terminerTrajet({
    required String tripId,
    required String driverId,
  }) async {
    // Aucune réservation ne peut s'ajouter entre cette lecture et la
    // transaction : un trajet commencé n'est plus réservable.
    final reservations = await _reservations
        .where('id_annonce', isEqualTo: tripId)
        .where('id_conducteur', isEqualTo: driverId)
        .get();
    final reference = _trips.doc(tripId);
    await _firestore.runTransaction((transaction) async {
      final data = (await transaction.get(reference)).data();
      _checkDriver(data, driverId);
      final status = data!['statut_annonce'];
      if (trajetEstAnnule(status)) {
        throw StateError('Ce trajet a été annulé.');
      }
      if (trajetEstTermine(status)) return;
      if (!trajetEstCommence(status)) {
        throw StateError('Commencez le trajet avant de le terminer.');
      }
      final current = [
        for (final reservation in reservations.docs)
          await transaction.get(reservation.reference),
      ];
      for (final reservation in current) {
        final value = reservation.data()?['statut_reservation'];
        if (!reservation.exists || !reservationEstActive(value)) continue;
        transaction.update(reservation.reference, {
          'statut_reservation': 'terminée',
          'terminee_le': FieldValue.serverTimestamp(),
        });
      }
      transaction.update(reference, {
        'statut_annonce': {
          ..._asMap(status),
          'activer': false,
          'annuler': false,
          'commencer': true,
          'terminer': true,
        },
        'termine_le': FieldValue.serverTimestamp(),
      });
    });
  }

  /// Annule un trajet et toutes ses réservations actives (admin uniquement).
  Future<void> annulerTrajet({
    required String tripId,
    required String adminId,
    required String motif,
  }) async {
    final reservations = await _reservations
        .where('id_annonce', isEqualTo: tripId)
        .get();
    final reference = _trips.doc(tripId);
    await _firestore.runTransaction((transaction) async {
      await _checkAdmin(transaction, adminId);
      final data = (await transaction.get(reference)).data();
      if (data == null) throw StateError('Ce trajet n’existe plus.');
      final status = data['statut_annonce'];
      if (trajetEstAnnule(status)) {
        throw StateError('Ce trajet est déjà annulé.');
      }
      if (trajetEstTermine(status)) {
        throw StateError('Un trajet terminé ne peut pas être annulé.');
      }
      final current = [
        for (final reservation in reservations.docs)
          await transaction.get(reservation.reference),
      ];
      final entry = _adminEntry(adminId, motif);
      for (final reservation in current) {
        final value = reservation.data()?['statut_reservation'];
        if (!reservation.exists || !reservationEstActive(value)) continue;
        transaction.update(reservation.reference, _cancelled(motif, entry));
      }
      transaction.update(reference, {
        'statut_annonce': {
          ..._asMap(status),
          'activer': false,
          'annuler': true,
          'terminer': false,
        },
        'annule_par': 'administrateur',
        'motif_annulation': motif,
        'annule_le': FieldValue.serverTimestamp(),
        'date_modification': FieldValue.serverTimestamp(),
        'adminHistory': FieldValue.arrayUnion([entry]),
      });
    });
  }

  /// Annule une réservation et libère ses places (admin uniquement).
  Future<void> annulerReservation({
    required String reservationId,
    required String adminId,
    required String motif,
  }) async {
    final reference = _reservations.doc(reservationId);
    await _firestore.runTransaction((transaction) async {
      await _checkAdmin(transaction, adminId);
      final data = (await transaction.get(reference)).data();
      if (data == null) throw StateError('Cette réservation n’existe plus.');
      if (!reservationEstActive(data['statut_reservation'])) {
        throw StateError('Cette réservation n’est plus active.');
      }
      final tripId = data['id_annonce']?.toString() ?? '';
      if (tripId.isNotEmpty) {
        final tripReference = _trips.doc(tripId);
        final trip = (await transaction.get(tripReference)).data();
        if (trip != null) {
          final places = _asInt(data['nombre_places']);
          final booked = _asInt(trip['nombre_reservations']);
          transaction.update(tripReference, {
            'voiture.nb_places':
                _asInt(_asMap(trip['voiture'])['nb_places']) + places,
            'nombre_reservations': booked > places ? booked - places : 0,
          });
        }
      }
      transaction.update(
        reference,
        _cancelled(motif, _adminEntry(adminId, motif)),
      );
    });
  }

  /// Annule une seule place d'un groupe (admin uniquement) : elle redevient
  /// libre et le total baisse. [rang] est la personne retirée, dans l'ordre de
  /// la réservation ; [placesLues], le nombre de places affiché à l'équipe : si
  /// la réservation a changé entre-temps, rien n'est annulé.
  Future<void> annulerPlace({
    required String reservationId,
    required String adminId,
    required int rang,
    required int placesLues,
    required String motif,
  }) async {
    final reference = _reservations.doc(reservationId);
    await _firestore.runTransaction((transaction) async {
      await _checkAdmin(transaction, adminId);
      final data = (await transaction.get(reference)).data();
      if (data == null) throw StateError('Cette réservation n’existe plus.');
      final resa = Resa(reservationId, data);
      if (!resa.active) {
        throw StateError('Cette réservation n’est plus active.');
      }
      if (resa.places != placesLues) {
        throw StateError(
          'Cette réservation vient de changer. Vérifiez-la, puis recommencez.',
        );
      }
      if (resa.places < 2) {
        throw StateError(
          'Il ne reste qu’une place : annulez la réservation entière.',
        );
      }
      final group = resa.voyageurs;
      if (rang < 0 || rang >= resa.places) {
        throw StateError('Choisissez la personne à retirer.');
      }
      final tripReference = resa.trajetId.isEmpty
          ? null
          : _trips.doc(resa.trajetId);
      final trip = tripReference == null
          ? null
          : (await transaction.get(tripReference)).data();
      if (trip != null) {
        final booked = _asInt(trip['nombre_reservations']);
        transaction.update(tripReference!, {
          'voiture.nb_places': _asInt(_asMap(trip['voiture'])['nb_places']) + 1,
          'nombre_reservations': booked > 0 ? booked - 1 : 0,
        });
      }
      final left = resa.places - 1;
      final named = rang < group.length;
      final who = named
          ? '${group[rang].nom(rang)} '
                '(${group[rang].categorie.label.toLowerCase()})'
          : 'Une place';
      transaction.update(reference, {
        'nombre_places': left,
        'prix_total': (resa.total * left / resa.places).round(),
        if (named)
          'voyageurs': [
            for (final (i, item) in group.indexed)
              if (i != rang) item.valeur,
          ],
        if (resa.aBord && resa.nombreABord > left) 'nombre_a_bord': left,
        'date_modification': FieldValue.serverTimestamp(),
        'adminHistory': FieldValue.arrayUnion([
          {
            'action': 'cancel_seat',
            'date': Timestamp.now(),
            'adminUid': adminId,
            'commentaire': '$who. $motif',
          },
        ]),
      });
    });
  }

  Map<String, dynamic> _cancelled(String motif, Map<String, dynamic> entry) => {
    'statut_reservation': 'annulée',
    'annule_par': 'administrateur',
    'annule_le': FieldValue.serverTimestamp(),
    'adminCancellationReason': motif,
    'adminHistory': FieldValue.arrayUnion([entry]),
  };

  Map<String, dynamic> _adminEntry(String adminId, String motif) => {
    'action': 'cancel',
    'date': Timestamp.now(),
    'adminUid': adminId,
    'commentaire': motif,
  };

  Future<void> _checkAdmin(Transaction transaction, String adminId) async {
    final profile = adminId.isEmpty
        ? null
        : (await transaction.get(_firestore.collection('users').doc(adminId)))
              .data();
    if (!roleEstAdmin(profile?['role'])) {
      throw StateError('Cette action est réservée aux administrateurs.');
    }
  }

  void _checkDriver(Map<String, dynamic>? data, String driverId) {
    if (data == null) throw StateError('Ce trajet n’existe plus.');
    if (driverId.isEmpty || data['id_conducteur']?.toString() != driverId) {
      throw StateError('Ce trajet ne vous appartient pas.');
    }
  }
}

bool roleEstAdmin(dynamic role) {
  final value = _normalized(role);
  return value == 'admin' || value == 'administrateur';
}

bool trajetEstCommence(dynamic status) =>
    status is Map && status['commencer'] == true;

bool trajetEstCloture(dynamic status) =>
    status is Map && status['cloture'] == true;

bool trajetEstSuspendu(dynamic status) =>
    status is Map && status['suspendu'] == true;

bool trajetEstTermine(dynamic status) => status is Map
    ? status['terminer'] == true ||
          status['terminee'] == true ||
          status['finished'] == true
    : _normalized(status).contains('termin') ||
          _normalized(status) == 'finished';

bool trajetEstAnnule(dynamic status) => status is Map
    ? status['annuler'] == true ||
          status['annulee'] == true ||
          status['annulée'] == true ||
          status['cancelled'] == true
    : _normalized(status).contains('annul') ||
          _normalized(status) == 'cancelled';

/// Vrai tant que la réservation n'est ni terminée, ni annulée, ni refusée.
bool reservationEstActive(dynamic status) {
  final value = _normalized(status);
  return ![
    'termin',
    'finish',
    'annul',
    'cancel',
    'refus',
    'reject',
  ].any(value.contains);
}

String _normalized(dynamic value) =>
    value?.toString().trim().toLowerCase() ?? '';

Map<String, dynamic> _asMap(dynamic value) => value is Map
    ? value.map((key, item) => MapEntry(key.toString(), item))
    : <String, dynamic>{};

int _asInt(dynamic value) =>
    value is num ? value.toInt() : int.tryParse(value?.toString() ?? '') ?? 0;
