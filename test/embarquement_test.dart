import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/administrateur/admin_widgets.dart';
import 'package:trips/controller/apres_connexion.dart';
import 'package:trips/controller/base.dart';
import 'package:trips/controller/embarquement_service.dart';
import 'package:trips/controller/espace_membre.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/plafonds.dart';
import 'package:trips/controller/recherche_en_attente.dart';
import 'package:trips/controller/reservation_service.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/controller/souhait_service.dart';
import 'package:trips/controller/trajet_service.dart';
import 'package:trips/dashboard/app_drawer.dart';
import 'package:trips/main.dart';
import 'package:trips/widgets/trips_footer.dart';
import 'package:trips/papier/champs.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/widgets/partage_whatsapp.dart';

/// Les voyageurs d'une réservation, le code d'embarquement, la place annulée
/// par l'équipe, les trajets souhaités et le partage sur WhatsApp.
void main() {
  late FakeFirebaseFirestore db;
  final depart = DepartBareme.depuis(
    jsonDecode(File(fichierBaremeInitial).readAsStringSync())
        as Map<String, dynamic>,
  );

  setUpAll(() async {
    for (final (family, file) in [
      ('Bricolage', 'BricolageGrotesque.ttf'),
      ('DMMono', 'DMMono-Medium.ttf'),
    ]) {
      final bytes = File('assets/fonts/$file').readAsBytesSync();
      await (FontLoader(
        family,
      )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
    await chargerTousLesMorceaux();
  });

  /// Un trajet de Yao dans [heures] heures, avec quatre places libres.
  Future<void> remplir({int heures = 1}) async {
    db = FakeFirebaseFirestore();
    Base.firestore = db;
    TripsSession.instance.simuler(uid: '');
    EspaceMembre.instance.recommencer();
    ApresConnexion.garder(null);
    RechercheEnAttente.prendre();
    RechercheEnAttente.oublierLien();
    for (final (id, name, role) in [
      ('admin', 'Aïcha Bamba', 'admin'),
      ('awa', 'Awa Koné', 'mixte'),
      ('yao', 'Yao Kouassi', 'mixte'),
    ]) {
      await db.doc('users/$id').set({
        'name': name,
        'role': role,
        'email': '$id@exemple.ci',
        'identityVerified': true,
        'licenseVerified': true,
      });
      await db.doc('profils/$id').set({'name': name, 'identityVerified': true});
    }
    for (final place in depart.lieux) {
      await db.collection('villes').add({
        'nom_ville': place.nom,
        'lieux_ville': place.lieux,
      });
    }
    await db.doc(cheminBareme).set(depart.bareme.versDocument(auteur: 'test'));
    final leave = DateTime.now().add(Duration(hours: heures));
    await db.doc('annonces/t1').set({
      'id_conducteur': 'yao',
      'email_conducteur': 'yao@exemple.ci',
      'ville_depart': {
        'nom_ville_dep': 'Abidjan',
        'lieu_depart': 'Gare',
        'heure_depart': '08:30',
        'depart_at': Timestamp.fromDate(leave),
      },
      'ville_arrivee': {'nom_ville_arr': 'Korhogo', 'lieu_arrivee': 'Marché'},
      'voiture': {
        'nom_voiture': 'Toyota Corolla',
        'immatriculation': 'AB 123',
        'nb_places': 4,
        'prix': 5000,
        // Une annonce d'avant : elle se réserve quand même.
        'systeme_paie': 'Sur le site web',
      },
      'nombre_reservations': 0,
      'statut_annonce': {'activer': true, 'annuler': false},
    });
  }

  Future<Map<String, dynamic>> lire(String path) async =>
      (await db.doc(path).get()).data()!;

  Future<String> reserver(List<Voyageur> group, {int? places}) =>
      ReservationService().reserver(
        tripId: 't1',
        places: places ?? group.length,
        passengerId: 'awa',
        passengerEmail: 'awa@exemple.ci',
        voyageurs: group,
      );

  const awa = Voyageur(prenom: 'Awa');
  const fatou = Voyageur(prenom: 'Fatou', categorie: CategorieVoyageur.enfant);

  group('réservation', () {
    test('un voyageur par place, un seul code de quatre chiffres', () async {
      await remplir();
      final id = await reserver([awa, fatou]);
      final data = await lire('reservations/$id');
      expect(data['voyageurs'], [
        {'prenom': 'Awa', 'categorie': 'adulte'},
        {'prenom': 'Fatou', 'categorie': 'enfant'},
      ]);
      // Le conducteur lit ce document : le code n'y est pas.
      expect(data.keys.any((key) => key.contains('code')), isFalse);
      final secret = await lire('reservations/$id/prive/embarquement');
      expect(secret['code'], matches(r'^[0-9]{4}$'));
      expect(await EmbarquementService().codeDuPassager(id), secret['code']);
      expect(resumeVoyageurs(Resa(id, data).voyageurs), '1 adulte, 1 enfant');
    });

    test('un enfant ne voyage pas seul', () async {
      await remplir();
      await expectLater(reserver([fatou]), throwsStateError);
      await expectLater(reserver([awa], places: 2), throwsStateError);
      expect((await lire('annonces/t1'))['nombre_reservations'], 0);
    });

    test('une ancienne réservation reçoit son code une seule fois', () async {
      await remplir();
      await db.doc('reservations/vieille').set({'id_passager': 'awa'});
      final service = EmbarquementService();
      expect(await service.lire('vieille'), isNull);
      final code = await service.codeDuPassager('vieille');
      expect(await service.codeDuPassager('vieille'), code);
      expect(await service.lire('vieille'), code);
    });
  });

  group('embarquement', () {
    test('seulement à partir de deux heures avant le départ', () async {
      await remplir(heures: 5);
      final id = await reserver([awa]);
      final resa = Resa(id, await lire('reservations/$id'));
      await expectLater(
        EmbarquementService().embarquer(resa: resa, code: '0000', presents: 1),
        throwsStateError,
      );
      expect((await db.doc('embarquements/$id').get()).exists, isFalse);
    });

    test('cinq essais, puis il faut attendre', () async {
      await remplir();
      final id = await reserver([awa]);
      final resa = Resa(id, await lire('reservations/$id'));
      Future<void> essai() => EmbarquementService().embarquer(
        resa: resa,
        code: '0000',
        presents: 1,
      );
      await db.doc('embarquements/$id').set({
        'essais': 5,
        'dernier_code': '1111',
        'dernier_le': Timestamp.now(),
      });
      await expectLater(essai(), throwsStateError);
      await db.doc('embarquements/$id').update({
        'dernier_le': Timestamp.fromDate(
          DateTime.now().subtract(const Duration(minutes: 16)),
        ),
      });
      await essai();
      expect((await lire('embarquements/$id'))['essais'], 1);
    });
  });

  group('l’équipe annule une place', () {
    test('la place redevient libre, le reste du groupe est gardé', () async {
      await remplir();
      final id = await reserver([awa, fatou, const Voyageur(prenom: 'Koffi')]);
      final service = TrajetService();
      Future<void> retirer({String par = 'admin', int lues = 3}) =>
          service.annulerPlace(
            reservationId: id,
            adminId: par,
            rang: 1,
            placesLues: lues,
            motif: 'Demande du passager',
          );
      await expectLater(retirer(par: 'awa'), throwsStateError);
      await expectLater(retirer(lues: 2), throwsStateError);
      await retirer();
      final resa = Resa(id, await lire('reservations/$id'));
      expect(resa.places, 2);
      expect(resa.total, 10000);
      expect(
        [for (final item in resa.voyageurs) item.prenom],
        ['Awa', 'Koffi'],
      );
      final trip = Trajet('t1', await lire('annonces/t1'));
      expect(trip.placesLibres, 2);
      expect(trip.placesPrises, 2);
      final entry = (resa.data['adminHistory'] as List).single as Map;
      expect(entry['action'], 'cancel_seat');
      expect(entry['commentaire'], contains('Fatou'));
      // Un deuxième clic sur l'écran d'avant n'annule rien de plus.
      await expectLater(retirer(), throwsStateError);
    });

    test('la dernière place s’annule avec la réservation entière', () async {
      await remplir();
      final id = await reserver([awa]);
      await expectLater(
        TrajetService().annulerPlace(
          reservationId: id,
          adminId: 'admin',
          rang: 0,
          placesLues: 1,
          motif: 'x',
        ),
        throwsStateError,
      );
    });
  });

  group('trajets souhaités', () {
    final jour = DateTime.now().add(const Duration(days: 3));
    Future<void> souhaiter(String uid, String to, {int places = 2}) =>
        SouhaitService().enregistrer(
          uid: uid,
          depart: 'Abidjan',
          arrivee: to,
          jour: jour,
          places: places,
        );
    Future<List<Souhait>> miens(String uid) async => [
      for (final doc
          in (await db
                  .collection('souhaits')
                  .where('id_membre', isEqualTo: uid)
                  .get())
              .docs)
        Souhait.du(doc),
    ];

    test('le total suit les souhaits, sans aucun nom', () async {
      await remplir();
      await souhaiter('awa', 'Korhogo');
      await souhaiter('yao', 'Korhogo', places: 3);
      final key = cleSouhait('Abidjan', 'Korhogo', jour);
      final total = await lire('trajets_souhaites/$key');
      expect(total['nombre'], 5);
      expect(jsonEncode(total.keys.toList()), isNot(contains('membre')));
      expect(total.values.join(' '), isNot(contains('awa')));
      expect(
        TrajetSouhaite(key, total).jour,
        DateTime(jour.year, jour.month, jour.day),
      );
      await expectLater(souhaiter('awa', 'Korhogo'), throwsStateError);
      await SouhaitService().retirer((await miens('awa')).single);
      expect((await lire('trajets_souhaites/$key'))['nombre'], 3);
      expect(await miens('awa'), isEmpty);
    });

    test('cinq au plus, et un jour passé rend sa place', () async {
      await remplir();
      for (final to in ['Korhogo', 'Man', 'Bouaké', 'Daloa', 'Odienné']) {
        await souhaiter('awa', to);
      }
      await expectLater(souhaiter('awa', 'Gagnoa'), throwsStateError);
      await db.doc('souhaits/awa_2').update({
        'le': Timestamp.fromDate(jourUtc(DateTime(2020))),
      });
      await souhaiter('awa', 'Gagnoa');
      final mine = await miens('awa');
      expect(mine, hasLength(5));
      expect({for (final wish in mine) wish.numero}, hasLength(5));
    });

    test('un souhait reconnaît l’annonce du même jour', () async {
      final wish = Souhait('w', {
        'depart': 'San-Pédro',
        'arrivee': 'Man',
        'le': Timestamp.fromDate(jourUtc(DateTime(2027, 1, 5))),
      });
      Trajet trip(DateTime at, [String from = 'san pedro']) => Trajet('t', {
        'ville_depart': {
          'nom_ville_dep': from,
          'depart_at': Timestamp.fromDate(at),
        },
        'ville_arrivee': {'nom_ville_arr': 'Man'},
      });
      expect(wish.correspond(trip(DateTime(2027, 1, 5, 23, 30))), isTrue);
      expect(wish.correspond(trip(DateTime(2027, 1, 5))), isTrue);
      expect(wish.correspond(trip(DateTime(2027, 1, 6))), isFalse);
      expect(wish.correspond(trip(DateTime(2027, 1, 5), 'Abidjan')), isFalse);
    });
  });

  group('WhatsApp', () {
    test('le lien ouvre la recherche et le trajet, une seule fois', () {
      final day = DateTime.now().add(const Duration(days: 2));
      final link = lienRecherche(
        depart: 'San-Pédro',
        arrivee: 'Man',
        date: day,
        trajetId: 't1',
      );
      final route = Uri.parse(link).fragment;
      expect(route, startsWith('/rechercher?'));
      RechercheEnAttente.oublierLien();
      final read = RechercheEnAttente.duLien(route)!;
      expect(read.recherche.depart, 'San-Pédro');
      expect(read.recherche.arrivee, 'Man');
      expect(read.recherche.date, DateTime(day.year, day.month, day.day));
      expect(read.trajetId, 't1');
      expect(RechercheEnAttente.duLien(route), isNull);
      RechercheEnAttente.oublierLien();
      expect(RechercheEnAttente.duLien('/rechercher'), isNull);
      RechercheEnAttente.oublierLien();
      expect(
        RechercheEnAttente.duLien('/rechercher?depart=Man&date=2020-01-01')!
            .recherche
            .date,
        isNull,
      );
    });

    test('ni e-mail ni code dans les messages', () async {
      await remplir();
      final id = await reserver([awa]);
      final code = await EmbarquementService().codeDuPassager(id);
      final trip = Trajet('t1', await lire('annonces/t1'));
      final resa = Resa(id, await lire('reservations/$id'));
      final ticket = messageVoyage(resa, trajet: trip, conducteur: 'Yao');
      expect(ticket, contains('AB 123'));
      expect(ticket, isNot(contains('@')));
      expect(
        ticket.replaceAll(RegExp('[0-9]{4}\\b à'), ''),
        isNot(contains(code)),
      );
      expect(messageTrajet(trip), isNot(contains('@')));
      expect(messageTrajet(trip), isNot(contains('AB 123')));
    });
  });

  // ---------------------------------------------------------------------------
  // À l'écran
  // ---------------------------------------------------------------------------

  Future<void> attendre(WidgetTester tester, [int images = 30]) async {
    for (var i = 0; i < images; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
  }

  Future<void> ouvrir(WidgetTester tester, String route, Size size) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.binding.platformDispatcher.defaultRouteNameTestValue = route;
    addTearDown(
      tester.binding.platformDispatcher.clearDefaultRouteNameTestValue,
    );
    await tester.pumpWidget(MyApp(key: UniqueKey()));
    await attendre(tester);
  }

  Future<void> fermer(WidgetTester tester) async {
    tripsNavigatorKey.currentState?.popUntil((page) => page.isFirst);
    await attendre(tester, 10);
    TripsSession.instance.simuler(uid: '');
    EspaceMembre.instance.recommencer();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  Future<void> toucher(WidgetTester tester, Finder cible) async {
    await tester.ensureVisible(cible);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(cible);
    await attendre(tester);
  }

  void connecter(String uid) =>
      TripsSession.instance.simuler(uid: uid, email: '$uid@exemple.ci');

  for (final size in const [Size(360, 740), Size(1440, 900)]) {
    final width = size.width.toInt();

    testWidgets('réserver deux places, recevoir le code, faire monter, '
        '$width px', (tester) async {
      await remplir();
      connecter('awa');
      await ouvrir(tester, rechercherRoute, size);
      expect(find.textContaining('En ligne'), findsNothing);
      expect(find.textContaining('Comptant'), findsNothing);
      await toucher(tester, find.text('Réserver'));
      expect(find.text('Qui voyage ?'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, 'Awa'), findsOneWidget);
      await toucher(tester, find.byTooltip('Plus').last);
      await toucher(tester, find.text('Confirmer la réservation'));
      expect(find.text('Écrivez le prénom.'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).last, 'Fatou');
      await toucher(tester, find.text('Confirmer la réservation'));
      await attendre(tester, 60);
      expect(tester.takeException(), isNull);

      final booking = (await db.collection('reservations').get()).docs.single;
      final code =
          (await lire('reservations/${booking.id}/prive/embarquement'))['code']
              as String;
      expect(find.text(code), findsOneWidget);
      expect(
        [for (final item in Resa.du(booking).voyageurs) item.prenom],
        ['Awa', 'Fatou'],
      );
      await toucher(tester, find.text('Voir mes réservations'));
      expect(find.text(code), findsOneWidget);
      expect(find.text('Prévenir un proche'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await fermer(tester);

      // Le conducteur ne voit pas le code ; il le saisit.
      connecter('yao');
      await ouvrir(tester, trajetsRoute, size);
      expect(find.text(code), findsNothing);
      await toucher(tester, find.text('Faire monter les passagers'));
      expect(find.text('Fatou'), findsOneWidget);
      await tester.enterText(
        find.descendant(
          of: find.byType(PaperCode),
          matching: find.byType(TextField),
        ),
        code,
      );
      await attendre(tester, 40);
      expect(tester.takeException(), isNull);
      final boarded = Resa(
        booking.id,
        await lire('reservations/${booking.id}'),
      );
      expect(boarded.aBord, isTrue);
      expect(boarded.nombreABord, 2);
      expect(find.text('Faire monter les passagers'), findsNothing);
      await fermer(tester);

      // L'équipe voit le groupe à bord et retire une place.
      connecter('admin');
      ongletAdmin.value = OngletAdmin.reservations;
      await ouvrir(tester, adminRoute, size);
      expect(find.text('À bord'), findsWidgets);
      expect(find.textContaining('2 passagers à bord'), findsOneWidget);
      await toucher(tester, find.textContaining('Awa Koné').first);
      expect(find.text('Embarquement'), findsOneWidget);
      expect(find.text('Passager embarqué, code vérifié'), findsOneWidget);
      await toucher(tester, find.text('Annuler une place').last);
      await toucher(tester, find.widgetWithText(PaperButton, 'Fatou, adulte'));
      await toucher(tester, find.text('Demande du passager'));
      await toucher(tester, find.text('Annuler cette place'));
      await attendre(tester, 60);
      expect(tester.takeException(), isNull);
      final after = Resa(booking.id, await lire('reservations/${booking.id}'));
      expect(after.places, 1);
      expect(after.nombreABord, 1);
      expect((await db.collection('mail').get()).docs, hasLength(1));
      await fermer(tester);
    });

    testWidgets('sans aucun trajet, chaque bouton dit à qui il s’adresse, '
        '$width px', (tester) async {
      await remplir();
      await db.doc('annonces/t1').delete();
      connecter('awa');
      await ouvrir(tester, rechercherRoute, size);
      for (final (button, who) in [
        ('Enregistrer un trajet souhaité', 'Vous êtes passager'),
        ('Proposer un trajet', 'Vous êtes conducteur'),
      ]) {
        final top = tester.getCenter(find.text(button));
        final under = tester.getCenter(find.text(who));
        expect(under.dy, greaterThan(top.dy));
        expect((under.dx - top.dx).abs(), lessThan(30));
      }
      expect(tester.takeException(), isNull);
      await fermer(tester);
    });

    testWidgets('souhaiter un trajet, puis le proposer, $width px', (
      tester,
    ) async {
      await remplir();
      connecter('awa');
      final day = DateTime.now().add(const Duration(days: 4));
      await ouvrir(
        tester,
        Uri.parse(lienRecherche(depart: 'Man', arrivee: 'Bouaké', date: day))
            .fragment,
        size,
      );
      await toucher(tester, find.text('Enregistrer ce trajet souhaité'));
      await toucher(tester, find.widgetWithText(PaperButton, 'Enregistrer'));
      expect(tester.takeException(), isNull);
      expect(find.text('Mes trajets souhaités'), findsOneWidget);
      expect((await db.collection('souhaits').get()).docs, hasLength(1));
      await fermer(tester);

      connecter('yao');
      await ouvrir(tester, dashboardRoute, size);
      await toucher(tester, find.text('Proposer ce trajet'));
      await attendre(tester, 40);
      expect(find.text('Étape 1 sur 4'), findsOneWidget);
      expect(find.text('Man'), findsWidgets);
      expect(find.text('Bouaké'), findsWidgets);
      expect(tester.takeException(), isNull);
      await fermer(tester);
    });
  }
}
