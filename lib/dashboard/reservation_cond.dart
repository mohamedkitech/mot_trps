import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/espace_membre.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/dashboard/app_drawer.dart';
import 'package:trips/dashboard/voyages/commun.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/papier/scenes.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/billets.dart';
import 'package:trips/widgets/ecrire.dart';
import 'package:trips/widgets/embarquement.dart';
import 'package:trips/widgets/membre.dart';
import 'package:trips/widgets/navigation.dart';
import 'package:trips/widgets/voyageurs.dart';

/// Les réservations reçues par le conducteur, trajet par trajet. Celui qui
/// vient de recevoir une réservation passe en premier.
class ReservationCond extends StatefulWidget {
  const ReservationCond({super.key});

  @override
  State<ReservationCond> createState() => _ReservationCondState();
}

class _ReservationCondState extends State<ReservationCond> {
  static const _filters = [
    ('Toutes', null),
    ('Confirmées', EtatResa.confirmee),
    ('Terminées', EtatResa.terminee),
    ('Annulées', EtatResa.annulee),
  ];

  EtatResa? _filter;

  @override
  Widget build(BuildContext context) => SuiviEspace(
    builder: (context, espace) {
      final wait = lectureEnCours(espace, const [
        Flux.demandes,
        Flux.trajets,
      ], 'Les réservations');
      final all = [
        for (final resa in espace.demandes)
          resaAJour(resa, espace.trajetDe(resa.trajetId)),
      ];
      // `demandes` va de la plus récente à la plus ancienne : le premier
      // passage d'un trajet donne sa place dans la liste.
      final groups = <String, List<Resa>>{};
      for (final resa in all) {
        if (_filter != null && resa.etat != _filter) continue;
        (groups[resa.trajetId] ??= []).add(resa);
      }
      return PagePapier(
        route: reservationCondRoute,
        nom: 'Réservations reçues',
        entete: EnTetePage(
          titre: 'Réservations reçues',
          decor: Decor.trajets,
          texte: 'Qui voyage avec vous, et sur quel trajet.',
          action: PaperButton(
            label: 'Voir mes trajets',
            tone: PaperTone.paper,
            onPressed: () => allerA(context, trajetsRoute),
          ),
        ),
        children: [
          if (wait != null)
            wait
          else if (all.isEmpty)
            EtatVide(
              titre: 'Aucune réservation reçue',
              texte:
                  'Dès qu’un passager réserve une place sur un de vos trajets, '
                  'vous le retrouvez ici.',
              action: PaperButton(
                label: 'Publier un trajet',
                onPressed: () => allerA(context, annonceRoute),
              ),
            )
          else ...[
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final (label, value) in _filters)
                  if (value == null || all.any((resa) => resa.etat == value))
                    PaperChoice(
                      label: label,
                      compte: value == null
                          ? all.length
                          : all.where((resa) => resa.etat == value).length,
                      selected: _filter == value,
                      onTap: () => setState(() => _filter = value),
                    ),
              ],
            ),
            ListeVoyages<MapEntry<String, List<Resa>>>(
              key: ValueKey(_filter),
              elements: groups.entries.toList(),
              parPage: 6,
              bloc: (shown) => Pile(
                espace: 26,
                children: [
                  for (final MapEntry(:key, :value) in shown)
                    _Groupe(
                      key: ValueKey(key),
                      trip: espace.trajetDe(key),
                      resas: value,
                    ),
                ],
              ),
            ),
          ],
        ],
      );
    },
  );
}

/// Un trajet et ceux qui l'ont réservé.
class _Groupe extends StatelessWidget {
  const _Groupe({super.key, required this.trip, required this.resas});

  /// Absent si l'annonce n'existe plus.
  final Trajet? trip;
  final List<Resa> resas;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 620;
      final trip = this.trip;
      final first = resas.first;
      final title = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${first.villeDepart} – ${first.villeArrivee}',
            style: TripsType.display(compact ? 25 : 30, height: 1.05),
          ),
          const SizedBox(height: 6),
          Text(
            majuscule(first.quand),
            style: const TextStyle(color: TripsColors.inkSoft, fontSize: 16),
          ),
        ],
      );
      final load = trip == null
          ? null
          : Column(
              crossAxisAlignment: compact
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.end,
              children: [
                PaperTag(
                  trip.etat.label,
                  tone: FeuilleDeRoute.toneDe(trip.etat),
                  hole: false,
                ),
                const SizedBox(height: 10),
                Sieges(prises: trip.placesPrises, total: trip.placesTotal),
              ],
            );
      return PaperSheet(
        seed: first.trajetId.hashCode % 23,
        padding: EdgeInsets.all(compact ? 18 : 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (compact) ...[
              title,
              if (load != null) ...[const SizedBox(height: 16), load],
            ] else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: title),
                  ?load,
                ],
              ),
            for (final resa in resas) ...[
              CutDivider(height: compact ? 34 : 38),
              _Ligne(resa, compact: compact),
            ],
          ],
        ),
      );
    },
  );
}

class _Ligne extends StatelessWidget {
  const _Ligne(this.resa, {required this.compact});

  final Resa resa;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final date = resa.faiteLe;
    final who = LigneMembre(
      id: resa.passagerId,
      role: 'Passager',
      secours: resa.passagerEmail,
      detail: date == null ? null : 'A réservé le ${dateCourte(date)}',
    );
    final what = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          pluriel(resa.places, 'place'),
          style: const TextStyle(color: TripsColors.inkSoft, fontSize: 15),
        ),
        Text(
          resa.total > 0 ? montant(resa.total) : 'Montant non précisé',
          style: TripsType.display(19, height: 1.25),
        ),
      ],
    );
    final Widget state = resa.aBord && resa.active
        ? EtiquetteABord(resa)
        : PaperTag(
            resa.etat.label,
            hole: false,
            tone: switch (resa.etat) {
              EtatResa.confirmee => TagTone.sage,
              EtatResa.terminee => TagTone.paper,
              _ => TagTone.tomato,
            },
          );
    final write = resa.annulee
        ? null
        : PaperButton(
            label: 'Écrire',
            icon: Icons.chat_bubble_outline_rounded,
            tone: PaperTone.paper,
            onPressed: () => unawaited(ecrire(context, resa)),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (compact) ...[
          who,
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: what),
              state,
            ],
          ),
          if (write != null) ...[
            const SizedBox(height: 14),
            Align(alignment: Alignment.centerLeft, child: write),
          ],
        ] else
          Row(
            children: [
              Expanded(flex: 5, child: who),
              Expanded(flex: 3, child: what),
              SizedBox(
                width: 120,
                child: Align(alignment: Alignment.centerLeft, child: state),
              ),
              SizedBox(
                width: 130,
                child: Align(alignment: Alignment.centerRight, child: write),
              ),
            ],
          ),
        if (!resa.annulee && resa.voyageurs.isNotEmpty) ...[
          const SizedBox(height: 14),
          ListeVoyageurs(resa),
        ],
        if (resa.active &&
            resa.embarquementOuvert &&
            resa.nombreABord < resa.places) ...[
          const SizedBox(height: 14),
          Align(alignment: Alignment.centerLeft, child: BoutonEmbarquer(resa)),
        ],
        if (resa.annulee) ...[
          const SizedBox(height: 12),
          Text(
            resa.motifAnnulation.isEmpty
                ? resa.annulePar
                : '${resa.annulePar} : ${resa.motifAnnulation}',
            style: const TextStyle(
              color: TripsColors.tomatoDark,
              fontSize: 15,
              height: 1.45,
            ),
          ),
        ],
      ],
    );
  }
}
