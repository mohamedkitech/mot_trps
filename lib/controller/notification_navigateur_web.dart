import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui';

import 'package:web/web.dart' as web;

enum EtatNotification { indisponible, aDemander, accordee, refusee }

bool get _disponible => globalContext.has('Notification');

EtatNotification get etatNotification {
  if (!_disponible) return EtatNotification.indisponible;
  return switch (web.Notification.permission) {
    'granted' => EtatNotification.accordee,
    'denied' => EtatNotification.refusee,
    _ => EtatNotification.aDemander,
  };
}

/// À appeler depuis un clic : les navigateurs refusent la demande sinon.
Future<EtatNotification> demanderNotification() async {
  if (_disponible) await web.Notification.requestPermission().toDart;
  return etatNotification;
}

/// Affiche une notification si l'onglet n'est pas sous les yeux.
void notifierNavigateur({
  required String titre,
  required String texte,
  required String groupe,
  required VoidCallback onClick,
}) {
  if (etatNotification != EtatNotification.accordee) return;
  if (web.document.hasFocus()) return;
  try {
    final notification = web.Notification(
      titre,
      web.NotificationOptions(
        body: texte,
        tag: groupe,
        icon: 'icons/Icon-192.png',
      ),
    );
    notification.onclick = ((web.Event _) {
      web.window.focus();
      notification.close();
      onClick();
    }).toJS;
  } catch (_) {
    // Chrome sur Android n'accepte que les notifications d'un service worker :
    // le compteur de l'onglet et la note dans la page suffisent alors.
  }
}
