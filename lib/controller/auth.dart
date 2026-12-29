import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/controller/verification_service.dart';

class AuthService {
  AuthService({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  Future<String> signup({
    required String name,
    required String email,
    required String password,
    required String numero,
    required DateTime naissance,
  }) async {
    if (!VerificationService.estMajeur(naissance, DateTime.now())) {
      throw StateError(refusMineur);
    }
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = credential.user;
    if (user == null) {
      throw StateError('Firebase n’a pas retourné le compte créé.');
    }

    try {
      await creerProfil(
        _firestore,
        uid: user.uid,
        name: name,
        email: email,
        numero: numero,
        naissance: naissance,
      );
    } on Object {
      // Sans profil, ce compte ne pourrait ni se connecter ni être recréé avec
      // la même adresse : on le retire pour que la personne puisse réessayer.
      try {
        await user.delete();
      } on Object catch (error) {
        debugPrint('Compte incomplet non retiré : $error');
      }
      rethrow;
    }
    return 'mixte';
  }

  static const refusMineur =
      'YaPlace est réservé aux personnes de 18 ans et plus. Votre compte n’a '
      'pas été créé.';

  /// Écrit le profil d'un nouveau membre et sa date de naissance, en une seule
  /// opération. Le profil est lisible par tous les membres ; la date de
  /// naissance est rangée à part, lisible par la personne et par l'équipe.
  /// `firestore.rules` vérifie lui aussi les 18 ans.
  @visibleForTesting
  static Future<void> creerProfil(
    FirebaseFirestore firestore, {
    required String uid,
    required String name,
    required String email,
    required String numero,
    required DateTime naissance,
  }) {
    final batch = firestore.batch()
      ..set(firestore.collection('naissances').doc(uid), {
        // Minuit UTC : le même jour partout, quel que soit le fuseau.
        'date_naissance': Timestamp.fromDate(
          DateTime.utc(naissance.year, naissance.month, naissance.day),
        ),
        'createdAt': FieldValue.serverTimestamp(),
      })
      ..set(firestore.collection('users').doc(uid), {
        'name': name.trim(),
        'email': email.trim(),
        'numero': numero.trim(),
        'role': 'mixte',
        'createdAt': FieldValue.serverTimestamp(),
      });
    return batch.commit();
  }

  Future<AuthLoginResult> login({
    required String email,
    required String password,
  }) async {
    final session = TripsSession.instance..fermeture = null;
    final credential = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = credential.user;
    if (user == null) {
      throw StateError('Firebase n’a pas retourné le compte connecté.');
    }

    final DocumentSnapshot<Map<String, dynamic>> profile;
    try {
      profile = await _firestore
          .collection('users')
          .doc(user.uid)
          .get(const GetOptions(source: Source.server));
    } on FirebaseException {
      // La session a pu fermer un compte suspendu pendant cette lecture.
      if (session.fermeture case final motif?) throw StateError(motif);
      rethrow;
    }
    final data = profile.data();
    if (!profile.exists || data == null) {
      await _auth.signOut();
      throw StateError(
        'Aucun profil YaPlace n’est associé à ce compte. Créez un compte avant de vous connecter.',
      );
    }

    if (TripsSession.motifBlocage(data) case final motif?) {
      await _auth.signOut();
      throw StateError(motif);
    }

    final phoneNumber = data['numero']?.toString().trim() ?? '';
    if (phoneNumber.isEmpty) {
      await _auth.signOut();
      throw StateError(
        'Aucun numéro de téléphone n’est enregistré sur ce compte.',
      );
    }

    return AuthLoginResult(phoneNumber: normalizePhoneNumber(phoneNumber));
  }

  Future<void> sendPasswordResetEmail(String email) {
    return _auth.sendPasswordResetEmail(email: email.trim());
  }

  Future<PhoneOtpSession> sendPhoneCode({
    required String phoneNumber,
    required void Function(String role) onAutoVerified,
  }) async {
    final normalizedPhone = normalizePhoneNumber(phoneNumber);
    if (kIsWeb) {
      final confirmation = await _auth.signInWithPhoneNumber(normalizedPhone);
      return PhoneOtpSession(
        phoneNumber: normalizedPhone,
        verificationId: confirmation.verificationId,
      );
    }

    final completer = Completer<PhoneOtpSession>();
    await _auth.verifyPhoneNumber(
      phoneNumber: normalizedPhone,
      timeout: const Duration(seconds: 60),
      verificationCompleted: (credential) async {
        try {
          final role = await _verifyAndLinkPhone(
            credential: credential,
            phoneNumber: normalizedPhone,
          );
          onAutoVerified(role);
          if (!completer.isCompleted) {
            completer.complete(
              PhoneOtpSession(
                phoneNumber: normalizedPhone,
                automaticallyVerified: true,
              ),
            );
          }
        } catch (error, stackTrace) {
          if (!completer.isCompleted) {
            completer.completeError(error, stackTrace);
          }
        }
      },
      verificationFailed: (error) {
        if (!completer.isCompleted) completer.completeError(error);
      },
      codeSent: (verificationId, _) {
        if (!completer.isCompleted) {
          completer.complete(
            PhoneOtpSession(
              phoneNumber: normalizedPhone,
              verificationId: verificationId,
            ),
          );
        }
      },
      codeAutoRetrievalTimeout: (verificationId) {
        if (!completer.isCompleted) {
          completer.complete(
            PhoneOtpSession(
              phoneNumber: normalizedPhone,
              verificationId: verificationId,
            ),
          );
        }
      },
    );
    return completer.future;
  }

  Future<String> verifyPhoneCode({
    required PhoneOtpSession session,
    required String smsCode,
  }) async {
    final verificationId = session.verificationId;
    if (verificationId == null || verificationId.isEmpty) {
      throw StateError('La session de vérification du téléphone est invalide.');
    }
    final credential = PhoneAuthProvider.credential(
      verificationId: verificationId,
      smsCode: smsCode.trim(),
    );
    return _verifyAndLinkPhone(
      credential: credential,
      phoneNumber: session.phoneNumber,
    );
  }

  Future<void> signOut() => _auth.signOut();

  Future<String> _verifyAndLinkPhone({
    required PhoneAuthCredential credential,
    required String phoneNumber,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError(
        'La session de connexion a expiré. Reconnectez-vous avant de vérifier votre téléphone.',
      );
    }

    final currentPhone = user.phoneNumber;
    if (currentPhone == null || currentPhone.isEmpty) {
      await user.linkWithCredential(credential);
    } else if (normalizePhoneNumber(currentPhone) ==
        normalizePhoneNumber(phoneNumber)) {
      await user.reauthenticateWithCredential(credential);
    } else {
      await user.updatePhoneNumber(credential);
    }

    final userReference = _firestore.collection('users').doc(user.uid);
    final userDocument = await userReference.get();
    final data = userDocument.data();
    if (!userDocument.exists || data == null) {
      throw StateError(
        'Le profil YaPlace associé à cette session est introuvable.',
      );
    }
    await userReference.set({
      'numero': normalizePhoneNumber(phoneNumber),
      'phoneVerified': true,
    }, SetOptions(merge: true));
    final role = data['role']?.toString().trim().toLowerCase();
    return role == null || role.isEmpty ? 'mixte' : role;
  }
}

class AuthLoginResult {
  const AuthLoginResult({required this.phoneNumber});

  final String phoneNumber;
}

class PhoneOtpSession {
  const PhoneOtpSession({
    required this.phoneNumber,
    this.verificationId,
    this.automaticallyVerified = false,
  });

  final String phoneNumber;
  final String? verificationId;
  final bool automaticallyVerified;
}

String normalizePhoneNumber(String phoneNumber) {
  final trimmed = phoneNumber.trim();
  final digits = trimmed.replaceAll(RegExp(r'[^\d+]'), '');
  if (digits.startsWith('+')) return digits;
  if (digits.startsWith('225')) return '+$digits';
  return '+225$digits';
}
