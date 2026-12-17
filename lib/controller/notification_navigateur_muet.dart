import 'dart:ui';

enum EtatNotification { indisponible, aDemander, accordee, refusee }

EtatNotification get etatNotification => EtatNotification.indisponible;

Future<EtatNotification> demanderNotification() async => etatNotification;

/// Affiche une notification si l'onglet n'est pas sous les yeux.
void notifierNavigateur({
  required String titre,
  required String texte,
  required String groupe,
  required VoidCallback onClick,
}) {}
