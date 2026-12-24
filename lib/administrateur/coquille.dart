import 'package:material_ui/material_ui.dart';
import 'package:trips/administrateur/admin_widgets.dart';
import 'package:trips/controller/admin_service.dart';
import 'package:trips/controller/espace_admin.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/dashboard/app_drawer.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/page.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/papier/scenes.dart';
import 'package:trips/theme/trips_theme.dart';

const _tabs = [
  (OngletAdmin.bureau, 'Bureau', Icons.space_dashboard_outlined),
  (OngletAdmin.dossiers, 'Vérifications', Icons.badge_outlined),
  (OngletAdmin.comptes, 'Comptes', Icons.people_alt_outlined),
  (OngletAdmin.trajets, 'Trajets', Icons.route_outlined),
  (
    OngletAdmin.reservations,
    'Réservations',
    Icons.confirmation_number_outlined,
  ),
  (OngletAdmin.reclamations, 'Réclamations', Icons.forum_outlined),
  (OngletAdmin.problemes, 'Problèmes', Icons.report_problem_outlined),
  (OngletAdmin.remboursements, 'Remboursements', Icons.undo_rounded),
  (OngletAdmin.voitures, 'Voitures', Icons.directions_car_outlined),
  (OngletAdmin.avis, 'Avis', Icons.star_outline_rounded),
  (OngletAdmin.villes, 'Villes', Icons.location_city_outlined),
  (OngletAdmin.plafonds, 'Prix maximum', Icons.price_check_rounded),
];

const _sidebarWidth = 252.0;

/// Le cadre de l'administration : le volet de navigation, et la page ouverte.
/// L'accès est réservé aux comptes administrateur.
class CoquilleAdmin extends StatefulWidget {
  const CoquilleAdmin({super.key, required this.pages});

  final Map<OngletAdmin, Widget> pages;

  @override
  State<CoquilleAdmin> createState() => _CoquilleAdminState();
}

class _CoquilleAdminState extends State<CoquilleAdmin> {
  @override
  void dispose() {
    // La prochaine visite commence par le bureau.
    ongletAdmin.value = OngletAdmin.bureau;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: TripsSession.instance,
    builder: (context, _) {
      final session = TripsSession.instance;
      if (!session.restauree || (session.signedIn && !session.loaded)) {
        return const PageFermee.attente();
      }
      if (!session.signedIn) return const PageFermee();
      if (!session.isAdmin) {
        return PageFermee(
          titre: 'Ce bureau est réservé à l’équipe',
          texte:
              'Votre compte n’a pas accès à l’administration. Vos trajets et '
              'vos messages sont dans votre espace.',
          bouton: 'Aller dans mon espace',
          onTap: () =>
              Navigator.of(context)
                  .pushNamedAndRemoveUntil(dashboardRoute, (_) => false),
        );
      }
      final wide = MediaQuery.sizeOf(context).width >= 1100;
      return ValueListenableBuilder(
        valueListenable: ongletAdmin,
        builder: (context, tab, _) => Scaffold(
          backgroundColor: TripsColors.sage,
          drawer: wide
              ? null
              : const Drawer(
                  width: _sidebarWidth + 46,
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  shape: RoundedRectangleBorder(),
                  child: _Volet(tiroir: true),
                ),
          body: wide
              ? Stack(
                  children: [
                    Positioned.fill(
                      left: _sidebarWidth - 12,
                      child: _page(context, tab),
                    ),
                    const Positioned(
                      left: 0,
                      top: 0,
                      bottom: 0,
                      width: _sidebarWidth + 14,
                      child: _Volet(),
                    ),
                  ],
                )
              : Column(
                  children: [
                    _Barre(tab: tab),
                    Expanded(child: _page(context, tab)),
                  ],
                ),
        ),
      );
    },
  );

  Widget _page(BuildContext context, OngletAdmin tab) => AnimatedSwitcher(
    duration: reduceMotion(context)
        ? Duration.zero
        : const Duration(milliseconds: 420),
    switchInCurve: Curves.easeOutCubic,
    switchOutCurve: Curves.easeInCubic,
    transitionBuilder: (child, animation) => SlideTransition(
      position: Tween(
        begin: const Offset(0, .05),
        end: Offset.zero,
      ).animate(animation),
      child: FadeTransition(opacity: animation, child: child),
    ),
    layoutBuilder: (current, previous) =>
        Stack(fit: StackFit.expand, children: [...previous, ?current]),
    child: KeyedSubtree(key: ValueKey(tab), child: widget.pages[tab]!),
  );
}

/// La barre du haut, sur téléphone et tablette.
class _Barre extends StatelessWidget {
  const _Barre({required this.tab});

