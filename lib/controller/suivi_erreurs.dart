import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

/// Sentry : les erreurs de l'appli (Android, iOS et site) remontent dans le
/// projet « yaplace » de l'organisation k-itech. Le DSN est une clé
/// publique, faite pour être intégrée à l'appli : ce n'est pas un secret.
const _dsn =
    'https://f26f4f4b9c3dc870e88cb1e34708f7c5@o4512645876744192.ingest.us.sentry.io/4512652049121281';

/// Démarre Sentry, puis lance [appli]. Une erreur au démarrage (Firebase
/// compris) est déjà captée.
Future<void> demarrerAvecSentry(FutureOr<void> Function() appli) =>
    SentryFlutter.init((options) {
      options.dsn = _dsn;
      // Sépare, dans Sentry, les erreurs des versions publiées de celles
      // vues pendant le développement.
      options.environment = kReleaseMode ? 'production' : 'developpement';
      // Aucune donnée personnelle (adresse IP, identifiants) n'est envoyée.
      options.sendDefaultPii = false;
      // Une ouverture de page sur cinq est mesurée pour les performances.
      options.tracesSampleRate = 0.2;
    }, appRunner: appli);

/// Note les pages ouvertes : chaque erreur arrive avec le chemin suivi.
final sentryPages = SentryNavigatorObserver();

/// Déclenche une erreur volontaire, pour vérifier qu'elle arrive dans Sentry.
Never erreurDeTestSentry() =>
    throw StateError('Erreur de test : Sentry est bien configuré.');
