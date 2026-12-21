import 'package:material_ui/material_ui.dart';
import 'package:trips/administrateur/admin_widgets.dart';
import 'package:trips/administrateur/trajets.dart';
import 'package:trips/administrateur/utilisateurs.dart';
import 'package:trips/controller/admin_service.dart';
import 'package:trips/controller/espace_admin.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/dashboard/profil/voitures.dart'
    show Plaque, VoiturePapier, papierDe;
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/papier/scenes.dart';

/// Le registre des voitures : l'équipe contrôle chaque véhicule enregistré
/// par un membre, son type et sa plaque.
class VoitureAdm extends StatefulWidget {
  const VoitureAdm({super.key});

  @override
  State<VoitureAdm> createState() => _VoitureAdmState();
}

class _VoitureAdmState extends State<VoitureAdm> {
  String _query = '';

  /// `null` montre toutes les voitures.
  EtatVoiture? _filter = EtatVoiture.attente;

  static String _summary(EspaceAdmin espace) {
    final cars = espace.voitures;
    if (cars.isEmpty) return 'Aucune voiture n’a encore été enregistrée.';
    final waiting = espace.voituresAVerifier.length;
    final checked = cars.where((car) => car.verifiee).length;
    return '${pluriel(cars.length, 'voiture enregistrée', plusieurs: 'voitures enregistrées')}, '
        '${pluriel(checked, 'vérifiée', plusieurs: 'vérifiées')}'
        '${waiting == 0 ? '.' : ', ${pluriel(waiting, 'à vérifier', plusieurs: 'à vérifier')}.'}';
  }

  @override
  Widget build(BuildContext context) => PageAdmin(
    titre: 'Voitures',
    decor: Decor.adminTrajets,
    flux: const [FluxAdmin.voitures, FluxAdmin.comptes, FluxAdmin.trajets],
    texte: _summary,
    builder: (context, espace) {
      final found = [
        for (final car in espace.voitures)
          if (trouve(_query, [
            car.nom,
            car.immatriculation,
            car.immatriculation.replaceAll(' ', ''),
            car.couleur,
            car.type?.nom ?? '',
            espace.nomDe(car.proprietaireId),
          ]))
            car,
      ];
      return [
        OutilsAdmin<EtatVoiture?>(
          indice: 'Modèle, plaque, type ou propriétaire',
          onRecherche: (text) => setState(() => _query = text),
          filtre: _filter,
          onFiltre: (value) => setState(() => _filter = value),
          filtres: [
            for (final state in EtatVoiture.values)
              (
                state,
                state.label,
                found.where((car) => car.controle == state).length,
              ),
            (null, 'Toutes', found.length),
          ],
        ),
        ValueListenableBuilder(
          valueListenable: adminOccupe,
          builder: (context, busy, _) => Registre<Vehicule>(
            key: ValueKey((_query, _filter)),
            elements: [
              for (final car in found)
                if (_filter == null || car.controle == _filter) car,
            ],
            nom: 'voiture',
            sous: 760,
            colonnes: const [
              ('Voiture', 6),
              ('Propriétaire', 6),
              ('Type', 4),
              ('Trajets', 3),
              ('Contrôle', 4),
            ],
            cellules: (car) => [
              CelluleTexte(
                car.nom,
                detail: [
                  if (car.immatriculation.isNotEmpty) car.immatriculation,
                  if (car.couleur.isNotEmpty) majuscule(car.couleur),
                ].join(', '),
              ),
              CelluleCompte(
                car.proprietaireId,
                detail: espace.compte(car.proprietaireId)?.etat.label,
              ),
              CelluleTexte(
                car.type?.nom ?? 'Type non précisé',
                detail: pluriel(car.places, 'place'),
              ),
              CelluleTexte('${_trajets(espace, car).length}'),
              _Etat(car.controle),
            ],
            occupe: (car) => busy == car.id,
            actions: (car) => _actions(context, car),
            onOuvrir: (car) => _ouvrir(context, car.id),
            vide: espace.voitures.isEmpty
                ? const EtatVide(
                    titre: 'Aucune voiture',
                    texte:
                        'Les voitures que les membres ajoutent à leur profil '
                        'apparaîtront ici.',
                  )
                : const EtatVide(
                    titre: 'Rien ici',
                    texte: 'Aucune voiture ne correspond à ce filtre.',
                  ),
          ),
        ),
      ];
    },
  );
}

/// Les trajets publiés avec cette voiture.
List<Trajet> _trajets(EspaceAdmin espace, Vehicule car) => [
  for (final trip in espace.trajetsDe(car.proprietaireId))
    if (texteDe(trip.data['id_voiture']) == car.id) trip,
];

class _Etat extends StatelessWidget {
  const _Etat(this.etat);

  final EtatVoiture etat;

  @override
  Widget build(BuildContext context) => PaperTag(
    etat.label,
    tone: switch (etat) {
      EtatVoiture.attente => TagTone.kraft,
      EtatVoiture.verifiee => TagTone.sage,
      EtatVoiture.refusee => TagTone.tomato,
    },
    hole: false,
  );
}

