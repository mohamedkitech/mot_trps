import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

/// Point d'accès unique à Firestore. Les tests y branchent une fausse base.
abstract final class Base {
  static FirebaseFirestore? _fausse;

  static FirebaseFirestore get firestore =>
      _fausse ?? FirebaseFirestore.instance;

  @visibleForTesting
  static set firestore(FirebaseFirestore base) => _fausse = base;

  static Future<void>? _demarrage;
  static bool _terminee = false;
  static bool _ouverte = false;

  /// Suit le démarrage de Firebase. Sur téléphone, il fait plusieurs
  /// allers-retours avec Google : les pages publiques s'affichent sans
  /// l'attendre. [auTerme] est appelé dès qu'il a réussi ou échoué.
  static void demarrer(Future<void> firebase, {required VoidCallback auTerme}) {
    Future<void> suivre() async {
      try {
        await firebase;
        _ouverte = true;
      } finally {
        _terminee = true;
        auTerme();
      }
    }

    _terminee = false;
    _ouverte = false;
    _demarrage = suivre()..ignore();
  }

  /// Se termine quand Firebase est prêt, ou avec l'erreur qui l'en empêche.
  static Future<void> get prete => _demarrage ?? Future.value();

  static bool get enDemarrage => _demarrage != null && !_terminee;

  /// Firebase est prêt.
  static bool get ouverte => _ouverte;

  /// Les pages qui ont besoin de Firebase peuvent s'ouvrir. Toujours vrai dans
  /// les tests, qui ne le démarrent pas.
  static bool get utilisable => _demarrage == null || _ouverte;

  /// Faux dans les tests d'interface qui n'ont pas de base.
  static bool get disponible => _fausse != null || _ouverte;
}
