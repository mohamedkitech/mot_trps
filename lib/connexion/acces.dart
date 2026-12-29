import 'dart:async';
import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/connexion/scene_acces.dart';
import 'package:trips/controller/apres_connexion.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/dashboard/app_drawer.dart';
import 'package:trips/papier/page.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/trips_motion.dart';

/// Ce que la connexion et l'inscription ont en commun : le décor animé, la
/// feuille du formulaire et l'ouverture du bon espace.

/// Mène la personne à son espace, selon son rôle.
void ouvrirEspace(BuildContext context, String role) {
  final navigator = Navigator.of(context);
  switch (role.trim().toLowerCase()) {
    case 'admin' || 'administrateur':
      unawaited(
        navigator.pushNamedAndRemoveUntil(adminRoute, (route) => false),
      );
    case 'support':
      unawaited(
        navigator.pushNamedAndRemoveUntil(supportRoute, (route) => false),
      );
    case _:
      unawaited(
        navigator.pushNamedAndRemoveUntil(dashboardRoute, (route) => false),
      );
      // Ce qui était commencé avant de se connecter reprend où il en était.
      final route = switch (ApresConnexion.enAttente) {
        RechercheInterrompue() => rechercherRoute,
        AnnonceEnAttente() => annonceRoute,
        null => null,
      };
      if (route != null) unawaited(navigator.pushNamed(route));
  }
}

String messageAuth(FirebaseAuthException error) => switch (error.code) {
  'invalid-email' => 'Cette adresse e-mail n’est pas valide.',
  'user-not-found' ||
  'wrong-password' ||
  'invalid-credential' => 'E-mail ou mot de passe incorrect.',
  'user-disabled' => 'Ce compte a été désactivé.',
  'email-already-in-use' =>
    'Un compte existe déjà avec cette adresse. Connectez-vous.',
  'weak-password' => 'Ce mot de passe est trop faible.',
  'operation-not-allowed' =>
    'La création de compte par e-mail n’est pas activée dans Firebase.',
  'invalid-phone-number' =>
    'Le numéro de téléphone du compte n’est pas valide.',
  'invalid-verification-code' => 'Ce code n’est pas le bon.',
  'session-expired' => 'Ce code a expiré. Demandez-en un nouveau.',
  'too-many-requests' =>
    'Trop de tentatives. Patientez quelques minutes avant de réessayer.',
  'network-request-failed' =>
    'Pas de connexion Internet. Vérifiez le réseau, puis réessayez.',
  _ => error.message ?? 'La connexion a échoué (${error.code}).',
};

final emailValide = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

String? validerEmail(String? value) => emailValide.hasMatch(value?.trim() ?? '')
    ? null
    : 'Entrez une adresse e-mail valide.';

/// Décor plein écran, titre sur le tapis, formulaire sur une feuille.
class PageAcces extends StatelessWidget {
  const PageAcces({
    super.key,
    required this.titre,
    required this.texte,
    required this.barriere,
    required this.etape,
    required this.ouvert,
    required this.refus,
    required this.child,
    this.controller,
  });

  final String titre;
  final String texte;
  final bool barriere;
  final int etape;
  final bool ouvert;
  final int refus;
  final Widget child;

