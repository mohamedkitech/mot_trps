import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/message_notifier.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/page.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/navigation.dart';
import 'package:trips/widgets/notifications_messages.dart';
import 'package:trips/widgets/trips_motion.dart';

const dashboardRoute = '/dashboard';
const annonceRoute = '/annonce';
const rechercherRoute = '/rechercher';
const reservationRoute = '/reservation';
const trajetsRoute = '/trajets';
const profilRoute = '/profil';
const reservationCondRoute = '/reservation_cond';
const messagesRoute = '/messages';

/// Espaces de l'équipe.
const adminRoute = '/admin';
const supportRoute = '/support';

const _items = [
  (dashboardRoute, 'Accueil', Icons.cottage_outlined),
  (rechercherRoute, 'Chercher', Icons.search_rounded),
  (annonceRoute, 'Publier', Icons.add_road_rounded),
  (reservationRoute, 'Réservations', Icons.confirmation_number_outlined),
  (trajetsRoute, 'Mes trajets', Icons.route_outlined),
  (messagesRoute, 'Messages', Icons.chat_bubble_outline_rounded),
  (profilRoute, 'Profil', Icons.badge_outlined),
];

const _mobileBreakpoint = 1024.0;

bool _isCompact(BuildContext context) =>
    MediaQuery.sizeOf(context).width < _mobileBreakpoint;

/// En-tête de l'espace connecté : une bande de papier, le nom de
/// l'utilisateur, ses messages. [titre] nomme la page sur petit écran.
PreferredSizeWidget buildTripsAppBar(
  BuildContext context, {
  required String currentRoute,
  required String titre,
}) => _TripsAppBar(
  currentRoute: currentRoute,
  title: titre.trim(),
  compact: _isCompact(context),
);

class _TripsAppBar extends StatelessWidget implements PreferredSizeWidget {
  const _TripsAppBar({
    required this.currentRoute,
    required this.title,
    required this.compact,
  });

  final String currentRoute;
  final String title;
  final bool compact;

  double get _height => compact ? 62 : 76;

  @override
  Size get preferredSize => Size.fromHeight(_height);

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final top = MediaQuery.paddingOf(context).top;
    return Material(
      type: MaterialType.transparency,
      child: HeaderStrip(
        height: _height + top,
        child: Padding(
          padding: EdgeInsets.only(
            top: top,
            left: compact ? 8 : 28,
            right: compact ? 12 : 34,
          ),
          child: Row(
            children: [
              if (compact)
                IconButton(
                  tooltip: 'Ouvrir le menu',
                  onPressed: () => Scaffold.of(context).openDrawer(),
                  icon: const Icon(Icons.menu_rounded, size: 26),
                ),
              _LogoLink(currentRoute: currentRoute, compact: compact),
              if (compact)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: TripsColors.muted,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                )
              else
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final (route, label, icon) in _items.take(5))
                        _NavMark(
                          label: label,
                          icon: width < 1180 ? null : icon,
                          selected: currentRoute == route,
                          onTap: () =>
                              _navigateTo(context, route, currentRoute),
                        ),
                    ],
                  ),
                ),
              MessageBell(
                size: compact ? 40 : 44,
                panelTop: _height + top + 10,
              ),
              SizedBox(width: compact ? 12 : 16),
              UserChip(
                compact: width < 720,
                currentRoute: currentRoute,
                panelTop: _height + top + 10,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LogoLink extends StatelessWidget {
  const _LogoLink({required this.currentRoute, required this.compact});

  final String currentRoute;
  final bool compact;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Accueil',
    child: InkWell(
      borderRadius: BorderRadius.circular(TripsRadii.sm),
      onTap: () => _navigateTo(context, dashboardRoute, currentRoute),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: TripsLogo(size: compact ? 27 : 33),
      ),
    ),
  );
}

