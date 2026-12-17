import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Point d'accès unique à Firestore. Les tests y branchent une fausse base.
abstract final class Base {
  static FirebaseFirestore? _fausse;

  static FirebaseFirestore get firestore =>
      _fausse ?? FirebaseFirestore.instance;

  @visibleForTesting
  static set firestore(FirebaseFirestore base) => _fausse = base;

  /// Faux dans les tests d'interface qui n'ont pas de base.
  static bool get disponible => _fausse != null || Firebase.apps.isNotEmpty;
}
