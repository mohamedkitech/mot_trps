import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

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
  }) async {
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = credential.user;
    if (user == null) {
      throw StateError('Firebase n’a pas retourné le compte créé.');
    }

    await _firestore.collection('users').doc(user.uid).set({
      'name': name.trim(),
      'email': email.trim(),
      'numero': numero.trim(),
      'role': 'mixte',
      'createdAt': FieldValue.serverTimestamp(),
    });
    return 'mixte';
  }

  Future<AuthLoginResult> login({
    required String email,
    required String password,
  }) async {
    final credential = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = credential.user;
    if (user == null) {
      throw StateError('Firebase n’a pas retourné le compte connecté.');
    }

    final profile = await _firestore.collection('users').doc(user.uid).get();
    final data = profile.data();
    if (!profile.exists || data == null) {
      await _auth.signOut();
      throw StateError(
        'Aucun profil YaPlace n’est associé à ce compte. Créez un compte avant de vous connecter.',
      );
    }

    final accountStatus = data['accountStatus']?.toString().toLowerCase();
    if (data['suspended'] == true ||
        accountStatus == 'suspended' ||
        accountStatus == 'deleted') {
      await _auth.signOut();
      throw StateError(
        accountStatus == 'deleted'
            ? 'Ce compte a été supprimé.'
            : 'Ce compte est suspendu. Contactez l’assistance YaPlace.',
      );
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
