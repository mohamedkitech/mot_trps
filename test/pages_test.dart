import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/administrateur/admin_widgets.dart';
import 'package:trips/controller/base.dart';
import 'package:trips/controller/espace_membre.dart';
import 'package:trips/controller/plafonds.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/controller/souhait_service.dart';
import 'package:trips/dashboard/annonce/brouillon.dart';
import 'package:trips/dashboard/annonce/etapes.dart';
import 'package:trips/dashboard/app_drawer.dart';
import 'package:trips/main.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';

/// Chaque page du site s'ouvre sans erreur ni débordement, sur téléphone et
/// sur ordinateur, avec le nom de la personne connectée.
const _tailles = [Size(360, 740), Size(834, 1112), Size(1440, 900)];

const _publiques = [
  '/visiteur',
  '/propos',
  '/contact',
  '/condition',
  '/politique',
  '/connexion',
  '/inscription',
];

const _membre = [
  dashboardRoute,
  rechercherRoute,
  annonceRoute,
  reservationRoute,
  reservationCondRoute,
  trajetsRoute,
  messagesRoute,
  profilRoute,
];

Future<void> _remplir() async {
  final db = FakeFirebaseFirestore();
  Base.firestore = db;
  EspaceMembre.instance.recommencer();
  final depart = DepartBareme.depuis(
    jsonDecode(File(fichierBaremeInitial).readAsStringSync())
        as Map<String, dynamic>,
  );
  await db.doc(cheminBareme).set(depart.bareme.versDocument(auteur: 'test'));
  for (final place in depart.lieux.take(6)) {
    await db.collection('villes').add({
      'nom_ville': place.nom,
      'lieux_ville': place.lieux,
    });
  }
  for (final (id, name, role) in [
    ('admin', 'Aïcha Bamba', 'admin'),
    ('awa', 'Awa Koné', 'mixte'),
    ('yao', 'Yao N’Guessan', 'mixte'),
  ]) {
    await db.doc('users/$id').set({
      'name': name,
      'email': '$id@exemple.ci',
      'role': role,
      'createdAt': Timestamp.now(),
    });
    await db.doc('profils/$id').set({
      'name': name,
      'createdAt': Timestamp.now(),
    });
  }
  for (final (trip, driver, passenger, done) in [
    ('t1', 'awa', 'yao', false),
    ('t2', 'yao', 'awa', true),
  ]) {
    final leave = DateTime.now().add(Duration(days: done ? -2 : 2));
    final from = {
      'nom_ville_dep': 'Yamoussoukro',
      'lieu_depart': 'Gare routière',
      'heure_depart': '08:30',
      'depart_at': Timestamp.fromDate(leave),
    };
    final to = {'nom_ville_arr': 'San-Pédro', 'lieu_arrivee': 'Grand marché'};
    await db.doc('annonces/$trip').set({
      'id_conducteur': driver,
      'ville_depart': from,
      'ville_arrivee': to,
      'voiture': {
        'nom_voiture': 'Toyota Corolla',
        'nb_places': 2,
        'prix': 5000,
        'systeme_paie': 'Paiement comptant',
      },
      'nombre_reservations': 1,
      'date_creation': Timestamp.now(),
      'statut_annonce': {'activer': !done, 'annuler': false, 'terminer': done},
    });
    await db.doc('reservations/r$trip').set({
      'id_annonce': trip,
      'id_conducteur': driver,
      'id_passager': passenger,
      'nombre_places': 1,
      'prix_total': 5000,
      'statut_reservation': done ? 'terminée' : 'confirmée',
      'date_reservation': Timestamp.now(),
      'ville_depart': from,
      'ville_arrivee': to,
    });
  }
  await _garnir(db, [for (final place in depart.lieux.take(6)) place.nom]);
}

