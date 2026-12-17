import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/session.dart';

/// Où en est une vérification.
enum EtatVerif {
  faite('Vérifié'),
  enAttente('En cours d’examen'),
  refusee('Refusé'),
  aCompleter('À compléter'),
  retiree('Retiré'),
  absente('À faire');

  const EtatVerif(this.label);

  final String label;

  bool get ok => this == faite;

  /// L'administration a rendu le dossier : il faut le renvoyer.
  bool get rendu => this == refusee || this == aCompleter || this == retiree;
  bool get ouvert => this == absente || rendu;
}

/// Les quatre vérifications du compte connecté, lues dans son profil.
class Verifications {
  Verifications.de(TripsSession session)
    : _profile = session.profile,
      telephone = session.phoneVerified ? EtatVerif.faite : EtatVerif.absente,
      // Le profil ne suit l'authentification qu'après confirmation.
      email = session.emailVerified && session.profile['emailVerified'] == true
          ? EtatVerif.faite
          : EtatVerif.absente;

  final Map<String, dynamic> _profile;
  final EtatVerif telephone;
  final EtatVerif email;

  EtatVerif get identite =>
      _profile['compteVerifie'] == true || _profile['identityVerified'] == true
      ? EtatVerif.faite
      : _du(_profile['statutVerification']);

  EtatVerif get permis => _profile['licenseVerified'] == true
      ? EtatVerif.faite
      : _du(_profile['statutPermis']);

  bool get completes => email.ok && telephone.ok && identite.ok && permis.ok;

  String get motifIdentite => texteDe(_profile['verificationRejectionReason']);
  String get motifPermis => texteDe(_profile['motifPermis']);

  DateTime? get identiteEnvoyeeLe =>
      dateDe(_profile['dateDemandeVerification']);
  DateTime? get permisEnvoyeLe => dateDe(_profile['dateDemandePermis']);

  static EtatVerif _du(dynamic statut) => switch (texteDe(statut)) {
    'en_attente' => EtatVerif.enAttente,
    'rejete' => EtatVerif.refusee,
    'a_completer' => EtatVerif.aCompleter,
    'revoque' => EtatVerif.retiree,
    _ => EtatVerif.absente,
  };
}

/// La date de naissance a d'abord été un texte libre. `null` si elle n'est pas
/// une date.
DateTime? naissanceDe(dynamic value) =>
    dateDe(value) ?? dateDeChiffres(texteDe(value));

/// Ce qu'il faut dire quand une action échoue.
String raisonDe(Object error) => switch (error) {
  StateError(:final message) => message,
  FirebaseException(code: 'permission-denied') =>
    'cette action n’est pas autorisée sur votre compte.',
  FirebaseException(code: 'unavailable' || 'network-request-failed') =>
    'la connexion ne répond pas. Vérifiez votre réseau, puis réessayez.',
  FirebaseException(code: 'too-many-requests') =>
    'trop de demandes d’affilée. Attendez quelques minutes.',
  FirebaseException(:final code) => 'une erreur est survenue ($code).',
  _ => 'une erreur est survenue. Réessayez.',
};
