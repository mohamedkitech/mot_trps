import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/dashboard/app_drawer.dart';
import 'package:trips/papier/page.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/navigation.dart';
import 'package:trips/widgets/notifications_messages.dart';

const _pages = [
  ('/visiteur', 'Accueil'),
  (rechercherRoute, 'Chercher'),
  (annonceRoute, 'Publier'),
  ('/propos', 'À propos'),
  ('/contact', 'Contact'),
];

/// En-tête des pages publiques. Une personne déjà connectée y retrouve son
/// nom, ses messages et le chemin de son espace.
class EnteteVisiteur extends StatelessWidget implements PreferredSizeWidget {
  const EnteteVisiteur({
    super.key,
    required this.currentRoute,
    this.compact = false,
    this.links = const [],
  });

  final String currentRoute;

  /// À calculer par la page : la hauteur en dépend.
  final bool compact;

  /// Raccourcis vers les sections de la page ouverte.
  final List<(String, VoidCallback)> links;

  static bool isCompact(BuildContext context) =>
      MediaQuery.sizeOf(context).width < 960;

  /// Sur une petite fenêtre d'ordinateur, « Chercher » et « Publier » ne
  /// tiennent pas à côté des autres liens : ils restent dans la page.
  static bool _montre(BuildContext context, String route) =>
      (route != rechercherRoute && route != annonceRoute) ||
      MediaQuery.sizeOf(context).width >= 1280;

  static double heightOf(BuildContext context) =>
      (isCompact(context) ? 60.0 : 74.0) + MediaQuery.paddingOf(context).top;

  @override
  Size get preferredSize => Size.fromHeight(compact ? 60 : 74);

  void _go(BuildContext context, String route) {
    if (route == currentRoute) return;
    allerA(context, route);
  }

  @override
  Widget build(BuildContext context) {
    final compact = isCompact(context);
    final height = heightOf(context);
    final top = MediaQuery.paddingOf(context).top;
    return Material(
      type: MaterialType.transparency,
      child: HeaderStrip(
        height: height,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            compact ? 14 : 32,
            top,
            compact ? 8 : 34,
            0,
          ),
          child: ListenableBuilder(
            listenable: TripsSession.instance,
            builder: (context, _) {
              final signedIn = TripsSession.instance.signedIn;
              return Row(
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(TripsRadii.sm),
                    onTap: () => _go(context, '/visiteur'),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: TripsLogo(size: compact ? 28 : 34),
                    ),
                  ),
                  if (!compact) ...[
                    const SizedBox(width: 42),
                    for (final (label, onTap) in links)
                      Padding(
                        padding: const EdgeInsets.only(right: 26),
                        child: CutLink(label: label, onTap: onTap),
                      ),
                    for (final (route, label) in _pages)
                      if (route != currentRoute && _montre(context, route))
                        Padding(
                          padding: const EdgeInsets.only(right: 26),
                          child: CutLink(
                            label: label,
                            onTap: () => _go(context, route),
                          ),
                        ),
                  ],
                  const Spacer(),
                  if (signedIn) ...[
                    if (!compact)
                      CutLink(
                        label: 'Mon espace',
                        weight: FontWeight.w800,
                        onTap: () => _go(context, dashboardRoute),
                      ),
                    const SizedBox(width: 16),
                    MessageBell(size: compact ? 38 : 44, panelTop: height + 10),
                    const SizedBox(width: 12),
                    UserChip(compact: compact, panelTop: height + 10),
                  ] else if (!compact && TripsSession.instance.restauree) ...[
                    // Un membre ne voit pas ces boutons clignoter avant que
                    // son compte soit retrouvé.
                    CutLink(
                      label: 'Se connecter',
                      weight: FontWeight.w800,
                      onTap: () => _go(context, '/connexion'),
                    ),
                    const SizedBox(width: 24),
                    PaperButton(
                      label: 'Créer un compte',
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                      onPressed: () => _go(context, '/inscription'),
                    ),
                  ],
                  if (compact)
                    IconButton(
                      tooltip: 'Ouvrir le menu',
                      icon: const Icon(Icons.menu_rounded, size: 27),
                      onPressed: () => showPaperPanel<void>(
                        context,
                        label: 'le menu',
                        top: height + 10,
                        builder: (panel) => _Menu(
                          signedIn: signedIn,
                          currentRoute: currentRoute,
                          links: links,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Menu extends StatelessWidget {
  const _Menu({
    required this.signedIn,
    required this.currentRoute,
    required this.links,
  });

  final bool signedIn;
  final String currentRoute;
  final List<(String, VoidCallback)> links;

  @override
  Widget build(BuildContext context) {
    void leave(VoidCallback then) {
      Navigator.of(context).pop();
      then();
    }

    void go(String route) {
      final navigator = Navigator.of(context)..pop();
      if (route != currentRoute) allerA(navigator.context, route);
    }

    final entries = [
      for (final (label, onTap) in links) (label, () => leave(onTap)),
      for (final (route, label) in _pages)
        if (route != currentRoute) (label, () => go(route)),
    ];
    return PaperSheet(
      shadows: TripsShadows.lifted,
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (label, onTap) in entries)
            InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Text(label, style: TripsType.display(28)),
              ),
            ),
          const CutDivider(height: 28),
          if (signedIn)
            PaperButton(
              label: 'Mon espace',
              expanded: true,
              onPressed: () => go(dashboardRoute),
            )
          else ...[
            PaperButton(
              label: 'Créer un compte',
              expanded: true,
              onPressed: () => go('/inscription'),
            ),
            const SizedBox(height: 12),
            PaperButton(
              label: 'Se connecter',
              tone: PaperTone.sage,
              expanded: true,
              onPressed: () => go('/connexion'),
            ),
          ],
        ],
      ),
    );
  }
}
