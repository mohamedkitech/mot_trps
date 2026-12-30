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
import 'package:trips/widgets/avis.dart';
import 'package:trips/widgets/billets.dart';
import 'package:trips/widgets/ecrire.dart';
import 'package:trips/widgets/embarquement.dart';
import 'package:trips/widgets/membre.dart';
import 'package:trips/widgets/navigation.dart';
import 'package:trips/widgets/partage_whatsapp.dart';
import 'package:trips/widgets/voyageurs.dart';

/// Les voyages du passager : ses billets, et les avis échangés avec ses
/// conducteurs.
class Reservation extends StatefulWidget {
  const Reservation({super.key});

  @override
  State<Reservation> createState() => _ReservationState();
}

class _ReservationState extends State<Reservation> {
  // Les avis avant l'historique : sur un téléphone, les derniers onglets
  // sortent de l'écran.
  static const _tabs = ['À venir', 'Avis', 'Terminées', 'Annulées'];
  static const _avis = 1;

  int _tab = 0;

  @override
  Widget build(BuildContext context) => SuiviEspace(
    builder: (context, espace) {
      final tickets = [
        for (final resa in espace.billets)
          resaAJour(resa, espace.trajetDe(resa.trajetId)),
      ]..sort((a, b) => _date(a).compareTo(_date(b)));
      final active = [
        for (final resa in tickets)
          if (resa.active) resa,
      ];
      final finished = [
        for (final resa in tickets.reversed)
          if (resa.terminee) resa,
      ];
      final cancelled = [
        for (final resa in tickets.reversed)
          if (resa.annulee) resa,
      ];
      final toRate = espace.avisADonner
          .where((avis) => avis.cibleConduisait)
          .length;
      final wait = lectureEnCours(espace, const [Flux.billets], 'Vos billets');
      final counts = [active.length, toRate, finished.length, cancelled.length];
      return PagePapier(
        route: reservationRoute,
        nom: 'Mes réservations',
        entete: EnTetePage(
          titre: 'Mes réservations',
          decor: Decor.reservation,
          texte: _phrase(espace, active),
          action: PaperButton(
            label: 'Chercher un trajet',
            icon: Icons.search_rounded,
            onPressed: () => allerA(context, rechercherRoute),
          ),
        ),
        children: [
          ClasseurVoyages(
            onglets: [
              for (final (i, label) in _tabs.indexed)
                PaperTab(label, count: counts[i] > 0 ? counts[i] : null),
            ],
            choisi: _tab,
            onChange: (tab) => setState(() => _tab = tab),
            children: _tab == _avis
                ? blocsAvis(
                    context,
                    espace,
                    passager: true,
                    autreRoute: trajetsRoute,
                  )
                : wait != null
                ? [wait]
                : switch (_tab) {
                    0 => _upcoming(espace, active),
                    2 => [
                      if (finished.isEmpty)
                        const EtatVide(
                          titre: 'Aucun voyage terminé',
                          texte:
                              'Vos billets se rangent ici à l’arrivée. C’est '
                              'aussi là que vous notez vos conducteurs.',
                        )
                      else
                        _list(espace, finished),
                    ],
                    _ => [
                      if (cancelled.isEmpty)
                        const EtatVide(
                          titre: 'Rien d’annulé',
                          texte:
                              'Si un voyage est annulé, vous trouverez ici '
                              'par qui et pourquoi.',
                        )
                      else
                        _list(espace, cancelled),
                    ],
                  },
          ),
        ],
      );
    },
  );

  static DateTime _date(Resa resa) =>
      resa.departLe ?? resa.faiteLe ?? DateTime(2000);

  String _phrase(EspaceMembre espace, List<Resa> active) {
    for (final resa in active) {
      if (espace.trajetDe(resa.trajetId)?.enRoute ?? false) {
        return 'Vous êtes en route vers ${resa.villeArrivee}. Bon voyage.';
      }
    }
    for (final resa in active) {
      if (!resa.heurePassee) {
        return 'Prochain départ ${resa.quand}, pour ${resa.villeArrivee}.';
      }
    }
    return 'Vos billets, vos conducteurs et vos avis.';
  }

  List<Widget> _upcoming(EspaceMembre espace, List<Resa> active) {
    if (active.isEmpty) {
      return [
        EtatVide(
          titre: 'Aucun voyage prévu',
          texte:
              'Réservez une place : votre billet arrivera ici, avec le lieu '
              'de rendez-vous et de quoi écrire au conducteur.',
          action: PaperButton(
            label: 'Chercher un trajet',
            onPressed: () => allerA(context, rechercherRoute),
          ),
        ),
      ];
    }
    final late = DateTime.now().subtract(const Duration(hours: 6));
    final rolling = <Resa>[];
    final next = <Resa>[];
    final forgotten = <Resa>[];
    for (final resa in active) {
      if (espace.trajetDe(resa.trajetId)?.enRoute ?? false) {
        rolling.add(resa);
      } else if (resa.departLe?.isBefore(late) ?? false) {
        forgotten.add(resa);
      } else {
        next.add(resa);
      }
    }
    return [
      if (rolling.isNotEmpty || next.isNotEmpty)
        _list(espace, [...rolling, ...next]),
      if (forgotten.isNotEmpty) ...[
        const TitreBloc(
          'L’heure est passée',
          texte:
              'Le conducteur n’a pas encore indiqué que ces voyages ont eu '
              'lieu. Vous pourrez les noter dès qu’il les aura terminés.',
        ),
        _list(espace, forgotten),
      ],
      NoteScotchee(
        titre: 'Un empêchement ?',
        texte:
            'Seule l’équipe YaPlace peut annuler une réservation. Écrivez-lui '
            'avec le numéro de votre billet, et prévenez votre conducteur.',
        icone: Icons.event_busy_outlined,
        ton: NoteTon.attente,
        action: PaperButton(
          label: 'Écrire à l’équipe',
          tone: PaperTone.paper,
          onPressed: () => allerA(context, '/contact'),
        ),
      ),
    ];
  }

