import 'package:trips/controller/recherche_en_attente.dart';
import 'package:trips/dashboard/annonce/brouillon.dart';

/// Ce que faisait un visiteur quand on lui a demandé de se connecter. Une fois
/// sa session ouverte, il reprend exactement là.
sealed class ApresConnexion {
  const ApresConnexion();

  static ApresConnexion? _enAttente;

  static ApresConnexion? get enAttente => _enAttente;

  static void garder(ApresConnexion? suite) => _enAttente = suite;

  /// Rend ce qui attend et l'oublie : il ne sert qu'une fois.
  static T? prendre<T extends ApresConnexion>() {
    final suite = _enAttente;
    if (suite is! T) return null;
    _enAttente = null;
    return suite;
  }
}

/// Il cherchait un trajet, ou allait en réserver un.
class RechercheInterrompue extends ApresConnexion {
  const RechercheInterrompue(this.recherche, {this.trajetId});

  final RechercheEnAttente recherche;

  /// Le trajet qu'il allait réserver.
  final String? trajetId;
}

/// Il écrivait une annonce.
class AnnonceEnAttente extends ApresConnexion {
  const AnnonceEnAttente(this.brouillon, {required this.etape});

  /// Une copie : l'original disparaît avec la page.
  final Brouillon brouillon;

  /// L'étape ouverte.
  final int etape;
}