  final OngletAdmin tab;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Material(
      type: MaterialType.transparency,
      child: HeaderStrip(
        height: 62 + top,
        child: Padding(
          padding: EdgeInsets.only(top: top, left: 8, right: 12),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Ouvrir le menu',
                onPressed: () => Scaffold.of(context).openDrawer(),
                icon: const Icon(Icons.menu_rounded, size: 26),
              ),
              const TripsLogo(size: 26),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  _tabs.firstWhere((item) => item.$1 == tab).$2,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: TripsColors.muted,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              UserChip(
                compact: MediaQuery.sizeOf(context).width < 600,
                role: 'Administration',
                currentRoute: adminRoute,
                panelTop: 72 + top,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Le volet de papier sombre, à droite déchiré. L'onglet ouvert en dépasse.
class _Volet extends StatelessWidget {
  const _Volet({this.tiroir = false});

  final bool tiroir;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: PaperPainter((canvas, size) {
      final edge = [
        for (final point in tornEdge(
          width: size.height,
          y: 0,
          seed: 17,
          amplitude: 4,
        ))
          Offset(size.width - 22 - point.dy, point.dx),
      ];
      Path sheet(double shift) => Path()
        ..addPolygon([
          const Offset(-12, -12),
          for (final (i, point) in edge.indexed)
            point.translate(shift == 0 ? 0 : shift + (i % 3) * 1.2, 0),
          Offset(-12, size.height + 12),
        ], true);
      // Une fibre claire apparaît le long de la déchirure.
      paintPaper(
        canvas,
        sheet(3),
        TripsColors.sageMid,
        shadows: TripsShadows.lifted,
      );
      paintPaper(canvas, sheet(0), TripsColors.forest, lift: 0);
    }, signature: 'volet'),
    child: Material(
      type: MaterialType.transparency,
      child: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([
            ongletAdmin,
            EspaceAdmin.instance,
            TripsSession.instance,
          ]),
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(28, 26, 28, 30),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TripsLogo(size: 36, color: TripsColors.paper),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.zero,
                  clipBehavior: Clip.none,
                  children: [
                    for (final (tab, label, icon) in _tabs)
                      _Onglet(
                        label: label,
                        icon: icon,
                        count: _pending(tab),
                        selected: ongletAdmin.value == tab,
                        onTap: () {
                          if (tiroir) Navigator.pop(context);
                          ongletAdmin.value = tab;
                        },
                      ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(24, 0, 44, 0),
                child: CutDivider(
                  color: TripsColors.sageMist,
                  scissors: false,
                  height: 20,
                ),
              ),
              const _Admin(),
            ],
          ),
        ),
      ),
    ),
  );

  static int _pending(OngletAdmin tab) => switch (tab) {
    OngletAdmin.dossiers => EspaceAdmin.instance.dossiersEnAttente.length,
    OngletAdmin.reclamations => EspaceAdmin.instance.ouvertes(
      TypeDemande.reclamation,
    ),
    OngletAdmin.problemes => EspaceAdmin.instance.ouvertes(
      TypeDemande.probleme,
    ),
    OngletAdmin.remboursements => EspaceAdmin.instance.ouvertes(
      TypeDemande.remboursement,
    ),
    OngletAdmin.voitures => EspaceAdmin.instance.voituresAVerifier.length,
    // Sans barème, aucun trajet ne peut être publié ; une ville sans distance
    // bloque les trajets qui la touchent.
    OngletAdmin.plafonds => switch (EspaceAdmin.instance.bareme) {
      null => EspaceAdmin.instance.charge(FluxAdmin.parametres) ? 1 : 0,
      final bareme =>
        EspaceAdmin.instance.villes
            .where((city) => !bareme.connait(city.nom))
            .length,
    },
    _ => 0,
  };
}

class _Onglet extends StatefulWidget {
  const _Onglet({
    required this.label,
    required this.icon,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_Onglet> createState() => _OngletState();
}

class _OngletState extends State<_Onglet> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final ink = selected ? TripsColors.ink : TripsColors.paper;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: widget.onTap,
        onHover: (value) => setState(() => _hovered = value),
        hoverColor: Colors.transparent,
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        child: TweenAnimationBuilder(
          tween: Tween<double>(
            end: selected
                ? 1
                : _hovered
                ? .16
                : 0,
          ),
          duration: reduceMotion(context)
              ? Duration.zero
              : const Duration(milliseconds: 380),
          curve: Curves.easeOutBack,
          builder: (context, t, child) => CustomPaint(
            painter: PaperPainter((canvas, size) {
              if (!selected) return;
              // La languette glisse hors du volet, vers la page.
              paintPaper(
                canvas,
                cutPaperPath(
                  Rect.fromLTRB(
                    14,
                    4,
                    size.width - 60 + 56 * t.clamp(0.0, 1.06),
                    size.height - 4,
                  ),
                  borderRadius: const BorderRadius.horizontal(
                    right: Radius.circular(7),
                  ),
                  seed: widget.label.length,
                ),
                TripsColors.card,
                lift: 5,
              );
            }, signature: (selected, t)),
            child: Padding(
              padding: EdgeInsets.only(
                left: 28 + 7 * t.clamp(0.0, 1.0),
                right: 30,
                top: 15,
                bottom: 15,
              ),
              child: child,
            ),
          ),
          child: Row(
            children: [
              Icon(widget.icon, size: 21, color: ink),
              const SizedBox(width: 13),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: ink,
                    fontSize: 16,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ),
              if (widget.count > 0) PaperCount(widget.count),
            ],
          ),
        ),
      ),
    );
  }
}

/// Le nom de la personne qui administre, et la sortie.
class _Admin extends StatelessWidget {
  const _Admin();

  @override
  Widget build(BuildContext context) {
    final session = TripsSession.instance;
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 8, 30, 22),
      child: Row(
        children: [
          PaperAvatar(session.name, size: 42, color: TripsColors.sage),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  session.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: TripsColors.paper,
                    fontSize: 15,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Text(
                  'Administration',
                  style: TextStyle(color: TripsColors.sageMist, fontSize: 13),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Se déconnecter',
            onPressed: () => seDeconnecter(context),
            icon: const Icon(
              Icons.logout_rounded,
              size: 20,
              color: TripsColors.paper,
            ),
          ),
        ],
      ),
    );
  }
}
