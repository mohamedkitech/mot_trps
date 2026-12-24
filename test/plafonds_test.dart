import 'dart:convert';
import 'dart:io';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trips/controller/base.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/plafonds.dart';
import 'package:trips/dashboard/annonce/brouillon.dart';

DepartBareme _depart() => DepartBareme.depuis(
  jsonDecode(File(fichierBaremeInitial).readAsStringSync())
      as Map<String, dynamic>,
);

/// Le barème tel qu'il revient de Firestore après un enregistrement.
Bareme _enregistre(Bareme bareme) => Bareme.depuis({
  ...bareme.versDocument(auteur: 'test'),
  'mis_a_jour_le': null,
});

void main() {
  // Le faux Firestore doit exister avant le premier FieldValue créé.
  Base.firestore = FakeFirebaseFirestore();

  group('données de départ', () {
    final depart = _depart();

    test('54 villes et 13 communes, chacune avec des lieux', () {
      expect(depart.lieux.where((p) => !p.commune), hasLength(54));
      expect(depart.lieux.where((p) => p.commune), hasLength(13));
      for (final place in depart.lieux) {
        expect(place.lieux, isNotEmpty, reason: place.nom);
      }
      expect(depart.bareme.kmVilles, hasLength(54 * 53 ~/ 2));
      expect(depart.bareme.kmCommunes, hasLength(13 * 12 ~/ 2));
    });

    test('chaque paire de lieux a un plafond', () {
      expect(depart.bareme.toutCalculer(), hasLength(67 * 66 ~/ 2));
    });
  });

  group('calcul des plafonds', () {
    final bareme = _enregistre(_depart().bareme);

    test('entre villes : km × 4 000 / 250', () {
      expect(bareme.plafond('Abidjan', 'Bouaké'), 343 * 16);
      expect(bareme.plafond('Bouaké', 'Abidjan'), 343 * 16);
      expect(bareme.plafond('Abidjan', 'Grand-Bassam'), 42 * 16);
      expect(bareme.explication('Abidjan', 'Bouaké'), contains('343 km'));
    });

    test('dans Abidjan : même commune, voisines, très éloignées', () {
      expect(bareme.plafond('Cocody', 'Cocody'), 2000);
      expect(bareme.plafond('Cocody', 'Plateau'), 5000);
      expect(bareme.plafond('Yopougon', 'Bingerville'), 10000);
      // 16 km de route : au-delà du seuil de 15 km.
      expect(bareme.plafond('Cocody', 'Yopougon'), 10000);
      // Abidjan compte comme le Plateau.
      expect(bareme.plafond('Abidjan', 'Cocody'), 5000);
      expect(bareme.plafond('Abidjan', 'Plateau'), 2000);
    });

    test('d’une commune vers une autre ville : depuis Abidjan', () {
      expect(bareme.plafond('Yopougon', 'Bouaké'), 343 * 16);
    });

    test('dans une même ville, d’un lieu à un autre', () {
      expect(bareme.plafond('Bouaké', 'Bouaké'), 2000);
      expect(bareme.plafond('Ville inconnue', 'Ville inconnue'), 2000);
    });

    test('une ville sans distance n’a pas de plafond', () {
      expect(bareme.plafond('Abidjan', 'Ville inconnue'), isNull);
      expect(bareme.connait('Ville inconnue'), isFalse);
    });

    test('changer la formule change tous les plafonds', () {
      final draft = bareme.copie()
        ..prixReference = 5000
        ..voisines = 4000
        ..seuilKm = 20;
      final saved = _enregistre(draft);
      expect(saved.plafond('Abidjan', 'Bouaké'), 343 * 20);
      expect(saved.plafond('Cocody', 'Plateau'), 4000);
      expect(saved.plafond('Cocody', 'Yopougon'), 4000);
      expect(draft.pareil(bareme), isFalse);
      expect(bareme.copie().pareil(bareme), isTrue);
    });

    test('effacer une distance retire le plafond', () {
      final draft = bareme.copie();
      Bareme.ecrire(draft.kmVilles, 'Bouaké', 'Abidjan', null);
      expect(_enregistre(draft).plafond('Abidjan', 'Bouaké'), isNull);
      Bareme.ecrire(draft.kmVilles, 'Bouaké', 'Abidjan', 350);
      expect(_enregistre(draft).plafond('Abidjan', 'Bouaké'), 350 * 16);
    });

    test('une ville renommée garde ses distances', () {
      final draft = bareme.copie()..renommer('Bouaké', 'Bouake');
      final saved = _enregistre(draft);
      expect(saved.plafond('Abidjan', 'Bouake'), 343 * 16);
      expect(saved.plafond('Abidjan', 'Bouaké'), isNull);
      final commune = bareme.copie()..renommer('Cocody', 'Cocody-Riviera');
      expect(_enregistre(commune).plafond('Cocody-Riviera', 'Plateau'), 5000);
    });
  });

  group('installation', () {
    test('ajoute les villes sans toucher à celles qui existent', () async {
      final db = FakeFirebaseFirestore();
      Base.firestore = db;
      await db.doc('villes/abj').set({
        'nom_ville': 'Abidjan',
        'lieux_ville': ['Gare routière d’Adjamé', 'Mon lieu'],
      });
      await db.doc('villes/bke').set({
        'nom_ville': 'Bouake',
        'lieux_ville': ['Gare routière'],
      });
      final existing = [
        for (final doc in (await db.collection('villes').get()).docs)
          Ville.du(doc),
      ];
      final created = await installerBareme(
        depart: _depart(),
        existantes: existing,
        auteur: 'admin@exemple.ci',
      );
      expect(created, 65);
      final cities = (await db.collection('villes').get()).docs;
      expect(cities, hasLength(67));
      final abidjan = Ville.du(await db.doc('villes/abj').get());
      expect(abidjan.lieux, containsAll(['Mon lieu', 'Riviera 2']));
      expect(
        abidjan.lieux.where((p) => p == 'Gare routière d’Adjamé'),
        hasLength(1),
      );
      final bouake = Ville.du(await db.doc('villes/bke').get());
      expect(bouake.nom, 'Bouake');
      final saved = Bareme.depuis((await db.doc(cheminBareme).get()).data()!);
      // Le nom déjà en place sert de clé : c'est celui des trajets.
      expect(saved.plafond('Abidjan', 'Bouake'), 343 * 16);
      expect(saved.plafond('Cocody', 'Cocody'), 2000);
    });
  });

  group('brouillon d’annonce', () {
    test('le curseur va de 100 en 100 jusqu’au plafond exact', () {
      final stops = Brouillon.paliers(5488);
      expect(stops.first, 100);
      expect(stops.last, 5488);
      expect(stops[stops.length - 2], 5400);
      expect(Brouillon.paliers(80), [80]);
      expect(Brouillon.prixPropose(5488), 4100);
      expect(Brouillon.prixPropose(2000), 1500);
      expect(Brouillon.prixPropose(80), 80);
    });

    test('dans la même ville, le départ et l’arrivée diffèrent', () {
      final b = Brouillon()
        ..villeDepart = 'Cocody'
        ..villeArrivee = 'Cocody'
        ..lieuDepart = 'Angré'
        ..lieuArrivee = 'Angré';
      expect(b.memeVille, isTrue);
      expect(b.memeLieu, isTrue);
      b.lieuArrivee = 'Riviera 2';
      expect(b.memeLieu, isFalse);
      b
        ..choisirArrivee('Cocody')
        ..choisirDepart('Cocody');
      // Choisir la même ville ne retourne plus le trajet.
      expect((b.villeDepart, b.villeArrivee), ('Cocody', 'Cocody'));
      b.dispose();
    });
  });
}