/// Des groupes prêts à embarquer, un groupe déjà monté, et des trajets
/// souhaités : les cas les plus chargés de chaque page.
Future<void> _garnir(FakeFirebaseFirestore db, List<String> villes) async {
  final leave = DateTime.now().add(const Duration(hours: 1));
  final from = {
    'nom_ville_dep': 'Yamoussoukro',
    'lieu_depart': 'Gare routière',
    'heure_depart': '08:30',
    'depart_at': Timestamp.fromDate(leave),
  };
  final to = {'nom_ville_arr': 'San-Pédro', 'lieu_arrivee': 'Grand marché'};
  const group = [
    {'prenom': 'Marie-Emmanuelle', 'categorie': 'enceinte'},
    {'prenom': 'Fatou', 'categorie': 'enfant'},
    {'prenom': 'Jean-Baptiste', 'categorie': 'mineur'},
  ];
  for (final (trip, driver, passenger, aboard) in [
    ('g1', 'awa', 'yao', false),
    ('g2', 'awa', 'admin', true),
    ('g3', 'yao', 'awa', false),
    ('g4', 'yao', 'awa', true),
  ]) {
    await db.doc('annonces/$trip').set({
      'id_conducteur': driver,
      'ville_depart': from,
      'ville_arrivee': to,
      'voiture': {'nom_voiture': 'Toyota', 'nb_places': 2, 'prix': 5000},
      'nombre_reservations': 3,
      'date_creation': Timestamp.now(),
      'statut_annonce': {'activer': true, 'annuler': false},
    });
    await db.doc('reservations/r$trip').set({
      'id_annonce': trip,
      'id_conducteur': driver,
      'id_passager': passenger,
      'nombre_places': 3,
      'prix_total': 15000,
      'statut_reservation': 'confirmée',
      'date_reservation': Timestamp.now(),
      'ville_depart': from,
      'ville_arrivee': to,
      'voyageurs': group,
      if (aboard) ...{'embarque_le': Timestamp.now(), 'nombre_a_bord': 2},
    });
  }
  for (final (i, uid) in ['awa', 'yao'].indexed) {
    await SouhaitService().enregistrer(
      uid: uid,
      depart: villes[i],
      arrivee: villes[i + 1],
      jour: DateTime.now().add(const Duration(days: 3)),
      places: 2,
    );
  }
}

