import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:trips/controller/base.dart';
import 'package:trips/controller/mesure.dart';
import 'package:trips/controller/trajet_service.dart';

/// L'utilisateur connecté et son profil, en direct. C'est la source unique du
/// nom affiché dans l'en-tête, le menu, l'accueil et l'administration.
class TripsSession extends ChangeNotifier {
  TripsSession._();

  static final TripsSession _instance = TripsSession._();

  static TripsSession get instance => _instance.._start();

  bool _started = false;
  bool _restored = false;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _profileListener;
  User? _user;
  String _uid = '';
  String _authEmail = '';
  Map<String, dynamic> _profile = const {};
  bool _loaded = false;

  /// Pourquoi la session vient d'être fermée d'office, ou `null`. La page de
  /// connexion l'affiche : la fermeture peut survenir pendant qu'elle lit
  /// encore le profil, et Firestore ne répond alors que « accès refusé ».
  String? fermeture;

  void _start() {
    // Sans Firebase (tests d'interface), la session reste celle d'un visiteur.
    if (_started || !Base.ouverte) return;
    _started = true;
    FirebaseAuth.instance.userChanges().listen(_onUser);
  }

  /// Firebase a fini de démarrer : on sait tout de suite si quelqu'un était
  /// connecté. S'il a échoué, la session reste celle d'un visiteur.
  void reprendre() {
    if (Base.ouverte) {
      _onUser(FirebaseAuth.instance.currentUser);
    } else {
      notifyListeners();
    }
  }

  /// Ouvre une session sans authentification, pour les tests.
  @visibleForTesting
  void simuler({required String uid, String email = ''}) {
    _started = true;
    _restored = true;
    _open(uid, email);
  }

  void _onUser(User? user) {
    _user = user;
    _restored = true;
    _open(user?.uid ?? '', user?.email ?? '');
  }

  void _open(String uid, String email) {
    _authEmail = email;
    if (uid == _uid) {
      notifyListeners();
      return;
    }
    unawaited(_profileListener?.cancel());
    _profileListener = null;
    _uid = uid;
    _profile = const {};
    _loaded = false;
    if (uid.isEmpty) oublierIdentite();
    if (uid.isNotEmpty) {
      _profileListener = Base.firestore
          .collection('users')
          .doc(uid)
          // Prévient aussi quand la base confirme la copie gardée ici.
          .snapshots(includeMetadataChanges: true)
          .listen(
            (snapshot) {
              _profile = snapshot.data() ?? const {};
              _loaded = true;
              notifyListeners();
              if (snapshot.exists) identifier(uid, _profile);
              // Suspendu ou archivé par l'équipe : la session se ferme tout
              // de suite, même si Firebase Auth n'a pas encore bloqué le
              // compte. La copie gardée par le navigateur ne compte pas : elle
              // peut dater d'avant une réactivation.
              if (snapshot.metadata.isFromCache) return;
              fermeture = motifBlocage(_profile);
              if (bloque && _user != null) unawaited(signOut());
            },
            onError: (Object _) {
              _loaded = true;
              notifyListeners();
            },
          );
    }
    notifyListeners();
  }

  /// On sait si quelqu'un est connecté. Au chargement de la page, Firebase met
  /// un instant à retrouver la session précédente.
  bool get restauree => _restored || !(Base.disponible || Base.enDemarrage);

  String get uid => _uid;
  bool get signedIn => _uid.isNotEmpty;

  /// Le compte d'authentification, absent dans les tests.
  User? get user => _user;
  bool get emailVerified =>
      _user?.emailVerified ?? _profile['emailVerified'] == true;
  bool get phoneVerified =>
      _profile['phoneVerified'] == true ||
      (_user?.phoneNumber ?? '').isNotEmpty;
  String get phone =>
      _text(_user?.phoneNumber) ?? _text(_profile['numero']) ?? '';

  /// Le profil est lu : le nom affiché est le bon.
  bool get loaded => _loaded;
  Map<String, dynamic> get profile => _profile;
  bool get isAdmin => roleEstAdmin(_profile['role']);

  /// Le compte est suspendu ou archivé.
  bool get bloque => motifBlocage(_profile) != null;

  /// Ce qu'on dit à une personne dont le compte est suspendu ou archivé ;
  /// `null` si le compte est utilisable.
  static String? motifBlocage(Map<String, dynamic> profile) {
    final status = profile['accountStatus']?.toString().toLowerCase() ?? '';
    if (status == 'deleted') return 'Ce compte a été supprimé.';
    if (profile['suspended'] == true ||
        status == 'suspended' ||
        status == 'suspendu') {
      return 'Ce compte est suspendu. Contactez l’assistance YaPlace.';
    }
    return null;
  }

  bool get isVerified =>
      _profile['compteVerifie'] == true || _profile['identityVerified'] == true;
  String get email => _text(_profile['email']) ?? _authEmail;

  /// Nom complet, ou une chaîne vide tant que le profil n'est pas lu.
  String get name {
    final stored =
        _text(_profile['name']) ??
        _text([_profile['prenom'], _profile['nom']].nonNulls.join(' ')) ??
        _text(_user?.displayName);
    if (stored != null) return stored;
    if (!_loaded) return '';
    return _text(email.split('@').first) ?? 'Voyageur';
  }

  String get firstName => name.split(RegExp(r'\s+')).first;

  Future<void> signOut() => FirebaseAuth.instance.signOut();

  static String? _text(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }
}
