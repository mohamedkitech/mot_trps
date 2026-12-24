import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter/foundation.dart';
import 'package:posthog_flutter/posthog_flutter.dart';

/// Envoie un événement à PostHog, par exemple `mesurer('trajet_publie')`.
///
/// L'envoi ne bloque jamais l'écran, et une erreur de mesure (réseau coupé,
/// bloqueur de publicité sur le site) ne casse jamais le parcours de
/// l'utilisateur. N'envoyez jamais de donnée personnelle dans [proprietes] :
/// ni nom, ni e-mail, ni numéro de téléphone.
void mesurer(String evenement, [Map<String, Object>? proprietes]) {
  try {
    unawaited(
      Posthog()
          .capture(eventName: evenement, properties: proprietes)
          .catchError((Object error) => debugPrint('PostHog : $error')),
    );
  } on Object catch (error) {
    debugPrint('PostHog : $error');
  }
}

String _identifie = '';

/// Relie, dans PostHog, l'appareil au compte connecté. Tout ce que la
/// personne a fait avant, encore anonyme, est rattaché à sa fiche. Seuls
/// l'identifiant du compte, le rôle, la date d'inscription et l'état des
/// vérifications sont envoyés : ni nom, ni e-mail, ni téléphone.
void identifier(String uid, Map<String, dynamic> profil) {
  final createdAt = profil['createdAt'];
  final proprietes = <String, Object>{
    'role': profil['role']?.toString() ?? 'mixte',
    'identite_verifiee':
        profil['compteVerifie'] == true || profil['identityVerified'] == true,
    'permis_verifie': profil['licenseVerified'] == true,
    if (createdAt is Timestamp)
      'inscrit_le': createdAt.toDate().toIso8601String(),
  };
  // La fiche n'est mise à jour que si quelque chose a changé.
  final signature = '$uid $proprietes';
  if (signature == _identifie) return;
  _identifie = signature;
  _sansRisque(() => Posthog().identify(userId: uid, userProperties: proprietes));
}

/// À la déconnexion : un nouvel identifiant anonyme, pour que la personne
/// suivante sur le même appareil ne soit pas mélangée à la précédente.
void oublierIdentite() {
  if (_identifie.isEmpty) return;
  _identifie = '';
  _sansRisque(() => Posthog().reset());
}

void _sansRisque(Future<void> Function() appel) {
  try {
    unawaited(
      appel().catchError((Object error) => debugPrint('PostHog : $error')),
    );
  } on Object catch (error) {
    debugPrint('PostHog : $error');
  }
}