/// Les vraies polices : celle des tests, très large, ferait tout déborder.
Future<void> _chargerPolices() async {
  for (final (family, file) in [
    ('Bricolage', 'BricolageGrotesque.ttf'),
    ('DMMono', 'DMMono-Medium.ttf'),
  ]) {
    final bytes = File('assets/fonts/$file').readAsBytesSync();
    await (FontLoader(
      family,
    )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  }
}

void main() {
  setUpAll(_chargerPolices);
  setUpAll(chargerTousLesMorceaux);

  Future<void> open(WidgetTester tester, String route, Size size) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.binding.platformDispatcher.defaultRouteNameTestValue = route;
    addTearDown(
      tester.binding.platformDispatcher.clearDefaultRouteNameTestValue,
    );
    await tester.pumpWidget(MyApp(key: UniqueKey()));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    final views = find.byType(CustomScrollView);
    if (views.evaluate().isNotEmpty) {
      final position = tester
          .state<ScrollableState>(
            find
                .descendant(of: views.first, matching: find.byType(Scrollable))
                .first,
          )
          .position;
      while (position.pixels < position.maxScrollExtent - 1) {
        position.jumpTo(
          (position.pixels + size.height).clamp(0, position.maxScrollExtent),
        );
        await tester.pump(const Duration(milliseconds: 300));
      }
    }
  }

  Future<void> close(WidgetTester tester) async {
    TripsSession.instance.simuler(uid: '');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  for (final size in _tailles) {
    final width = size.width.toInt();

    for (final route in _publiques) {
      testWidgets('$route, visiteur, $width px', (tester) async {
        await _remplir();
        TripsSession.instance.simuler(uid: '');
        await open(tester, route, size);
        expect(tester.takeException(), isNull);
        await close(tester);
      });
    }

    for (final route in _membre) {
      testWidgets('$route, membre, $width px', (tester) async {
        await _remplir();
        TripsSession.instance.simuler(uid: 'awa', email: 'awa@exemple.ci');
        await open(tester, route, size);
        expect(tester.takeException(), isNull);
        expect(find.byTooltip('Awa Koné'), findsWidgets);
        await close(tester);
      });

      testWidgets('$route, sans compte, $width px', (tester) async {
        await _remplir();
        TripsSession.instance.simuler(uid: '');
        await open(tester, route, size);
        expect(tester.takeException(), isNull);
        expect(find.text('Se connecter'), findsWidgets);
        await close(tester);
      });
    }

    for (final tab in OngletAdmin.values) {
      testWidgets('administration, ${tab.name}, $width px', (tester) async {
        await _remplir();
        TripsSession.instance.simuler(uid: 'admin', email: 'a@exemple.ci');
        ongletAdmin.value = tab;
        await open(tester, adminRoute, size);
        expect(tester.takeException(), isNull);
        await close(tester);
      });
    }
  }

  for (final size in [_tailles.first, _tailles.last]) {
    testWidgets('une adresse inconnue le dit, ${size.width.toInt()} px', (
      tester,
    ) async {
      await _remplir();
      TripsSession.instance.simuler(uid: '');
      await open(tester, '/nimporte-quoi', size);
      expect(tester.takeException(), isNull);
      expect(find.text('Cette page n’existe pas'), findsOneWidget);
      expect(find.textContaining('/nimporte-quoi'), findsOneWidget);
      await close(tester);
    });
  }

  for (final size in [_tailles.first, _tailles.last]) {
    testWidgets('l’accueil au repos ne redessine rien, '
        '${size.width.toInt()} px', (tester) async {
      await _remplir();
      TripsSession.instance.simuler(uid: '');
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MyApp(key: UniqueKey()));
      // L'ouverture se joue, les ciseaux claquent, le décor se prépare.
      for (var i = 0; i < 100; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
      // Une animation sans fin bloquerait les téléphones et viderait leur
      // batterie.
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
      await close(tester);
    });
  }

  testWidgets('une adresse suivie de paramètres ouvre sa page', (tester) async {
    await _remplir();
    TripsSession.instance.simuler(uid: '');
    await open(tester, '/connexion?source=courriel', _tailles.last);
    expect(tester.takeException(), isNull);
    expect(find.text('Cette page n’existe pas'), findsNothing);
    await close(tester);
  });

  for (final size in [_tailles.first, _tailles.last]) {
    testWidgets('prix maximum, tous les onglets, ${size.width.toInt()} px', (
      tester,
    ) async {
      await _remplir();
      TripsSession.instance.simuler(uid: 'admin', email: 'a@exemple.ci');
      ongletAdmin.value = OngletAdmin.plafonds;
      await open(tester, adminRoute, size);
      expect(tester.takeException(), isNull);
      Finder onglet(String label) => find.descendant(
        of: find.byType(PaperTabs),
        matching: find.text(label),
      );
      for (final tab in ['Entre villes', 'Entre communes', 'À compléter']) {
        await tester.ensureVisible(onglet(tab));
        await tester.tap(onglet(tab));
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 60));
        }
        expect(tester.takeException(), isNull, reason: tab);
      }
      // Une distance modifiée ouvre la barre d'enregistrement.
      await tester.tap(onglet('Entre communes'));
      await tester.pump(const Duration(milliseconds: 300));
      final field = find.byType(TextFormField).first;
      await tester.ensureVisible(field);
      await tester.enterText(field, '3');
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Changements non enregistrés'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester);
    });

    testWidgets('le prix se choisit au curseur, ${size.width.toInt()} px', (
      tester,
    ) async {
      await _remplir();
      TripsSession.instance.simuler(uid: 'awa', email: 'awa@exemple.ci');
      EspaceMembre.instance.ouvrirVilles();
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final b = Brouillon()
        ..villeDepart = 'Abidjan'
        ..villeArrivee = 'Bouaké'
        ..voiture = Brouillon.louee;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTripsTheme(),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: ListenableBuilder(
                listenable: Listenable.merge([b, EspaceMembre.instance]),
                builder: (context, _) => Form(child: EtapeVoiture(b)),
              ),
            ),
          ),
        ),
      );
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
      expect(tester.takeException(), isNull);
      expect(b.plafond, 343 * 16);
      // Un prix est proposé : les trois quarts du plafond.
      expect(b.prixSaisi, 4100);
      expect(find.textContaining('Maximum'), findsOneWidget);
      await tester.ensureVisible(find.byType(Slider));
      await tester.drag(find.byType(Slider), const Offset(2000, 0));
      await tester.pump();
      expect(b.prixSaisi, 343 * 16);
      await tester.tap(find.byTooltip('Baisser de 100 FCFA'));
      await tester.pump();
      expect(b.prixSaisi, 5400);
      expect(b.prixAccepte, isTrue);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      b.dispose();
      await close(tester);
    });
  }

  testWidgets('un membre n’entre pas dans l’administration', (tester) async {
    await _remplir();
    TripsSession.instance.simuler(uid: 'awa', email: 'awa@exemple.ci');
    await open(tester, adminRoute, _tailles.last);
    expect(find.text('Ce bureau est réservé à l’équipe'), findsOneWidget);
    await close(tester);
  });
}