List<ActionLigne> _actions(BuildContext context, Vehicule car) => [
  ActionLigne(
    Icons.description_outlined,
    'Ouvrir la fiche',
    () => _ouvrir(context, car.id),
  ),
  if (car.controle != EtatVoiture.verifiee)
    ActionLigne(
      Icons.verified_outlined,
      'Vérifier la voiture',
      () => _decider(context, car, valide: true),
    ),
  if (car.controle != EtatVoiture.refusee)
    ActionLigne(
      Icons.block_rounded,
      'Refuser la voiture',
      () => _decider(context, car, valide: false),
      danger: true,
    ),
  if (car.proprietaireId.isNotEmpty)
    ActionLigne(
      Icons.person_outline_rounded,
      'Voir le profil du propriétaire',
      () => ouvrirCompte(context, car.proprietaireId),
    ),
];

Future<void> _decider(
  BuildContext context,
  Vehicule car, {
  required bool valide,
}) async {
  final owner = EspaceAdmin.instance.nomDe(car.proprietaireId);
  String? reason;
  if (valide) {
    final sure = await confirmer(
      context,
      titre: 'Vérifier ${car.nom} ?',
      texte:
          'Le modèle, la plaque ${texteOu(car.immatriculation, '(absente)')} '
          'et le type ${car.type?.nom ?? '(non précisé)'} sont conformes. '
          '$owner verra sa voiture marquée « Vérifiée ».',
      action: 'Vérifier la voiture',
    );
    if (!sure) return;
    reason = '';
  } else {
    reason = await demanderMotif(
      context,
      titre: 'Refuser ${car.nom} ?',
      texte:
          '$owner lira ce motif sur sa voiture et pourra la corriger. Une '
          'voiture modifiée revient à vérifier.',
      action: 'Refuser la voiture',
      suggestions: const [
        'Plaque illisible ou absente',
        'Type de voiture incorrect',
        'Modèle introuvable',
      ],
    );
  }
  if (reason == null || !context.mounted) return;
  await executerSur(
    context,
    car.id,
    () => AdminService().deciderVoiture(
      voitureId: car.id,
      adminId: TripsSession.instance.uid,
      valide: valide,
      motif: reason!,
    ),
    succes: valide ? 'Voiture vérifiée.' : 'Voiture refusée.',
  );
}

Future<void> _ouvrir(BuildContext context, String id) => montrerFeuille<void>(
  context,
  label: 'la fiche de la voiture',
  largeur: 760,
  builder: (_) => ListenableBuilder(
    listenable: Listenable.merge([EspaceAdmin.instance, adminOccupe]),
    builder: (_, _) {
      final espace = EspaceAdmin.instance;
      Vehicule? car;
      for (final item in espace.voitures) {
        if (item.id == id) car = item;
      }
      if (car == null) {
        return const CorpsFeuille(
          titre: 'Voiture introuvable',
          texte: 'Cette voiture a été supprimée par son propriétaire.',
        );
      }
      final vehicle = car;
      final busy = adminOccupe.value == vehicle.id;
      final trips = _trajets(espace, vehicle);
      return CorpsFeuille(
        titre: vehicle.nom,
        actions: [
          for (final action in _actions(context, vehicle).skip(1))
            PaperButton(
              label: action.label,
              icon: action.icone,
              tone: action.danger ? PaperTone.tomato : PaperTone.paper,
              loading: busy && action.danger,
              onPressed: busy ? null : action.onTap,
            ),
        ],
        children: [
          if (vehicle.controle == EtatVoiture.refusee) ...[
            NoteScotchee(
              ton: NoteTon.alerte,
              ruban: false,
              icone: Icons.block_rounded,
              titre: 'Voiture refusée',
              texte: texteOu(vehicle.motifRefus, 'Aucun motif n’a été noté.'),
            ),
            const SizedBox(height: 18),
          ],
          VoiturePapier(
            couleur: papierDe(vehicle.couleur),
            hauteur: 150,
            places: vehicle.places,
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _Etat(vehicle.controle),
              if (vehicle.immatriculation.isNotEmpty)
                Plaque(vehicle.immatriculation),
            ],
          ),
          SectionFiche(
            'Le véhicule',
            children: [
              Donnee(
                label: 'Type',
                valeur: vehicle.type == null
                    ? 'Non précisé (ancienne voiture)'
                    : '${vehicle.type!.nom}, ${pluriel(vehicle.type!.places, 'place')} '
                          'fixées par YaPlace',
              ),
              Donnee(
                label: 'Couleur',
                valeur: texteOu(majuscule(vehicle.couleur), 'Non précisée'),
              ),
              Donnee(label: 'Ajoutée le', valeur: horodate(vehicle.ajouteeLe)),
              Donnee(
                label: 'Trajets publiés avec',
                valeur: trips.isEmpty ? 'Aucun' : '${trips.length}',
              ),
            ],
          ),
          SectionFiche(
            'Le propriétaire',
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: CelluleCompte(
                  vehicle.proprietaireId,
                  detail:
                      espace.compte(vehicle.proprietaireId)?.permisVerifie ??
                          false
                      ? 'Permis vérifié'
                      : 'Permis non vérifié',
                  taille: 48,
                ),
              ),
            ],
          ),
          if (trips.isNotEmpty)
            SectionFiche(
              'Ses trajets',
              min: 260,
              children: [
                for (final trip in trips.take(6))
                  InkWell(
                    onTap: () {
                      Navigator.of(context).pop();
                      ouvrirTrajet(context, trip.id);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: CelluleTexte(
                        trip.route,
                        detail:
                            '${majuscule(trip.quand)}, ${trip.etat.label.toLowerCase()}',
                      ),
                    ),
                  ),
              ],
            ),
        ],
      );
    },
  ),
);
