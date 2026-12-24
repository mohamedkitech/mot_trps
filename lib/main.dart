import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:device_preview/device_preview.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:sentry_flutter/sentry_flutter.dart' show SentryWidget;
// Les espaces admin et support ne servent qu'à l'équipe : ils sont
// téléchargés à la première visite de leur page, pas au démarrage du site.
import 'package:trips/administrateur/home_admin.dart'
    deferred as administrators;
import 'package:trips/connexion/login.dart';
import 'package:trips/connexion/signup.dart';
import 'package:trips/controller/suivi_erreurs.dart';
import 'package:trips/dashboard/annonce.dart';
import 'package:trips/dashboard/app_drawer.dart';
import 'package:trips/dashboard/home_page.dart';
import 'package:trips/dashboard/messagerie.dart';
import 'package:trips/dashboard/profil.dart';
import 'package:trips/dashboard/rechercher.dart';
import 'package:trips/dashboard/reservation.dart';
import 'package:trips/dashboard/reservation_cond.dart';
import 'package:trips/dashboard/trajets.dart';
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
  await demarrerAvecSentry(_demarrer);
}

Future<void> _demarrer() async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Les données déjà lues restent dans le navigateur : à la visite suivante,
  // les pages s'affichent tout de suite, puis se mettent à jour.
  if (kIsWeb) {
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      webPersistentTabManager: WebPersistentMultipleTabManager(),
    );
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
}

/// Toutes les pages du site, par adresse.
final tripsPages = <String, WidgetBuilder>{
  '/': (_) => const HomeVisiteur(),
  '/visiteur': (_) => const HomeVisiteur(),
  '/propos': (_) => const Propos(),
  '/contact': (_) => const Contact(),
  '/condition': (_) => const Condition(),
  '/politique': (_) => const Politique(),
  '/connexion': (_) => const Login(),
  '/inscription': (_) => const SignupPage(),
  dashboardRoute: (_) => const HomePage(),
  rechercherRoute: (_) => const Rechercher(),
  annonceRoute: (_) => const Annonce(),
  reservationRoute: (_) => const Reservation(),
  reservationCondRoute: (_) => const ReservationCond(),
  trajetsRoute: (_) => const Trajets(),
  messagesRoute: (_) => const Messagerie(),
  profilRoute: (_) => const Profil(),
  adminRoute: (_) =>
      _ADemande(administrators.loadLibrary, () => administrators.HomeAdmin()),
  supportRoute: (_) =>
      _ADemande(support.loadLibrary, () => support.HomeSupport()),
};

/// Une page dont le code est téléchargé à sa première ouverture.
class _ADemande extends StatefulWidget {
  const _ADemande(this.charger, this.page);

  final Future<void> Function() charger;
  final Widget Function() page;

  @override
  State<_ADemande> createState() => _ADemandeState();
}

class _ADemandeState extends State<_ADemande> {
  late final Future<void> _pret = widget.charger();

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _pret,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.done &&
          !snapshot.hasError) {
        return widget.page();
      }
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
