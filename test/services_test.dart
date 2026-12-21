import 'dart:typed_data';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trips/administrateur/croissance_utilisateurs.dart';
import 'package:trips/controller/message_service.dart';
import 'package:trips/controller/trajet_service.dart';
import 'package:trips/controller/verification_service.dart';

/// Storage en mémoire.
class _Depot implements DepotDocuments {
  final fichiers = <String, Uint8List>{};

  @override
  Future<String> deposer(String uid, String cle, Uint8List contenu) async {
    final path = 'verifications/$uid/$cle';
    fichiers[path] = contenu;
    return path;
  }

  @override
  Future<Uint8List?> lire(String chemin) async => fichiers[chemin];
}

void main() {
  late FakeFirebaseFirestore db;

  setUp(() async {
    db = FakeFirebaseFirestore();
    await db.doc('users/admin').set({'role': 'admin'});
    await db.doc('users/driver').set({'role': 'mixte'});
    await db.doc('annonces/t1').set({
      'id_conducteur': 'driver',
      'voiture': {'nb_places': 1},
      'nombre_reservations': 2,
      'statut_annonce': {'activer': true, 'annuler': false, 'terminer': false},
    });
    for (final (id, status) in [('r1', 'confirmée'), ('r2', 'annulée')]) {
      await db.doc('reservations/$id').set({
        'id_annonce': 't1',
        'id_conducteur': 'driver',
        'id_passager': 'p-$id',
        'nombre_places': 2,
        'statut_reservation': status,
      });
    }
  });

  Future<Map<String, dynamic>> read(String path) async =>
      (await db.doc(path).get()).data()!;

  group('trajets', () {
    test('commencer puis terminer clôt les réservations actives', () async {
      final service = TrajetService(firestore: db);
      await expectLater(
        service.terminerTrajet(tripId: 't1', driverId: 'driver'),
        throwsStateError,
      );
      await service.commencerTrajet(tripId: 't1', driverId: 'driver');
      var status = (await read('annonces/t1'))['statut_annonce'];
      expect(status['commencer'], isTrue);
      expect(status['activer'], isFalse);

      await service.terminerTrajet(tripId: 't1', driverId: 'driver');
      status = (await read('annonces/t1'))['statut_annonce'];
      expect(status['terminer'], isTrue);
      expect((await read('reservations/r1'))['statut_reservation'], 'terminée');
      expect((await read('reservations/r2'))['statut_reservation'], 'annulée');
    });

    test('un autre utilisateur ne peut pas commencer le trajet', () {
      expect(
        TrajetService(firestore: db)
            .commencerTrajet(tripId: 't1', driverId: 'autre'),
        throwsStateError,
      );
    });

    test('seul un administrateur annule', () async {
      final service = TrajetService(firestore: db);
      await expectLater(
        service.annulerTrajet(tripId: 't1', adminId: 'driver', motif: 'x'),
        throwsStateError,
      );
      await expectLater(
        service.annulerReservation(
          reservationId: 'r1',
          adminId: 'driver',
          motif: 'x',
        ),
        throwsStateError,
      );
      await service.annulerTrajet(tripId: 't1', adminId: 'admin', motif: 'x');
      expect((await read('annonces/t1'))['statut_annonce']['annuler'], isTrue);
      expect((await read('reservations/r1'))['statut_reservation'], 'annulée');
    });

    test('annuler une réservation libère ses places', () async {
      await TrajetService(
        firestore: db,
      ).annulerReservation(reservationId: 'r1', adminId: 'admin', motif: 'x');
      final trip = await read('annonces/t1');
      expect(trip['voiture']['nb_places'], 3);
      expect(trip['nombre_reservations'], 0);
    });
  });

  test('messagerie : compte les non-lus du destinataire seulement', () async {
    final service = MessageService(firestore: db);
    const conversation = TripConversation(
      tripId: 't1',
      reservationId: 'r1',
      driverId: 'driver',
      passengerId: 'p-r1',
      route: 'Abidjan → Bouaké',
    );
    await service.envoyer(
      conversation: conversation,
      senderId: 'driver',
      texte: ' Bonjour ',
    );
    var data = await read('conversations/t1_p-r1');
    expect(MessageService.nonLus(data, 'p-r1'), 1);
    expect(MessageService.nonLus(data, 'driver'), 0);
    await service.marquerLue(conversation: conversation, userId: 'p-r1');
    data = await read('conversations/t1_p-r1');
    expect(MessageService.nonLus(data, 'p-r1'), 0);
    final messages = await service.messages(conversation).first;
    expect(messages.docs.single.data()['texte'], 'Bonjour');
    expect(
      service.envoyer(
        conversation: conversation,
        senderId: 'intrus',
        texte: 'x',
      ),
      throwsStateError,
    );
  });

  group('vérification', () {
    final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0]);
    final images = {
      for (final key in VerificationService.libellesDocuments.keys) key: jpeg,
    };
    final identity = DossierIdentite(
      nom: 'Kone',
      prenom: 'Awa',
      dateNaissance: DateTime(1995, 5, 4),
      typePiece: 'Passeport',
      numeroPiece: 'ab-12 345',
      expirationPiece: DateTime(DateTime.now().year + 2),
    );

    test('la validation exige tous les contrôles', () async {
      final service = VerificationService(firestore: db, depot: _Depot());
      await db.doc('users/u1').set({'name': 'Awa Kone', 'phoneVerified': true});
      await service.soumettreIdentite(
        uid: 'u1',
        identite: identity,
        images: images,
      );
      expect((await read('verifications/u1'))['numero_piece'], 'AB12345');
      // La photo est dans Storage ; Firestore n'en garde que le chemin.
      final recto = await read('verifications/u1/documents/piece_recto');
      expect(recto['chemin'], 'verifications/u1/piece_recto');
      expect(recto.containsKey('contenu'), isFalse);
      expect(
        (await service.photos('u1').first).keys,
        containsAll(['piece_recto', 'selfie']),
      );
      Future<void> approve() => service.deciderIdentite(
        uid: 'u1',
        adminId: 'admin',
        adminName: 'Admin',
        decision: DecisionVerification.valider,
      );
      await expectLater(approve(), throwsStateError);
      for (final key in ['piece_recto', 'selfie']) {
        await service.controlerDocument(
          uid: 'u1',
          adminId: 'admin',
          document: key,
          valide: true,
        );
      }
      await expectLater(approve(), throwsStateError); // e-mail manquant
      await service.confirmerEmail('u1');
      await db.doc('verifications/u2').set({'numero_piece': 'AB12345'});
      await expectLater(approve(), throwsStateError); // pièce en double
      await db.doc('verifications/u2').delete();
      await approve();
      expect((await read('users/u1'))['compteVerifie'], isTrue);
    });

    test('une nouvelle soumission efface les contrôles', () async {
      final service = VerificationService(firestore: db, depot: _Depot());
      await db.doc('verifications/u1').set({
        'controle_identite': {'selfie': 'valide'},
      });
      await service.soumettreIdentite(
        uid: 'u1',
        identite: identity,
        images: images,
      );
      expect(
        (await read('verifications/u1')).containsKey('controle_identite'),
        isFalse,
      );
    });

    test('refuse les mineurs et les fichiers qui ne sont pas des images', () {
      final now = DateTime(2026, 6, 1);
      expect(VerificationService.estMajeur(DateTime(2008, 6, 1), now), isTrue);
      expect(VerificationService.estMajeur(DateTime(2008, 6, 2), now), isFalse);
      expect(
        VerificationService.erreurImage(Uint8List.fromList([1, 2, 3])),
        isNotNull,
      );
    });
  });

  test('croissance : cumul mensuel avec comptes sans date', () {
    final points = calculerCroissance(
      [null, DateTime(2024), DateTime(2026, 11, 3), DateTime(2026, 12, 1)],
      PeriodeCroissance.annee,
      DateTime(2026, 12, 16),
    );
    expect(points.length, 12);
    expect(points.first.debut, DateTime(2026));
    expect(points.first.total, 2);
    expect(points[10].total, 3);
    expect(points.last.total, 4);
    expect(points.last.nouveaux, 1);
  });
}