  Widget _list(EspaceMembre espace, List<Resa> items) => ListeVoyages<Resa>(
    key: ValueKey(_tab),
    elements: items,
    bloc: (shown) =>
        Pile(children: [for (final resa in shown) _ticket(espace, resa)]),
  );

  Widget _ticket(EspaceMembre espace, Resa resa) {
    final pending = [
      for (final avis in espace.avisADonner)
        if (avis.cibleConduisait && avis.trajetId == resa.trajetId) avis,
    ];
    final given = [
      for (final avis in espace.avisDonnes)
        if (!avis.parConducteur && avis.trajetId == resa.trajetId) avis,
    ];
    return BilletPassager(
      resa,
      key: ValueKey(resa.id),
      souche: resa.active
          ? CodeEmbarquement(resa, encre: TripsColors.card)
          : null,
      actions: [
        if (pending.isNotEmpty)
          PaperButton(
            label: 'Noter le conducteur',
            icon: Icons.star_rounded,
            onPressed: () => unawaited(noter(context, pending.first)),
          ),
        if (!resa.annulee)
          PaperButton(
            label: 'Écrire au conducteur',
            icon: Icons.chat_bubble_outline_rounded,
            tone: PaperTone.paper,
            onPressed: () => unawaited(ecrire(context, resa)),
          ),
        if (resa.active)
          BoutonWhatsApp(
            label: 'Prévenir un proche',
            message: () => messageVoyage(
              resa,
              trajet: espace.trajetDe(resa.trajetId),
              conducteur: espace.membre(resa.conducteurId).nomOu(''),
            ),
          ),
        PaperButton(
          label: 'Détails',
          tone: PaperTone.paper,
          onPressed: () => unawaited(_open(resa)),
        ),
        if (given.isNotEmpty) _MaNote(given.first.note),
      ],
    );
  }

  Future<void> _open(Resa opened) => montrerFeuille<void>(
    context,
    label: 'le billet',
    largeur: 620,
    builder: (sheet) => SuiviEspace(
      builder: (sheet, espace) => _detail(
        sheet,
        espace,
        espace.billets.where((item) => item.id == opened.id).firstOrNull ??
            opened,
      ),
    ),
  );

  Widget _detail(BuildContext sheet, EspaceMembre espace, Resa resa) =>
      DetailVoyage(
        titre: 'Billet ${resa.numero}',
        villes: (resa.villeDepart, resa.villeArrivee),
        lieux: (resa.lieuDepart, resa.lieuArrivee),
        trajet: espace.trajetDe(resa.trajetId),
        note: resa.annulee
            ? NoteScotchee(
                ton: NoteTon.alerte,
                ruban: false,
                titre: resa.annulePar,
                texte: resa.motifAnnulation.isEmpty
                    ? 'Aucun motif n’a été donné.'
                    : resa.motifAnnulation,
              )
            : null,
        donnees: [
          (
            Icons.schedule_rounded,
            'Départ',
            '${dateLongue(resa.departLe)} à ${resa.heure}',
          ),
          (Icons.event_seat_outlined, 'Places réservées', '${resa.places}'),
          if (resa.total > 0)
            (Icons.sell_outlined, 'Total', montant(resa.total)),
          if (resa.faiteLe case final date?)
            (Icons.edit_calendar_outlined, 'Réservé le', dateLongue(date)),
        ],
        personnes: [
          if (resa.active) CodeEmbarquement(resa),
          if (resa.voyageurs.isNotEmpty) ListeVoyageurs(resa),
          LigneMembre(
            id: resa.conducteurId,
            role: 'Conducteur',
            secours: resa.conducteurEmail,
          ),
        ],
        actions: [
          if (!resa.annulee)
            PaperButton(
              label: 'Écrire au conducteur',
              icon: Icons.chat_bubble_outline_rounded,
              onPressed: () {
                Navigator.of(sheet).pop();
                unawaited(ecrire(context, resa));
              },
            ),
        ],
      );
}

/// La note déjà donnée, à la place du bouton.
class _MaNote extends StatelessWidget {
  const _MaNote(this.note);

  final int note;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Votre note',
          style: TextStyle(color: TripsColors.inkSoft, fontSize: 15),
        ),
        const SizedBox(width: 9),
        PaperStars(note.toDouble(), size: 20),
      ],
    ),
  );
}
