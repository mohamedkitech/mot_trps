import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/dashboard/recherche/voiture.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/billets.dart';
import 'package:trips/widgets/membre.dart';
import 'package:trips/widgets/reserver.dart';

/// Tout ce qu'on sait d'un trajet, avant de le réserver.
Future<void> montrerDetailTrajet(
  BuildContext context,
  Trajet trajet, {
  int places = 1,
}) async {
  final reserve = await montrerFeuille<bool>(
    context,
    label: 'le détail du trajet',
    largeur: 600,
    builder: (_) => _Detail(trajet: trajet, places: places),
  );
  if (reserve == true && context.mounted) {
    unawaited(reserverTrajet(context, trajet, places: places));
  }
}

class _Detail extends StatelessWidget {
  const _Detail({required this.trajet, required this.places});

  final Trajet trajet;
  final int places;

  @override
  Widget build(BuildContext context) => SuiviEspace(
    builder: (context, espace) {
      // Les places partent vite : la feuille suit l'annonce en direct.
      final live = espace.offres.where((trip) => trip.id == trajet.id);
      final gone = live.isEmpty && espace.offres.isNotEmpty;
      final trip = live.isEmpty ? trajet : live.first;
      final mine = espace.estLeMien(trip);
      final free = trip.placesLibres;
      final preferences = trip.preferences;
      return CorpsFeuille(
        titre: trip.departLe == null
            ? 'Date à confirmer'
            : '${majuscule(jourRelatif(trip.departLe))} à ${trip.heure}',
        texte: trip.departLe == null
            ? null
            : majuscule(dateLongue(trip.departLe)),
        actions: [
          if (!mine)
            PaperButton(
              label: gone
                  ? 'Ce trajet n’est plus en ligne'
                  : free < places
                  ? 'Plus assez de places'
                  : 'Réserver ce trajet',
              expanded: true,
              large: true,
              onPressed: gone || free < places
                  ? null
                  : () => Navigator.of(context).pop(true),
            ),
        ],
        children: [
          RouteThread(
            from: trip.villeDepart,
            to: trip.villeArrivee,
            fromDetail: trip.lieuDepart,
            toDetail: trip.lieuArrivee,
            size: 27,
          ),
          const SizedBox(height: 22),
          VoitureDessinee(
            couleur: trip.couleur,
            passagers: trip.placesPrises + 1,
            bagages:
                trip.data['references'] is! Map ||
                (trip.data['references'] as Map)['aucun_bagage'] != true,
            hauteur: 136,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(trip.voiture, style: TripsType.display(21, height: 1.15)),
              if (trip.couleur.isNotEmpty)
                Text(
                  majuscule(trip.couleur),
                  style: const TextStyle(
                    color: TripsColors.inkSoft,
                    fontSize: 16,
                  ),
                ),
              if (trip.immatriculation.isNotEmpty)
                Text(
                  trip.immatriculation,
                  style: TripsType.data(15, color: TripsColors.inkSoft),
                ),
            ],
          ),
          const _Pointilles(),
          LigneMembre(
            id: trip.conducteurId,
            role: mine ? 'C’est votre trajet' : 'Conducteur',
            secours: trip.conducteurEmail,
            detail: espace.visiteur ? profilApresConnexion : null,
            taille: 52,
          ),
          const _Pointilles(),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      montant(trip.prix),
                      style: TripsType.display(30, height: 1, width: 86),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      places > 1
                          ? 'par place, ${montant(trip.prix * places)} '
                                'pour $places'
                          : 'par place',
                      style: const TextStyle(
                        color: TripsColors.inkSoft,
                        fontSize: 15,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 190),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Sieges(prises: trip.placesPrises, total: trip.placesTotal),
                    const SizedBox(height: 7),
                    Text(
                      free == 0
                          ? 'Complet'
                          : pluriel(
                              free,
                              'place libre',
                              plusieurs: 'places libres',
                            ),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Donnee(
            label: 'Paiement',
            valeur: trip.paiementEnLigne
                ? 'Sur le site'
                : 'Au conducteur, en espèces, le jour du départ',
            icone: trip.paiementEnLigne
                ? Icons.credit_card_rounded
                : Icons.payments_outlined,
          ),
          if (preferences.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final text in preferences) PaperTag(text, hole: false),
              ],
            ),
          ],
          const SizedBox(height: 6),
        ],
      );
    },
  );
}

class _Pointilles extends StatelessWidget {
  const _Pointilles();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 10),
    child: CutDivider(height: 14),
  );
}
