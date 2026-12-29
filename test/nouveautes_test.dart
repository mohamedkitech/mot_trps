import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trips/controller/admin_service.dart';
import 'package:trips/controller/base.dart';
import 'package:trips/controller/message_service.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/reservation_service.dart';
import 'package:trips/controller/trajet_service.dart';

void main() {
  late FakeFirebaseFirestore db;

  Future<void> trip(String id, {required DateTime depart, int libres = 4}) =>
      db.doc('annonces/$id').set({
        'id_conducteur': 'driver',
        'ville_depart': {'depart_at': Timestamp.fromDate(depart)},
        'voiture': {'nb_places': libres},
        'nombre_reservations': 2,
        'statut_annonce': {'activer': true, 'annuler': false},
      });

  Future<Map<String, dynamic>> read(String path) async =>
      (await db.doc(path).get()).data()!;

  setUp(() async {
    db = FakeFirebaseFirestore();
    await db.doc('users/admin').set({'role': 'admin'});
    await db.doc('users/driver').set({'role': 'mixte'});
  });

  group('trajets', () {
    test('on ne commence pas avant l’heure du départ', () async {
      await trip('demain', depart: DateTime.now().add(const Duration(days: 1)));
      await expectLater(
        TrajetService(firestore: db)
            .commencerTrajet(tripId: 'demain', driverId: 'driver'),
        throwsStateError,
      );
      await trip(
        'passe',
        depart: DateTime.now().subtract(const Duration(minutes: 1)),
      );
      await TrajetService(firestore: db)
          .commencerTrajet(tripId: 'passe', driverId: 'driver');
      expect(
        (await read('annonces/passe'))['statut_annonce']['commencer'],
        isTrue,
      );
    });

    test(
      'le conducteur clôture : plus de recherche ni de réservation',
      () async {
        await trip('t', depart: DateTime.now().add(const Duration(days: 1)));
        final service = TrajetService(firestore: db);
        await expectLater(
          service.cloturerTrajet(tripId: 't', driverId: 'autre'),
          throwsStateError,
        );
        await service.cloturerTrajet(tripId: 't', driverId: 'driver');
        final current = Trajet('t', await read('annonces/t'));
        expect(current.cloture, isTrue);
        expect(current.etat, EtatTrajet.cloture);
        expect(current.enLigne, isFalse);
        expect(current.placesPrises, 2);
      },
    );

    test('l’administration diminue les places libres', () async {
      await trip('t', depart: DateTime.now().add(const Duration(days: 1)));
      final service = TrajetService(firestore: db);
      await expectLater(
        service.reduirePlaces(tripId: 't', adminId: 'driver', placesLibres: 1),
        throwsStateError,
      );
      await expectLater(
        service.reduirePlaces(tripId: 't', adminId: 'admin', placesLibres: 4),
        throwsStateError,
      );
      await service.reduirePlaces(
        tripId: 't',
        adminId: 'admin',
        placesLibres: 1,
      );
      final data = await read('annonces/t');
      expect(data['voiture']['nb_places'], 1);
      expect(data['nombre_reservations'], 2);
      expect((data['adminHistory'] as List).single['action'], 'seats');
    });
  });

  test('messagerie fermée quand le trajet est terminé', () async {
    await trip('t', depart: DateTime.now());
    await db.doc('annonces/t').update({'statut_annonce.terminer': true});
    expect(
      MessageService(firestore: db).envoyer(
        conversation: const TripConversation(
          tripId: 't',
          reservationId: 'r',
          driverId: 'driver',
          passengerId: 'p',
          route: 'A → B',
        ),
        senderId: 'p',
        texte: 'Bonjour',
      ),
      throwsStateError,
    );
  });

  test('type de voiture : [nom_type, nbre_place] fixe les places', () {
    const car = Vehicule('v', {
      'type': ['Berline', 3],
      'places': 9,
    });
    expect(car.type?.nom, 'Berline');
    expect(car.places, 3);
    expect(TypeVoiture.nomme('mini van')?.places, 7);
    expect(TypeVoiture.nomme('famille')?.nom, 'Familiale');
    expect(const Vehicule('v', {'places': 4}).type, isNull);
  });

  test('une demande avance et garde son suivi', () async {
    final service = AdminService(firestore: db);
    const resa = Resa('r1', {
      'id_annonce': 't',
      'id_passager': 'p',
      'id_conducteur': 'driver',
      'email_passager': 'p@exemple.ci',
    });
    await db.doc('reservations/r1').set({'id_annonce': 't'});
    await service.ouvrirDemande(
      type: TypeDemande.remboursement,
      resa: resa,
      adminId: 'admin',
      commentaire: 'Trajet annulé sur place',
      montant: 5000,
    );
    final docs = (await db.collection('demandes').get()).docs;
    var demande = Demande.du(docs.last);
    expect(demande.etape, EtapeDemande.recue);
    expect(demande.confirmee, isFalse);

    await service.avancerDemande(
      demande: demande,
      vers: EtapeDemande.confirmee,
      adminId: 'admin',
      prevenir: true,
    );
    demande = Demande.du(await db.doc(demande.document.path).get());
    expect(demande.etape, EtapeDemande.confirmee);
    expect(demande.confirmee, isTrue);
    expect(demande.suivi.map((step) => step.etape), [
      EtapeDemande.recue,
      EtapeDemande.confirmee,
    ]);
    final mails = (await db.collection('mail').get()).docs;
    expect(mails.single.data()['to'], ['p@exemple.ci']);
  });

  test('ancienne réclamation rangée dans la réservation', () {
    Base.firestore = db;
    const resa = Resa('r9', {
      'reclamation': {'statut': 'traite', 'commentaire': 'Retard'},
    });
    final demande = Demande.ancienne(resa, TypeDemande.reclamation)!;
    expect(demande.etape, EtapeDemande.resolue);
    expect(demande.ouverte, isFalse);
    expect(Demande.ancienne(resa, TypeDemande.probleme), isNull);
  });

  test('réserver exige une identité vérifiée', () async {
    await trip('t', depart: DateTime.now().add(const Duration(days: 2)));
    await db.doc('users/p').set({'role': 'mixte'});
    final service = ReservationService(firestore: db);
    Future<String> book() => service.reserver(
      tripId: 't',
      places: 1,
      passengerId: 'p',
      passengerEmail: 'p@exemple.ci',
    );
    await expectLater(book(), throwsStateError);
    await db.doc('users/p').update({'identityVerified': true});
    final id = await book();
    // Sans ce lien, les règles Firestore refusent la réservation.
    final booked = (await db.doc('annonces/t').get()).data()!;
    expect(booked['derniere_reservation'], id);
  });
}
