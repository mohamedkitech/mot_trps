import 'package:flutter/foundation.dart';

/// La recherche faite par un visiteur. Les trajets ne sont visibles qu'une
/// fois connecté : on la garde le temps qu'il ouvre sa session.
class RechercheEnAttente {
  const RechercheEnAttente({
    this.depart = '',
    this.arrivee = '',
    this.date,
    this.places = 1,
  });

  final String depart;
  final String arrivee;
  final DateTime? date;
  final int places;

  static final _enAttente = ValueNotifier<RechercheEnAttente?>(null);

  /// Prévient la page de recherche, si elle est déjà ouverte, qu'une nouvelle
  /// demande l'attend.
  static Listenable get signal => _enAttente;

  static RechercheEnAttente? get enAttente => _enAttente.value;

  static void garder(RechercheEnAttente recherche) =>
      _enAttente.value = recherche;

  /// Rend la recherche et l'oublie : elle ne sert qu'une fois.
  static RechercheEnAttente? prendre() {
    final recherche = _enAttente.value;
    _enAttente.value = null;
    return recherche;
  }

  /// « Abidjan → Bouaké », ou la seule ville connue.
  String get resume => [
    if (depart.isNotEmpty) depart,
    if (arrivee.isNotEmpty) arrivee,
  ].join(' → ');
}
