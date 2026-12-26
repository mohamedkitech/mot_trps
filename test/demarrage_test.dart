import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/base.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/main.dart';
import 'package:trips/visiteur/home_visiteur.dart';

/// Le site s'affiche sans attendre Firebase, et les pages qui en ont besoin
/// patientent.
void main() {
  // Les vraies polices : celle des tests, très large, ferait tout déborder.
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
  });

  Future<void> ouvrir(WidgetTester tester, String route) async {
    tester.view
      ..physicalSize = const Size(1440, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.binding.platformDispatcher.defaultRouteNameTestValue = route;
    addTearDown(
      tester.binding.platformDispatcher.clearDefaultRouteNameTestValue,
    );
    await tester.pumpWidget(MyApp(key: UniqueKey()));
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> fermer(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  testWidgets('l’accueil s’affiche pendant que Firebase démarre', (
    tester,
  ) async {
    final firebase = Completer<void>();
    var termine = false;
    Base.demarrer(firebase.future, auTerme: () => termine = true);
    expect(Base.enDemarrage, isTrue);
    expect(TripsSession.instance.restauree, isFalse);

    await ouvrir(tester, '/');
    expect(find.byType(HomeVisiteur), findsOneWidget);
    // On ne propose pas de se connecter à quelqu'un qui l'est peut-être.
    expect(find.text('Se connecter'), findsNothing);
    expect(tester.takeException(), isNull);
    await fermer(tester);

    // La connexion attend, puis s'ouvre toute seule.
    await ouvrir(tester, '/connexion');
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    // Personne n'était connecté.
    TripsSession.instance.simuler(uid: '');
    firebase.complete();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    expect(termine, isTrue);
    expect(Base.enDemarrage, isFalse);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(tester.takeException(), isNull);
    await fermer(tester);
  });

  testWidgets('si Firebase échoue, l’accueil reste ouvert et la page le dit', (
    tester,
  ) async {
    final firebase = Completer<void>();
    Base.demarrer(firebase.future, auTerme: () {});
    firebase.completeError(StateError('réseau coupé'));
    await expectLater(Base.prete, throwsStateError);

    await ouvrir(tester, '/');
    expect(find.byType(HomeVisiteur), findsOneWidget);
    expect(find.text('Se connecter'), findsWidgets);
    expect(tester.takeException(), isNull);
    await fermer(tester);

    await ouvrir(tester, '/connexion');
    expect(find.textContaining('Chargement impossible'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await fermer(tester);
  });
}
