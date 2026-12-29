import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/connexion/acces.dart';
import 'package:trips/connexion/signup.dart';
import 'package:trips/controller/apres_connexion.dart';
import 'package:trips/controller/auth.dart';
import 'package:trips/controller/base.dart';
import 'package:trips/controller/espace_membre.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart' show sansAccents;
import 'package:trips/controller/plafonds.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/controller/villes_connues.dart';
import 'package:trips/dashboard/annonce/brouillon.dart';
import 'package:trips/dashboard/app_drawer.dart';
import 'package:trips/main.dart';
import 'package:trips/papier/champs.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/visiteur/accueil/recherche.dart';
import 'package:trips/widgets/trips_footer.dart';

/// Ce qu'on peut faire sans compte, et l'inscription réservée aux majeurs.
void main() {
  final depart = DepartBareme.depuis(
    jsonDecode(File(fichierBaremeInitial).readAsStringSync())
        as Map<String, dynamic>,
  );
  late FakeFirebaseFirestore db;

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

  /// L'annonce d'origine, et sa copie publique comme l'écrit la vitrine.
  Future<void> remplir({bool vitrine = true}) async {
    db = FakeFirebaseFirestore();
    Base.firestore = db;
    TripsSession.instance.simuler(uid: '');
    EspaceMembre.instance.recommencer();
    ApresConnexion.garder(null);
    await db.doc('users/awa').set({'name': 'Awa Koné', 'role': 'mixte'});
    await db.doc('users/yao').set({'name': 'Yao Secret', 'role': 'mixte'});
    await db.doc('profils/yao').set({'name': 'Yao Secret'});
    final public = {
      'ville_depart': {
        'nom_ville_dep': 'Abidjan',
        'lieu_depart': 'Gare d’Adjamé',
        'heure_depart': '08:30',
        'depart_at': Timestamp.fromDate(
          DateTime.now().add(const Duration(days: 2)),
        ),
      },
      'ville_arrivee': {'nom_ville_arr': 'Korhogo', 'lieu_arrivee': 'Marché'},
      'voiture': {
        'nom_voiture': 'Toyota Corolla',
        'nb_places': 3,
        'prix': 5000,
        'systeme_paie': 'Paiement comptant',
      },
      'nombre_reservations': 0,
      'statut_annonce': {'activer': true},
    };
    await db.doc('annonces/t1').set({
      ...public,
      'id_conducteur': 'yao',
      'email_conducteur': 'yao@exemple.ci',
    });
    if (!vitrine) return;
    await db.doc('offres_publiques/t1').set(public);
    await db.doc('vitrine/villes').set({
      'villes': [
        for (final place in depart.lieux)
          {'nom_ville': place.nom, 'lieux_ville': place.lieux},
        {
          'nom_ville': 'Ville ajoutée',
          'lieux_ville': ['Gare'],
        },
      ],
    });
    await db
        .doc('vitrine/bareme')
        .set(depart.bareme.versDocument(auteur: 'test'));
  }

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
    // Les pages ouvertes sont retenues d'un test à l'autre.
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

  test('l’accueil connaît toutes les villes des données de départ', () {
    expect(villesConnues.toSet(), {for (final p in depart.lieux) p.nom});
    expect(villesConnues.length, depart.lieux.length);
    expect(
      villesConnues,
      [...villesConnues]
        ..sort((a, b) => sansAccents(a).compareTo(sansAccents(b))),
    );
  });

  for (final size in const [Size(360, 740), Size(1440, 900)]) {
    final width = size.width.toInt();

    testWidgets('un visiteur voit les trajets puis on lui demande de se '
        'connecter pour réserver, $width px', (tester) async {
      await remplir();
      await ouvrir(tester, rechercherRoute, size);
      expect(find.text('Korhogo'), findsWidgets);
      expect(find.text('Profil visible une fois connecté'), findsOneWidget);
      expect(find.textContaining('yao'), findsNothing);
      expect(find.textContaining('Yao'), findsNothing);

      await toucher(tester, find.text('Réserver'));
      expect(find.text('Connectez-vous pour réserver'), findsOneWidget);
      expect(find.text('Créer un compte'), findsWidgets);
      await toucher(
        tester,
        find.widgetWithText(PaperButton, 'Se connecter').last,
      );
      expect(find.textContaining('Votre trajet Abidjan → Korhogo'), findsOne);
      expect(tester.takeException(), isNull);

      // Une fois connecté, le trajet choisi se rouvre.
      TripsSession.instance.simuler(uid: 'awa', email: 'awa@exemple.ci');
      ouvrirEspace(tester.element(find.byType(PageAcces)), 'mixte');
      await attendre(tester, 50);
      expect(find.text('Réserver ce trajet'), findsOneWidget);
      expect(ApresConnexion.enAttente, isNull);
      expect(tester.takeException(), isNull);
      await fermer(tester);
    });

    testWidgets('l’annonce d’un visiteur l’attend après sa connexion, '
        '$width px', (tester) async {
      await remplir();
      await ouvrir(tester, annonceRoute, size);
      expect(find.text('Préparez votre annonce sans compte'), findsOneWidget);
      expect(find.text('Documents à envoyer avant de publier'), findsNothing);
      expect(tester.takeException(), isNull);
      await fermer(tester);

      final b = Brouillon()
        ..villeDepart = 'Abidjan'
        ..villeArrivee = 'Bouaké'
        ..nom.text = 'Toyota Yaris';
      final copie = b.copie();
      b.dispose();
      await remplir();
      ApresConnexion.garder(AnnonceEnAttente(copie, etape: 3));
      await ouvrir(tester, annonceRoute, size);
      // Tant qu'il n'est pas connecté, l'annonce reste gardée.
      expect(ApresConnexion.enAttente, isNotNull);
      await fermer(tester);

      TripsSession.instance.simuler(uid: 'awa', email: 'awa@exemple.ci');
      await ouvrir(tester, annonceRoute, size);
      expect(ApresConnexion.enAttente, isNull);
      expect(find.text('Étape 4 sur 4'), findsOneWidget);
      expect(find.textContaining('Toyota Yaris'), findsWidgets);
      expect(tester.takeException(), isNull);
      await fermer(tester);
    });

    testWidgets('publier demande de se connecter, $width px', (tester) async {
      await remplir();
      final b = Brouillon()..nom.text = 'Toyota Yaris';
      ApresConnexion.garder(AnnonceEnAttente(b, etape: 3));
      TripsSession.instance.simuler(uid: 'awa', email: 'awa@exemple.ci');
      await ouvrir(tester, annonceRoute, size);
      // La session s'est fermée entre-temps.
      TripsSession.instance.simuler(uid: '');
      await attendre(tester);
      await toucher(tester, find.text('Publier le trajet'));
      expect(find.text('Connectez-vous pour publier'), findsOneWidget);
      await toucher(tester, find.widgetWithText(PaperButton, 'Se connecter'));
      final suite = ApresConnexion.enAttente;
      expect(suite, isA<AnnonceEnAttente>());
      expect((suite! as AnnonceEnAttente).brouillon.nom.text, 'Toyota Yaris');
      expect((await db.collection('annonces').get()).docs.length, 1);
      expect(tester.takeException(), isNull);
      await fermer(tester);
    });

    testWidgets('toutes les villes au départ, $width px', (tester) async {
      await remplir();
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTripsTheme(),
          home: Scaffold(
            body: Center(child: BilletRecherche(stacked: width < 860)),
          ),
        ),
      );
      expect(villesProposees(), villesConnues);
      await toucher(tester, find.text('Abidjan'));
      expect(find.textContaining('partez-vous'), findsOneWidget);
      // La liste tenue par l'administration a pris le relais.
      expect(villesProposees().length, depart.lieux.length + 1);
      await tester.enterText(find.byType(TextField), 'odienne');
      await tester.pump();
      await toucher(tester, find.text('Odienné'));
      expect(find.text('Odienné'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await fermer(tester);
    });
  }

  testWidgets('l’en-tête tient sur une fenêtre étroite d’ordinateur', (
    tester,
  ) async {
    for (final width in const [900.0, 960.0, 1024.0, 1280.0]) {
      for (final route in const ['/visiteur', '/contact', rechercherRoute]) {
        await remplir();
        await ouvrir(tester, route, Size(width, 800));
        expect(tester.takeException(), isNull, reason: '$route $width');
        await fermer(tester);
      }
    }
  });

  testWidgets('sans vitrine, les villes et les prix de l’appli servent', (
    tester,
  ) async {
    await remplir(vitrine: false);
    await tester.runAsync(() async {
      EspaceMembre.instance.ouvrirVilles();
      for (var i = 0; i < 40 && EspaceMembre.instance.villes.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    });
    final espace = EspaceMembre.instance;
    expect(espace.villes.length, depart.lieux.length);
    expect(espace.bareme!.plafond('Abidjan', 'Bouaké'), 343 * 16);
    await fermer(tester);
  });

  group('inscription', () {
    Future<List<SignupData>> inscrire(
      WidgetTester tester,
      DateTime naissance,
    ) async {
      final comptes = <SignupData>[];
      tester.view
        ..physicalSize = const Size(1440, 1300)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTripsTheme(),
          home: SignupPage(onCreateAccount: (data) async => comptes.add(data)),
        ),
      );
      await attendre(tester);
      final champs = find.byType(TextFormField);
      for (final (i, texte) in [
        'Awa Koné',
        dateChiffres(naissance).replaceAll('/', ''),
        '0700000000',
        'awa@exemple.ci',
        'motdepasse1',
      ].indexed) {
        await tester.enterText(champs.at(i), texte);
      }
      await tester.tap(
        find.bySemanticsLabel(RegExp('Accepter les conditions')),
      );
      await tester.pump();
      await toucher(tester, find.text('Créer mon compte'));
      return comptes;
    }

    final now = DateTime.now();
    testWidgets('18 ans aujourd’hui : accepté', (tester) async {
      final birth = DateTime(now.year - 18, now.month, now.day);
      final comptes = await inscrire(tester, birth);
      expect(comptes.single.birth, birth);
      expect(find.text(AuthService.refusMineur), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('18 ans demain : refusé', (tester) async {
      final comptes = await inscrire(
        tester,
        DateTime(now.year - 18, now.month, now.day + 1),
      );
      expect(comptes, isEmpty);
      expect(find.text(AuthService.refusMineur), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    test('la date de naissance n’est pas dans le profil public', () async {
      final base = FakeFirebaseFirestore();
      await AuthService.creerProfil(
        base,
        uid: 'u',
        name: ' Awa ',
        email: 'awa@exemple.ci',
        numero: '+2250700000000',
        naissance: DateTime(1998, 3, 5),
      );
      final profil = (await base.doc('users/u').get()).data()!;
      expect(profil.keys.toSet(), {
        'name',
        'email',
        'numero',
        'role',
        'createdAt',
      });
      final date =
          (await base.doc('naissances/u').get()).data()!['date_naissance']
              as Timestamp;
      expect(date.toDate().toUtc(), DateTime.utc(1998, 3, 5));
    });

    test('la date se met en forme pendant la frappe', () {
      String taper(String touches) {
        var valeur = TextEditingValue.empty;
        for (final touche in touches.split('')) {
          final texte = '${valeur.text}$touche';
          valeur = const FormatDate().formatEditUpdate(
            valeur,
            TextEditingValue(
              text: texte,
              selection: TextSelection.collapsed(offset: texte.length),
            ),
          );
        }
        return valeur.text;
      }

      expect(taper('05031998'), '05/03/1998');
      expect(taper('5/3/1998'), '05/03/1998');
      expect(taper('05/03/19981'), '05/03/1998');
    });
  });
}
