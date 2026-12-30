import 'package:flutter/foundation.dart';

/// Une recherche lancée depuis une autre page, le temps que la page de
/// recherche s'ouvre.
class RechercheEnAttente {
  const RechercheEnAttente({
    this.depart = '',
    this.arrivee = '',
    this.date,
    this.places = 1,
  });

  /// La recherche écrite dans un lien partagé (`?depart=…&arrivee=…&date=…`),
  /// et le trajet qu'il nomme. Un lien ne sert qu'une fois.
  static ({RechercheEnAttente recherche, String? trajetId})? duLien(
    String route,
  ) {
    if (_lienLu) return null;
    _lienLu = true;
    final Map<String, String> query;
    try {
      query = Uri.parse(route).queryParameters;
    } on FormatException {
      return null;
    }
    String city(String key) {
      final text = (query[key] ?? '').trim();
      return text.length > 60 ? '' : text;
    }

    final date = DateTime.tryParse(query['date'] ?? '');
    final now = DateTime.now();
    final trip = query['trajet'] ?? '';
    final asked = RechercheEnAttente(
      depart: city('depart'),
      arrivee: city('arrivee'),
      // Un vieux lien montre les prochains départs, pas un jour passé.
      date:
          date == null || date.isBefore(DateTime(now.year, now.month, now.day))
          ? null
          : date,
    );
    if (asked.resume.isEmpty && trip.isEmpty) return null;
    return (recherche: asked, trajetId: trip.isEmpty ? null : trip);
  }

  static bool _lienLu = false;

  @visibleForTesting
  static void oublierLien() => _lienLu = false;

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
