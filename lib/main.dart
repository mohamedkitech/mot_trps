import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:device_preview/device_preview.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:material_ui/material_ui.dart';
import 'package:sentry_flutter/sentry_flutter.dart' show SentryWidget;
// Les espaces admin et support ne servent qu'à l'équipe : ils sont
// téléchargés à la première visite de leur page, pas au démarrage du site.
import 'package:trips/administrateur/home_admin.dart'
    deferred as administrators;
import 'package:trips/controller/base.dart';
import 'package:trips/controller/recherche_en_attente.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/controller/suivi_erreurs.dart';
import 'package:trips/dashboard/app_drawer.dart';
// La connexion et l'espace du membre : téléchargés juste après l'accueil.
import 'package:trips/dashboard/espace.dart' deferred as espace;
import 'package:trips/dashboard/messagerie.dart';
import 'package:trips/firebase_options.dart';
import 'package:trips/support/home_support.dart' deferred as support;
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/visiteur/condition.dart';
import 'package:trips/visiteur/contact.dart';
import 'package:trips/visiteur/home_visiteur.dart';
import 'package:trips/visiteur/page_introuvable.dart';
import 'package:trips/visiteur/politique.dart';
import 'package:trips/visiteur/propos.dart';
import 'package:trips/widgets/navigation.dart';
import 'package:trips/widgets/notifications_messages.dart';
import 'package:trips/widgets/trips_footer.dart';

/// Affiche l'application dans le cadre de DevicePreview :
/// `flutter run -d chrome --dart-define=APERCU=true`
const _apercu = bool.fromEnvironment('APERCU');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Firebase et Sentry se chargent en même temps, pas l'un après l'autre. Si
  // Firebase échoue, l'erreur ressort dans [_demarrer], sous l'œil de Sentry.
  final firebase = _ouvrirFirebase()..ignore();
  await demarrerAvecSentry(() => _demarrer(firebase));
}

Future<void> _ouvrirFirebase() async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Les données déjà lues restent dans le navigateur : à la visite suivante,
  // les pages s'affichent tout de suite, puis se mettent à jour.
  if (kIsWeb) {
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      webPersistentTabManager: WebPersistentMultipleTabManager(),
    );
  }
}

Future<void> _demarrer(Future<void> firebase) async {
  Base.demarrer(firebase, auTerme: () => TripsSession.instance.reprendre());
  // L'accueil et les pages publiques s'affichent tout de suite. Pour les
  // autres, l'écran d'attente reste en place jusqu'à ce que tout soit prêt.
  final page = _pageDe(
    WidgetsBinding.instance.platformDispatcher.defaultRouteName,
  );
  if (page != null && !_publiques.contains(page)) {
    final morceau = switch (page) {
      adminRoute => _admin,
      supportRoute => _support,
      _ => _espace,
    };
    try {
      await Future.wait([Base.prete, morceau.charger()], eagerError: true);
    } on Object {
      // La page dira elle-même qu'elle n'a pas pu s'ouvrir.
    }
  }
  runApp(
    SentryWidget(
      child: _apercu
          ? DevicePreview(
              tools: [...DevicePreview.defaultTools],
              builder: (context) => const MyApp(),
            )
          : const MyApp(),
    ),
  );
  // Une fois l'accueil affiché et posé, le reste du site se télécharge en
  // arrière-plan : la page suivante s'ouvrira sans attendre.
  if (kIsWeb) {
    Timer(const Duration(seconds: 5), () => _espace.charger().ignore());
  }
  await Base.prete;
}

/// Les pages qui s'affichent sans attendre Firebase.
const _publiques = {
  '/',
  '/visiteur',
  '/propos',
  '/contact',
  '/condition',
  '/politique',
};

/// Toutes les pages du site, par adresse.
final tripsPages = <String, WidgetBuilder>{
  '/': (_) => const HomeVisiteur(),
  '/visiteur': (_) => const HomeVisiteur(),
  '/propos': (_) => const Propos(),
  '/contact': (_) => const Contact(),
  '/condition': (_) => const Condition(),
  '/politique': (_) => const Politique(),
  '/connexion': (_) =>
      _ADemande(_espace, () => espace.Login(), pourVisiteur: true),
  '/inscription': (_) =>
      _ADemande(_espace, () => espace.SignupPage(), pourVisiteur: true),
  dashboardRoute: (_) => _ADemande(_espace, () => espace.HomePage()),
  rechercherRoute: (_) => _ADemande(_espace, () => espace.Rechercher()),
  annonceRoute: (_) => _ADemande(_espace, () => espace.Annonce()),
  reservationRoute: (_) => _ADemande(_espace, () => espace.Reservation()),
  reservationCondRoute: (_) =>
      _ADemande(_espace, () => espace.ReservationCond()),
  trajetsRoute: (_) => _ADemande(_espace, () => espace.Trajets()),
  messagesRoute: (_) => _ADemande(_espace, () => const Messagerie()),
  profilRoute: (_) => _ADemande(_espace, () => espace.Profil()),
  adminRoute: (_) => _ADemande(_admin, () => administrators.HomeAdmin()),
  supportRoute: (_) => _ADemande(_support, () => support.HomeSupport()),
};