/// Un lien de l'en-tête. La page ouverte est marquée par un signet de papier
/// qui dépasse de la bande.
class _NavMark extends StatefulWidget {
  const _NavMark({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_NavMark> createState() => _NavMarkState();
}

class _NavMarkState extends State<_NavMark> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final down = widget.selected ? 1.0 : (_hovered ? .62 : 0.0);
    return Semantics(
      link: true,
      selected: widget.selected,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (value) => setState(() => _hovered = value),
        onShowFocusHighlight: (value) => setState(() => _hovered = value),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: down),
            duration: const Duration(milliseconds: 380),
            curve: Curves.easeOutBack,
            builder: (context, t, child) => CustomPaint(
              painter: PaperPainter((canvas, size) {
                if (t < .02) return;
                // Le signet glisse du haut de l'écran.
                final end = (size.height + 11) * t;
                final path = cutPolygon([
                  Offset(3, -16),
                  Offset(size.width - 3, -16),
                  Offset(size.width - 4, end),
                  Offset(size.width / 2, end - 8),
                  Offset(4, end),
                ], wobble: .8);
                paintPaper(
                  canvas,
                  path,
                  widget.selected ? TripsColors.sage : TripsColors.sageMist,
                  shadows: TripsShadows.soft,
                );
              }, signature: (t, widget.selected)),
              child: child,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 15),
              child: Center(
                widthFactor: 1,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.icon != null) ...[
                      Icon(widget.icon, size: 19, color: TripsColors.ink),
                      const SizedBox(width: 7),
                    ],
                    Text(
                      widget.label,
                      style: TextStyle(
                        color: TripsColors.ink,
                        fontSize: 15,
                        fontWeight: widget.selected
                            ? FontWeight.w800
                            : FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Utilisateur
// -----------------------------------------------------------------------------

/// Le nom de la personne connectée. Ouvre son menu.
class UserChip extends StatelessWidget {
  const UserChip({
    super.key,
    this.compact = false,
    this.currentRoute = '',
    this.panelTop = 84,
    this.role,
  });

  /// Seulement les initiales.
  final bool compact;
  final String currentRoute;
  final double panelTop;

  /// Précision sous le nom, par exemple « Administration ».
  final String? role;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: TripsSession.instance,
    builder: (context, _) {
      final session = TripsSession.instance;
      final name = session.name;
      return Semantics(
        button: true,
        label: 'Compte de $name',
        excludeSemantics: true,
        child: Tooltip(
          message: name.isEmpty ? 'Mon compte' : name,
          child: InkWell(
            borderRadius: BorderRadius.circular(TripsRadii.md),
            onTap: () => showPaperPanel<void>(
              context,
              label: 'le menu du compte',
              top: panelTop,
              width: 330,
              builder: (_) => _UserPanel(currentRoute: currentRoute),
            ),
            child: Padding(
              padding: const EdgeInsets.all(5),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PaperAvatar(name, size: 40, verified: session.isVerified),
                  if (!compact) ...[
                    const SizedBox(width: 12),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 160),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name.isEmpty ? '…' : name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: TripsColors.ink,
                              fontSize: 15,
                              height: 1.2,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (role != null)
                            Text(
                              role!,
                              style: const TextStyle(
                                color: TripsColors.muted,
                                fontSize: 13,
                                height: 1.25,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 3),
                    const Icon(Icons.expand_more_rounded, size: 20),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _UserPanel extends StatelessWidget {
  const _UserPanel({required this.currentRoute});

  final String currentRoute;

  @override
  Widget build(BuildContext context) {
    final session = TripsSession.instance;
    return PaperSheet(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
      shadows: TripsShadows.lifted,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Identity(session: session),
          const CutDivider(height: 30),
          if (!session.isAdmin) ...[
            PanelLink(
              icon: Icons.badge_outlined,
              label: 'Mon profil',
              onTap: () => _leaveTo(context, profilRoute),
            ),
            PanelLink(
              icon: Icons.route_outlined,
              label: 'Mes trajets',
              onTap: () => _leaveTo(context, trajetsRoute),
            ),
            PanelLink(
              icon: Icons.confirmation_number_outlined,
              label: 'Mes réservations',
              onTap: () => _leaveTo(context, reservationRoute),
            ),
          ],
          PanelLink(
            icon: Icons.logout_rounded,
            label: 'Se déconnecter',
            onTap: () => seDeconnecter(context),
          ),
        ],
      ),
    );
  }

  void _leaveTo(BuildContext context, String route) {
    // Le panneau se ferme : sa page n'existera plus au moment de partir.
    final navigator = Navigator.of(context)..pop();
    if (route != currentRoute) allerA(navigator.context, route);
  }
}

class _Identity extends StatelessWidget {
  const _Identity({required this.session});

  final TripsSession session;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      PaperAvatar(session.name, size: 54, verified: session.isVerified),
      const SizedBox(width: 15),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              session.name.isEmpty ? '…' : session.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TripsType.display(21, height: 1.05),
            ),
            const SizedBox(height: 4),
            Text(
              session.email,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: TripsColors.muted, fontSize: 13.5),
            ),
          ],
        ),
      ),
    ],
  );
}

/// Une ligne de menu dans un panneau.
class PanelLink extends StatelessWidget {
  const PanelLink({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(TripsRadii.sm),
      hoverColor: TripsColors.greenTint,
      child: Ink(
        decoration: selected
            ? const PaperBox(
                color: TripsColors.sage,
                borderRadius: BorderRadius.all(Radius.circular(4)),
                boxShadow: TripsShadows.soft,
              )
            : null,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
        child: Row(
          children: [
            Icon(icon, size: 21, color: TripsColors.ink),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: TripsColors.ink,
                  fontSize: 15.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    ),
  );
}

/// Ferme la session et revient à l'accueil public.
Future<void> seDeconnecter(BuildContext context) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  try {
    await TripsSession.instance.signOut();
    unawaited(navigator.pushNamedAndRemoveUntil('/visiteur', (_) => false));
  } catch (error) {
    final context = navigator.context;
    if (context.mounted) {
      annoncer(context, 'Déconnexion impossible : $error', erreur: true);
    }
  }
}

// -----------------------------------------------------------------------------
// Menu latéral
// -----------------------------------------------------------------------------

Widget? buildTripsDrawer(BuildContext context, {required String currentRoute}) {
  if (!_isCompact(context)) return null;
  final width = MediaQuery.sizeOf(context).width;
  return Drawer(
    width: width < 380 ? width * .9 : 344,
    backgroundColor: Colors.transparent,
    elevation: 0,
    shape: const RoundedRectangleBorder(),
    child: CustomPaint(
      painter: PaperPainter((canvas, size) {
        // Bord droit déchiré.
        final edge = [
          for (final point in tornEdge(
            width: size.height,
            y: 0,
            seed: 12,
            amplitude: 4,
          ))
            Offset(size.width - 9 - point.dy, point.dx),
        ];
        paintPaper(
          canvas,
          Path()..addPolygon([
            const Offset(-10, -10),
            ...edge,
            Offset(-10, size.height + 10),
          ], true),
          TripsColors.card,
          shadows: TripsShadows.lifted,
        );
      }, signature: 'menu'),
      child: SafeArea(
        child: ListenableBuilder(
          listenable: TripsSession.instance,
          builder: (context, _) => ListView(
            padding: const EdgeInsets.fromLTRB(18, 14, 26, 20),
            children: [
              Row(
                children: [
                  const TripsLogo(size: 32),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Fermer le menu',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _Identity(session: TripsSession.instance),
              const CutDivider(height: 34),
              for (var i = 0; i < _items.length; i++)
                FadeSlideIn(
                  delay: FadeSlideIn.stagger(i, stepMs: 40, baseMs: 60),
                  offset: const Offset(-22, 0),
                  duration: const Duration(milliseconds: 480),
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: PanelLink(
                      icon: _items[i].$3,
                      label: _items[i].$2,
                      selected: currentRoute == _items[i].$1,
                      trailing: _items[i].$1 == messagesRoute
                          ? const _UnreadCount()
                          : null,
                      onTap: () => _navigateTo(
                        context,
                        _items[i].$1,
                        currentRoute,
                        closeDrawer: true,
                      ),
                    ),
                  ),
                ),
              const CutDivider(height: 34),
              PanelLink(
                icon: Icons.help_outline_rounded,
                label: 'Aide et contact',
                onTap: () => _navigateTo(
                  context,
                  '/contact',
                  currentRoute,
                  closeDrawer: true,
                ),
              ),
              PanelLink(
                icon: Icons.logout_rounded,
                label: 'Se déconnecter',
                onTap: () => seDeconnecter(context),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 120,
                child: CustomPaint(
                  painter: PaperPainter((canvas, size) {
                    canvas
                      ..translate(size.width * .46, size.height - 10)
                      ..scale(.66);
                    paintCutLine(
                      canvas,
                      const [Offset(-220, 8), Offset(260, 8)],
                      dash: 14,
                      gap: 10,
                      opacity: .4,
                    );
                    paintCar(canvas);
                  }, signature: 'voiture'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _UnreadCount extends StatelessWidget {
  const _UnreadCount();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: MessageNotifier.instance,
    builder: (context, _) {
      final unread = MessageNotifier.instance.unread;
      return unread > 0 ? PaperCount(unread) : const SizedBox.shrink();
    },
  );
}

void _navigateTo(
  BuildContext context,
  String route,
  String currentRoute, {
  bool closeDrawer = false,
}) {
  final navigator = Navigator.of(context);
  if (closeDrawer && navigator.canPop()) navigator.pop();
  if (route != currentRoute) allerA(navigator.context, route);
}
