import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:trips/controller/base.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';

/// Le code d'embarquement : quatre chiffres, un seul par réservation. Le
/// passager le dit au conducteur en montant ; le conducteur le saisit.
///
/// Le conducteur n'a jamais accès au code. Ce sont les règles de la base qui
/// comparent, et elles comptent ses essais.
class EmbarquementService {
  EmbarquementService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? Base.firestore;

  final FirebaseFirestore _firestore;

  static const essaisMax = 5;
  static const attente = Duration(minutes: 15);

  static String nouveauCode() =>
      math.Random.secure().nextInt(10000).toString().padLeft(4, '0');

  static DocumentReference<Map<String, dynamic>> codeDans(
    DocumentReference<Map<String, dynamic>> booking,
  ) => booking.collection('prive').doc('embarquement');

  DocumentReference<Map<String, dynamic>> _booking(String id) =>
      _firestore.collection('reservations').doc(id);

  /// Le code d'une réservation, ou `null` s'il n'existe pas encore.
  Future<String?> lire(String reservationId) async {
    final data = (await codeDans(_booking(reservationId)).get()).data();
    return data?['code']?.toString();
  }

  /// Le code du passager. Les réservations faites avant cette nouveauté n'en
  /// ont pas : il est créé à la première lecture.
  Future<String> codeDuPassager(String reservationId) {
    final reference = codeDans(_booking(reservationId));
    return _firestore.runTransaction((transaction) async {
      final known = (await transaction.get(reference)).data()?['code'];
      if (known != null) return known.toString();
      final code = nouveauCode();
      transaction.set(reference, {
        'code': code,
        'cree_le': FieldValue.serverTimestamp(),
      });
      return code;
    });
  }

  /// Fait monter un groupe. L'essai est enregistré avant d'être vérifié : un
  /// code faux est toujours compté.
  Future<void> embarquer({
    required Resa resa,
    required String code,
    required int presents,
  }) async {
    if (!RegExp(r'^[0-9]{4}$').hasMatch(code)) {
      throw StateError('Le code a quatre chiffres.');
    }
    if (!resa.active) {
      throw StateError('Cette réservation n’est plus active.');
    }
    if (!resa.embarquementOuvert) {
      throw StateError(
        'L’embarquement ouvre deux heures avant le départ, '
        '${jourRelatif(resa.embarquementDes)} à '
        '${heureMinute(resa.embarquementDes!)}.',
      );
    }
    final attempts = _firestore.collection('embarquements').doc(resa.id);
    final int count;
    try {
      count = await _firestore.runTransaction((transaction) async {
        final data = (await transaction.get(attempts)).data();
        final last = dateDe(data?['dernier_le']);
        final before = entierDe(data?['essais']);
        final free = last?.add(attente);
        final now = DateTime.now();
        final rested = free == null || !free.isAfter(now);
        if (!rested && before >= essaisMax) {
          throw StateError(
            'Trop d’essais. Réessayez dans '
            '${pluriel(free.difference(now).inMinutes + 1, 'minute')}.',
          );
        }
        final next = rested ? 1 : before + 1;
        transaction.set(attempts, {
          'essais': next,
          'dernier_code': code,
          'dernier_le': FieldValue.serverTimestamp(),
        });
        return next;
      });
    } on FirebaseException catch (error) {
      if (error.code != 'permission-denied') rethrow;
      throw StateError(
        'L’embarquement n’est pas possible maintenant. Actualisez la page, '
        'puis réessayez dans quelques minutes.',
      );
    }
    try {
      await _booking(resa.id).update({
        'embarque_le': FieldValue.serverTimestamp(),
        'nombre_a_bord': presents,
      });
    } on FirebaseException catch (error) {
      if (error.code != 'permission-denied') rethrow;
      final left = essaisMax - count;
      throw StateError(
        'Ce code n’est pas le bon. '
        '${left > 0 ? 'Il vous reste ${pluriel(left, 'essai')}.' : 'Attendez 15 minutes avant de réessayer.'} '
        'Le passager le trouve sur son billet, dans « Réservations ».',
      );
    }
  }

  /// Quelqu'un du groupe arrive après les autres, ou ne vient pas.
  Future<void> corriger({required Resa resa, required int presents}) =>
      _booking(resa.id).update({'nombre_a_bord': presents});
}