  /// Sur petit écran, la page remonte au décor quand la session s'ouvre.
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 980;
    void home() => unawaited(
      Navigator.of(context).pushNamedAndRemoveUntil('/visiteur', (_) => false),
    );
    final header = Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Semantics(
          link: true,
          label: 'YaPlace, retour à l’accueil',
          child: InkWell(
            borderRadius: BorderRadius.circular(TripsRadii.sm),
            onTap: home,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: TripsLogo(size: wide ? 38 : 31),
            ),
          ),
        ),
        if (!wide)
          CutLink(
            label: 'Accueil',
            icon: Icons.arrow_back_rounded,
            onTap: home,
          ),
      ],
    );
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        FadeSlideIn(
          offset: const Offset(-40, 0),
          child: Semantics(
            header: true,
            child: Text(
              insecable(titre),
              style:
                  TripsType.display(
                    wide
                        ? (size.width * .064).clamp(58, 104)
                        : (size.width * .125).clamp(42, 66),
                    height: .92,
                  ).copyWith(
                    shadows: const [
                      Shadow(
                        color: Color(0x2E1C2216),
                        offset: Offset(1.5, 3),
                        blurRadius: 3,
                      ),
                    ],
                  ),
            ),
          ),
        ),
        SizedBox(height: wide ? 18 : 10),
        FadeSlideIn(
          delay: const Duration(milliseconds: 120),
          offset: const Offset(-30, 0),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Text(
              insecable(texte),
              style: TextStyle(
                color: TripsColors.ink,
                fontSize: wide ? 19 : 16.5,
                height: 1.42,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ],
    );
    final form = FadeSlideIn(
      delay: const Duration(milliseconds: 160),
      offset: const Offset(0, 90),
      duration: const Duration(milliseconds: 900),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeInOutCubic,
        // La feuille se soulève pour laisser passer la voiture.
        transform: Matrix4.identity()
          ..translateByDouble(0, ouvert && wide ? -size.height * .16 : 0, 0, 1)
          ..rotateZ(ouvert && wide ? .035 : 0),
        transformAlignment: Alignment.topCenter,
        child: PaperSheet(
          tape: true,
          seed: 7,
          shadows: TripsShadows.lifted,
          padding: EdgeInsets.fromLTRB(
            wide ? 40 : 22,
            wide ? 42 : 34,
            wide ? 40 : 22,
            wide ? 34 : 26,
          ),
          child: child,
        ),
      ),
    );
    if (wide) {
      const formWidth = 480.0;
      final right = math.max(44.0, (size.width - pageMaxWidth) / 2);
      final free = size.width - formWidth - right - 20;
      return Scaffold(
        backgroundColor: TripsColors.sage,
        body: Stack(
          children: [
            Positioned.fill(
              child: SceneAcces(
                barriere: barriere,
                etape: etape,
                ouvert: ouvert,
                refus: refus,
                largeurLibre: free,
                hauteurRoute: (size.height * .15).clamp(84, 150),
                echelle: math.min(free / 820, size.height / 840).clamp(.6, 1.3),
              ),
            ),
            Positioned(
              left: 44,
              top: 30,
              width: free - 60,
              child: SafeArea(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    header,
                    SizedBox(height: size.height * .05),
                    title,
                  ],
                ),
              ),
            ),
            Positioned(
              top: 0,
              bottom: 0,
              right: right,
              width: formWidth,
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: 34),
                  clipBehavior: Clip.none,
                  child: form,
                ),
              ),
            ),
          ],
        ),
      );
    }
    final scene = (size.width * .62).clamp(220.0, 360.0);
    return Scaffold(
      backgroundColor: TripsColors.sage,
      body: CustomPaint(
        painter: PaperPainter(paintMat, signature: 'tapis'),
        child: SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            controller: controller,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 18, 0),
                  child: header,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 18, 22, 0),
                  child: title,
                ),
                ClipRect(
                  child: SizedBox(
                    height: scene,
                    child: SceneAcces(
                      barriere: barriere,
                      etape: etape,
                      ouvert: ouvert,
                      refus: refus,
                      largeurLibre: size.width,
                      hauteurRoute: 38,
                      echelle: (size.width / 720).clamp(.5, .95),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 24, 14, 40),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: form,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// L'œil qui montre ou cache le mot de passe.
class OeilMotDePasse extends StatelessWidget {
  const OeilMotDePasse({
    super.key,
    required this.visible,
    required this.onChanged,
  });

  final bool visible;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: visible ? 'Masquer le mot de passe' : 'Afficher le mot de passe',
    onPressed: () => onChanged(!visible),
    icon: AnimatedSwitcher(
      duration: TripsDurations.fast,
      transitionBuilder: (child, animation) =>
          ScaleTransition(scale: animation, child: child),
      child: Icon(
        visible ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        key: ValueKey(visible),
      ),
    ),
  );
}
