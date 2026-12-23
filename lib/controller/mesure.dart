import 'dart:async';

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
