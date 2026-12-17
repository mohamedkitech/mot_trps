import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/administrateur/admin_widgets.dart';
import 'package:trips/controller/base.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/dashboard/app_drawer.dart';
import 'package:trips/main.dart';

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

  testWidgets('un membre n’entre pas dans l’administration', (tester) async {
    await _remplir();
    TripsSession.instance.simuler(uid: 'awa', email: 'awa@exemple.ci');
    await open(tester, adminRoute, _tailles.last);
    expect(find.text('Ce bureau est réservé à l’équipe'), findsOneWidget);
    await close(tester);
  });
}
