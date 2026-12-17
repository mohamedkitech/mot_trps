import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Se souvient des pages ouvertes. Demander une page déjà ouverte y revient,
/// au lieu d'en empiler une copie : on retrouve sa position, et le navigateur
/// ne garde jamais deux fois la même scène en mémoire.
class PagesOuvertes extends NavigatorObserver {
  final _pages = <Route<dynamic>>[];

  bool contient(String route) =>
      _pages.any((page) => page.settings.name == route);

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _pages.add(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _pages.remove(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _pages.remove(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final at = oldRoute == null ? -1 : _pages.indexOf(oldRoute);
    if (newRoute == null) return;
    if (at < 0) {
      _pages.add(newRoute);
    } else {
      _pages[at] = newRoute;
    }
  }
}

final pagesOuvertes = PagesOuvertes();

/// Va à la page [route] : y revient si elle est déjà ouverte, l'ouvre sinon.
void allerA(BuildContext context, String route) {
  final navigator = Navigator.of(context, rootNavigator: true);
  if (pagesOuvertes.contient(route)) {
    navigator.popUntil((page) => page.settings.name == route || page.isFirst);
  } else {
    unawaited(navigator.pushNamed(route));
  }
}
