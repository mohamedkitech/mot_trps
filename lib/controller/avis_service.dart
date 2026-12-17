import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:trips/controller/base.dart';
import 'package:trips/controller/modeles.dart';

/// Une personne à noter après un trajet terminé.
class AvisAFaire {
  const AvisAFaire({
    required this.trajetId,
    required this.cibleId,
    required this.cibleConduisait,
    required this.resas,
  });

  final String trajetId;
  final String cibleId;

  /// Vrai : un passager note son conducteur. Faux : l'inverse.
  final bool cibleConduisait;
  final List<Resa> resas;

  Resa get resa => resas.first;
  String get route => resa.route;
  DateTime? get le => resa.departLe;
  String get cle => '$trajetId-$cibleId';

  /// Ce qu'on évalue, selon le rôle de la personne notée.
  List<String> get criteres => cibleConduisait
      ? const [
          'Ponctualité',
          'Conduite',
          'Communication',
          'Confort du trajet',
          'Respect des informations publiées',
        ]
      : const [
          'Ponctualité',
          'Politesse',
          'Communication',
          'Respect du véhicule',
        ];
}

/// Publication des avis, dans les deux sens : le passager note le conducteur
/// et le conducteur note chaque passager.
class AvisService {
  AvisService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? Base.firestore;

  static const longueurMax = 500;

  final FirebaseFirestore _firestore;

  Future<void> publier({
    required AvisAFaire avis,
    required String auteurId,
    required int note,
    required Map<String, int> criteres,
    required String commentaire,
  }) async {
    final driverId = avis.cibleConduisait ? avis.cibleId : auteurId;
    final passengerId = avis.cibleConduisait ? auteurId : avis.cibleId;
    final tripReference = _firestore.collection('annonces').doc(avis.trajetId);
    // L'identifiant est fixe : une personne ne peut noter qu'une fois par
    // trajet, et les règles Firestore s'appuient dessus.
    final review = _firestore
        .collection('avis')
        .doc(
          avis.cibleConduisait
              ? 'conducteur_${avis.trajetId}_$passengerId'
              : '${avis.trajetId}_$passengerId',
        );
    await _firestore.runTransaction((transaction) async {
      final trip = (await transaction.get(tripReference)).data();
      final bookings = [
        for (final resa in avis.resas)
          await transaction.get(
            _firestore.collection('reservations').doc(resa.id),
          ),
      ];
      final existing = await transaction.get(review);
      if (existing.exists) {
        throw StateError('Vous avez déjà noté cette personne pour ce trajet.');
      }
      if (trip == null || texteDe(trip['id_conducteur']) != driverId) {
        throw StateError('Ce trajet est introuvable.');
      }
      if (!Trajet(avis.trajetId, trip).termine) {
        throw StateError('Le trajet doit être terminé avant d’être noté.');
      }
      for (final booking in bookings) {
        final resa = Resa(booking.id, booking.data() ?? const {});
        if (resa.passagerId != passengerId || resa.trajetId != avis.trajetId) {
          throw StateError('Cette réservation ne correspond pas à ce trajet.');
        }
        if (!resa.terminee) {
          throw StateError(
            'La réservation doit être terminée avant d’être notée.',
          );
        }
      }
      transaction.set(review, {
        'id_trajet': avis.trajetId,
        'id_reservation': avis.resa.id,
        if (!avis.cibleConduisait)
          'id_reservations': [for (final resa in avis.resas) resa.id],
        'id_conducteur': driverId,
        'id_passager': passengerId,
        'auteur_id': auteurId,
        'cible_id': avis.cibleId,
        'auteur_role': avis.cibleConduisait ? 'passager' : 'conducteur',
        'cible_role': avis.cibleConduisait ? 'conducteur' : 'passager',
        'note_globale': note,
        'criteres': criteres,
        'commentaire': commentaire.trim(),
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }
}