/// Une partie du site téléchargée à part, une seule fois.
class _Morceau {
  _Morceau(this._telecharger);

  final Future<void> Function() _telecharger;
  Future<void>? _enCours;

  /// Déjà là : ses pages s'ouvrent sans passer par l'écran d'attente.
  bool pret = false;

  Future<void> charger() => _enCours ??= _essayer();

  Future<void> _essayer() async {
    try {
      await _telecharger();
      pret = true;
    } on Object {
      // Réseau coupé : la prochaine ouverture essaiera de nouveau.
      _enCours = null;
      rethrow;
    }
  }
}

final _espace = _Morceau(espace.loadLibrary);
final _admin = _Morceau(administrators.loadLibrary);
final _support = _Morceau(support.loadLibrary);

/// Pour les tests : l'horloge simulée de Flutter ne sait pas télécharger un
/// deuxième morceau. Ils les chargent tous avant de commencer.
@visibleForTesting
Future<void> chargerTousLesMorceaux() async {
  await _espace.charger();
  await _admin.charger();
  await _support.charger();
}

/// Une page dont le code est téléchargé à sa première ouverture, et qui a
/// besoin de Firebase.
class _ADemande extends StatefulWidget {
  const _ADemande(this.morceau, this.page, {this.pourVisiteur = false});

  final _Morceau morceau;
  final Widget Function() page;

  /// La page ne sert qu'à qui n'est pas connecté.
  final bool pourVisiteur;

  @override
  State<_ADemande> createState() => _ADemandeState();
}

class _ADemandeState extends State<_ADemande> {
  late final Future<void> _charge = Future.wait([
    Base.prete,
    widget.morceau.charger(),
  ], eagerError: true);

  /// Ouverte avant de savoir si la personne était déjà connectée.
  final bool _tropTot = Base.enDemarrage;

  @override
  void initState() {
    super.initState();
    if (_tropTot && widget.pourVisiteur) unawaited(_verifier());
  }

  /// Un membre qui a touché un bouton de l'accueil avant que son compte soit
  /// retrouvé va dans son espace, pas à la page de connexion.
  Future<void> _verifier() async {
    try {
      await Base.prete;
    } on Object {
      return;
    }
    if (!mounted || !TripsSession.instance.signedIn) return;
    unawaited(
      Navigator.of(context).pushReplacementNamed(
        RechercheEnAttente.enAttente == null ? dashboardRoute : rechercherRoute,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _charge,
    builder: (context, snapshot) {
      if (widget.morceau.pret && Base.utilisable) return widget.page();
      return Scaffold(
        body: Center(
          child: snapshot.hasError
              ? const Text('Chargement impossible. Rechargez la page.')
              : const CircularProgressIndicator(),
        ),
      );
    },
  );
}

/// La page d'une adresse, sans ce qui suit « ? » ni la barre finale.
/// `null` quand aucune page ne correspond.
String? _pageDe(String? name) {
  var path = (name ?? '/').split('?').first.split('#').first.trim();
  if (path.isEmpty) path = '/';
  if (path.length > 1 && path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  return tripsPages.containsKey(path) ? path : null;
}

Route<void> _introuvable(String? name) => MaterialPageRoute<void>(
  settings: RouteSettings(name: name),
  builder: (_) => PageIntrouvable(adresse: name),
);

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'YaPlace',
    debugShowCheckedModeBanner: false,
    navigatorKey: tripsNavigatorKey,
    navigatorObservers: [pagesOuvertes, sentryPages],
    theme: buildTripsTheme(),
    locale: const Locale('fr'),
    supportedLocales: const [Locale('fr')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (context, child) => NotificationHost(child: child!),
    routes: tripsPages,
    // Une adresse ouverte directement n'affiche que sa page. Sans cela,
    // Flutter construirait aussi l'accueil, caché dessous.
    onGenerateInitialRoutes: (name) {
      final known = _pageDe(name);
      return [
        if (known == null)
          _introuvable(name)
        else
          MaterialPageRoute<void>(
            settings: RouteSettings(name: known),
            builder: tripsPages[known]!,
          ),
      ];
    },
    // Une adresse inconnue le dit, au lieu de ramener sans un mot à
    // l'accueil.
    onUnknownRoute: (settings) => _introuvable(settings.name),
  );
}
