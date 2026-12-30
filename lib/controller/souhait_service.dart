import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:trips/controller/base.dart';
import 'package:trips/controller/modeles.dart';

/// Les trajets souhaités. Le souhait d'un membre est privé ; seul un total par
/// trajet et par jour est public. Les deux changent dans la même opération, et
/// les règles vérifient que le total suit.
class SouhaitService {
  SouhaitService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? Base.firestore;

  final FirebaseFirestore _firestore;

  /// Par membre.
  static const maximum = 5;

  CollectionReference<Map<String, dynamic>> get _wishes =>
      _firestore.collection('souhaits');
  CollectionReference<Map<String, dynamic>> get _totals =>
      _firestore.collection('trajets_souhaites');

  Future<void> enregistrer({
    required String uid,
    required String depart,
    required String arrivee,
    required DateTime jour,
    required int places,
  }) async {
    if (uid.isEmpty) throw StateError('Connectez-vous pour continuer.');
    if (depart.isEmpty || arrivee.isEmpty || depart == arrivee) {
      throw StateError('Choisissez deux villes différentes.');
    }
    final mine = [
      for (final doc
          in (await _wishes.where('id_membre', isEqualTo: uid).get()).docs)
        Souhait.du(doc),
    ];
    final key = cleSouhait(depart, arrivee, jour);
    final kept = <Souhait>[];
    for (final wish in mine) {
      if (wish.passe) {
        // Un jour passé rend sa place.
        await retirer(wish);
      } else {
        kept.add(wish);
      }
    }
    if (kept.any((wish) => wish.cle == key)) {
      throw StateError('Vous avez déjà enregistré ce trajet pour ce jour.');
    }
    if (kept.length >= maximum) {
      throw StateError(
        'Vous avez déjà $maximum trajets souhaités. Retirez-en un pour en '
        'ajouter un autre.',
      );
    }
    final taken = {for (final wish in kept) wish.numero};
    final slot = [
      for (var i = 0; i < maximum; i++)
        if (!taken.contains(i)) i,
    ].first;
    final day = Timestamp.fromDate(jourUtc(jour));
    final total = _totals.doc(key);
    await _firestore.runTransaction((transaction) async {
      final current = await transaction.get(total);
      transaction.set(_wishes.doc('${uid}_$slot'), {
        'id_membre': uid,
        'numero': slot,
        'cle': key,
        'depart': depart,
        'arrivee': arrivee,
        'le': day,
        'places': places,
        'cree_le': FieldValue.serverTimestamp(),
      });
      if (current.exists) {
        transaction.update(total, {
          'nombre': entierDe(current.data()?['nombre']) + places,
          'derniere': slot,
        });
      } else {
        transaction.set(total, {
          'depart': depart,
          'arrivee': arrivee,
          'le': day,
          'nombre': places,
          'derniere': slot,
        });
      }
    });
  }

  Future<void> retirer(Souhait wish) {
    final reference = _wishes.doc(wish.id);
    final total = _totals.doc(wish.cle);
    return _firestore.runTransaction((transaction) async {
      final current = (await transaction.get(reference)).data();
      if (current == null) return;
      final count = (await transaction.get(total)).data();
      transaction.delete(reference);
      if (count != null) {
        transaction.update(total, {
          'nombre': entierDe(count['nombre']) - entierDe(current['places']),
          'derniere': wish.numero,
        });
      }
    });
  }
}
