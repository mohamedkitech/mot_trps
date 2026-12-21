import 'package:device_preview/device_preview.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/administrateur/home_admin.dart';
import 'package:trips/connexion/login.dart';
import 'package:trips/connexion/signup.dart';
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
import 'package:trips/support/home_support.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/visiteur/condition.dart';
import 'package:trips/visiteur/contact.dart';
import 'package:trips/visiteur/home_visiteur.dart';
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
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(
    _apercu
        ? DevicePreview(
            tools: [...DevicePreview.defaultTools],
            builder: (context) => const MyApp(),
          )
        : const MyApp(),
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
  adminRoute: (_) => const HomeAdmin(),
  supportRoute: (_) => const HomeSupport(),
};

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'YaPlace',
    debugShowCheckedModeBanner: false,
    navigatorKey: tripsNavigatorKey,
    navigatorObservers: [pagesOuvertes],
    theme: buildTripsTheme(),
    locale: const Locale('fr'),
    supportedLocales: const [Locale('fr')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (context, child) => NotificationHost(child: child!),
    routes: tripsPages,
    // Une adresse ouverte directement n'affiche que sa page. Sans cela,
    // Flutter construirait aussi l'accueil, caché dessous.
    onGenerateInitialRoutes: (name) {
      final known = tripsPages.containsKey(name) ? name : '/';
      return [
        MaterialPageRoute<void>(
          settings: RouteSettings(name: known),
          builder: tripsPages[known]!,
        ),
      ];
    },
    onUnknownRoute: (_) => MaterialPageRoute<void>(
      settings: const RouteSettings(name: '/'),
      builder: tripsPages['/']!,
    ),
  );
}
