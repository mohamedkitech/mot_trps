import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:trips/controller/base.dart';
import 'package:trips/controller/embarquement_service.dart';
import 'package:trips/controller/modeles.dart';

/// Réservation de places sur un trajet publié.
class ReservationService {
  ReservationService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? Base.firestore;

  final FirebaseFirestore _firestore;

  /// Réserve [places] et renvoie l'identifiant de la réservation. La place et
  /// la réservation sont écrites ensemble : deux passagers ne peuvent pas
  /// prendre le même siège. Le code d'embarquement naît avec elles, rangé à
  /// part : le conducteur ne peut pas le lire.
  Future<String> reserver({
    required String tripId,
    required int places,
    required String passengerId,
    required String passengerEmail,
    List<Voyageur> voyageurs = const [],
  }) async {
    final group = voyageurs.isEmpty
        ? List.filled(places, const Voyageur())
        : voyageurs;
    if (group.length != places) {
      throw StateError('Indiquez une personne par place.');
    }
    if (!group.any((item) => item.categorie.majeur)) {
      throw StateError(
        'Un enfant ou un mineur voyage avec au moins un adulte.',
      );
    }
    if (passengerId.isEmpty || passengerEmail.isEmpty) {
      throw StateError('Connectez-vous avec une adresse e-mail pour réserver.');
    }
    final reference = _firestore.collection('annonces').doc(tripId);
    final booking = _firestore.collection('reservations').doc();
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(reference);
      if (!snapshot.exists) {
        throw StateError('Ce trajet n’est plus disponible.');
      }
      final passenger = (await transaction.get(
        _firestore.collection('users').doc(passengerId),
      )).data();
      if (passenger?['identityVerified'] != true &&
          passenger?['compteVerifie'] != true) {
        throw StateError(
          'Votre carte d’identité doit être vérifiée avant de réserver.',
        );
      }
      final data = snapshot.data()!;
      final trip = Trajet(tripId, data);
      if (trip.conducteurId == passengerId) {
        throw StateError('C’est votre trajet : vous avez déjà votre place.');
      }
      if (trip.heurePassee) {
        throw StateError('Le départ de ce trajet est déjà passé.');
      }
      if (!trip.enLigne) {
        throw StateError('Ce trajet n’accepte plus de réservation.');
      }
      if (trip.placesLibres <= 0) {
        throw StateError('Toutes les places de ce trajet sont réservées.');
      }
      if (trip.placesLibres < places) {
        throw StateError(
          'Le nombre de places libres a changé. Choisissez à nouveau.',
        );
      }
      final departure = carteDe(data['ville_depart']);
      final arrival = carteDe(data['ville_arrivee']);
      transaction
        ..update(reference, {
          'voiture.nb_places': trip.placesLibres - places,
          'nombre_reservations': trip.placesPrises + places,
          // Les règles vérifient que ces places vont à cette réservation.
          'derniere_reservation': booking.id,
        })
        ..set(booking, {
          'id_annonce': tripId,
          'nombre_places': places,
          'prix_total': trip.prix * places,
          'statut_reservation': 'confirmée',
          'date_reservation': FieldValue.serverTimestamp(),
          'ville_depart': {
            'nom_ville_dep': departure['nom_ville_dep'],
            'lieu_depart': departure['lieu_depart'],
            'date_depart': departure['date_depart'],
            'heure_depart': departure['heure_depart'],
            if (departure['depart_at'] != null)
              'depart_at': departure['depart_at'],
          },
          'ville_arrivee': {
            'nom_ville_arr': arrival['nom_ville_arr'],
            'lieu_arrivee': arrival['lieu_arrivee'],
          },
          if (trip.conducteurId.isNotEmpty) 'id_conducteur': trip.conducteurId,
          'id_passager': passengerId,
          'email_passager': passengerEmail,
          'email_conducteur': trip.conducteurEmail,
          'voyageurs': [for (final item in group) item.valeur],
        })
        ..set(EmbarquementService.codeDans(booking), {
          'code': EmbarquementService.nouveauCode(),
          'cree_le': FieldValue.serverTimestamp(),
        });
    });
    return booking.id;
  }
}
