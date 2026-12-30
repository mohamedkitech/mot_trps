import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/apres_connexion.dart';
import 'package:trips/controller/espace_membre.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/recherche_en_attente.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/controller/souhait_service.dart';
import 'package:trips/dashboard/app_drawer.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/champs.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/connexion_requise.dart';
import 'package:trips/widgets/membre.dart';
import 'package:trips/widgets/navigation.dart';
import 'package:trips/widgets/partage_whatsapp.dart';

/// Le trajet demandé qu'un conducteur veut proposer : la page de publication
/// le reprend.
final souhaitAProposer = ValueNotifier<TrajetSouhaite?>(null);

/// Enregistre un trajet que personne ne propose encore. Ce que la personne a
/// déjà cherché est repris.
Future<void> souhaiterTrajet(
  BuildContext context, {
  String depart = '',
  String arrivee = '',
  DateTime? date,
  int places = 1,
}) async {
  if (!TripsSession.instance.signedIn) {
    await demanderConnexion(
      context,
      titre: 'Connectez-vous pour enregistrer ce trajet',
      texte:
          'Le compte est gratuit. Votre recherche est gardée : vous la '
          'retrouvez une fois connecté.',
      suite: RechercheInterrompue(
        RechercheEnAttente(
          depart: depart,
          arrivee: arrivee,
          date: date,
          places: places,
        ),
      ),
    );
    return;
  }
  EspaceMembre.instance.ouvrirVilles();
  final saved = await montrerFeuille<bool>(
    context,
    label: 'le trajet souhaité',
    largeur: 520,
    builder: (_) => _FeuilleSouhait(
      depart: depart,
      arrivee: arrivee,
      date: date,
      places: places,
    ),
  );
  if ((saved ?? false) && context.mounted) {
    annoncer(
      context,
      'Trajet souhaité enregistré. Les conducteurs voient la demande.',
    );
  }
}

class _FeuilleSouhait extends StatefulWidget {
  const _FeuilleSouhait({
    required this.depart,
    required this.arrivee,
    required this.date,
    required this.places,
  });

  final String depart;
  final String arrivee;
  final DateTime? date;
  final int places;

  @override
  State<_FeuilleSouhait> createState() => _FeuilleSouhaitState();
}

class _FeuilleSouhaitState extends State<_FeuilleSouhait> {
  final _form = GlobalKey<FormState>();
  late String _from = widget.depart;
  late String _to = widget.arrivee;
  late DateTime? _date = widget.date;
  late int _seats = widget.places.clamp(1, 8);
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String problem;
    try {
      await SouhaitService().enregistrer(
        uid: TripsSession.instance.uid,
        depart: _from,
        arrivee: _to,
        jour: _date!,
        places: _seats,
      );
      if (mounted) Navigator.of(context).pop(true);
      return;
    } on StateError catch (error) {
      problem = error.message;
    } on FirebaseException {
      problem = 'L’enregistrement n’a pas abouti. Réessayez dans un instant.';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = problem;
    });
  }

  @override
  Widget build(BuildContext context) => SuiviEspace(
    builder: (context, espace) {
      final cities = [for (final city in espace.villes) (city.nom, city.nom)];
      // Une ville écrite autrement dans un lien n'est pas dans la liste.
      String? known(String city) =>
          cities.any((item) => item.$1 == city) ? city : null;
      return CorpsFeuille(
        titre: 'Trajet souhaité',
        texte:
            'Dites où et quand vous voulez partir. Les conducteurs voient '
            'combien de places sont demandées, jamais votre nom.',
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: const Text('Retour'),
          ),
          PaperButton(
            label: 'Enregistrer',
            loading: _busy,
            onPressed: _busy ? null : _save,
          ),
        ],
        children: [
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PaperSelect<String>(
                  label: 'Ville de départ',
                  icon: Icons.trip_origin_rounded,
                  value: known(_from),
                  items: cities,
                  onChanged: (value) => setState(() => _from = value),
                  validator: (value) =>
                      value == null ? 'Choisissez la ville de départ.' : null,
                ),
                const SizedBox(height: 14),
                PaperSelect<String>(
                  label: 'Ville d’arrivée',
                  icon: Icons.flag_outlined,
                  value: known(_to),
                  items: cities,
                  onChanged: (value) => setState(() => _to = value),
                  validator: (value) => value == null
                      ? 'Choisissez la ville d’arrivée.'
                      : value == _from
                      ? 'Choisissez une autre ville que le départ.'
                      : null,
                ),
                const SizedBox(height: 14),
                PaperDate(
                  label: 'Jour du départ',
                  value: _date,
                  onChanged: (value) => setState(() => _date = value),
                  validator: (value) =>
                      value == null ? 'Choisissez un jour.' : null,
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Combien de places ?',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    PaperStepper(
                      label: 'places',
                      value: _seats,
                      onChanged: (value) => setState(() => _seats = value),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (_error case final error?) ...[
            const SizedBox(height: 18),
            NoteScotchee(
              ton: NoteTon.alerte,
              icone: Icons.error_outline_rounded,
              ruban: false,
              texte: error,
            ),
          ],
        ],
      );
    },
  );
}

Future<void> _retirer(BuildContext context, Souhait wish) async {
  final sure = await confirmer(
    context,
    titre: 'Retirer ce trajet souhaité ?',
    texte:
        '${wish.route}, ${jourRelatif(wish.jour)}. Les conducteurs ne verront '
        'plus votre demande.',
    action: 'Retirer',
  );
  if (!sure) return;
  var done = true;
  try {
    await SouhaitService().retirer(wish);
  } on FirebaseException {
    done = false;
  }
  if (!context.mounted) return;
  annoncer(
    context,
    done ? 'Trajet souhaité retiré.' : 'Le retrait n’a pas abouti. Réessayez.',
    erreur: !done,
  );
}

/// Ouvre la recherche sur [wish].
void _chercher(BuildContext context, Souhait wish) {
  RechercheEnAttente.garder(
    RechercheEnAttente(
      depart: wish.depart,
      arrivee: wish.arrivee,
      date: wish.jour,
      places: wish.places,
    ),
  );
  allerA(context, rechercherRoute);
}

/// Mes trajets souhaités, et ceux qu'un conducteur propose enfin.
class MesSouhaits extends StatelessWidget {
  const MesSouhaits({super.key});

  @override
  Widget build(BuildContext context) => SuiviEspace(
    builder: (context, espace) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TitreBloc('Mes trajets souhaités', taille: 26),
        const SizedBox(height: 16),
        PaperSheet(
          seed: 9,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, wish) in espace.souhaits.indexed) ...[
                if (i > 0) const CutDivider(height: 14),
                _LigneSouhait(
                  titre: wish.route,
                  detail:
                      '${majuscule(jourRelatif(wish.jour))}, '
                      '${pluriel(wish.places, 'place')}',
                  etiquette: espace.offresPour(wish).isEmpty
                      ? null
                      : const PaperTag(
                          'Un trajet existe',
                          tone: TagTone.solidSage,
                          hole: false,
                        ),
                  actions: [
                    if (espace.offresPour(wish).isNotEmpty)
                      PaperButton(
                        label: 'Voir le trajet',
                        onPressed: () => _chercher(context, wish),
                      )
                    else
                      CutLink(
                        label: 'Partager',
                        icon: Icons.share_rounded,
                        onTap: () => partagerSurWhatsApp(
                          context,
                          messageSouhait(
                            depart: wish.depart,
                            arrivee: wish.arrivee,
                            jour: wish.jour,
                            places: wish.places,
                          ),
                        ),
                      ),
                    CutLink(
                      label: 'Retirer',
                      icon: Icons.close_rounded,
                      onTap: () => unawaited(_retirer(context, wish)),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

/// Les trajets que des passagers attendent. Aucun nom : un total par jour.
class TrajetsDemandes extends StatelessWidget {
  const TrajetsDemandes({
    super.key,
    this.max = 5,
    this.passager = false,
    this.onProposer,
  });

  final int max;

  /// Montre aussi « Moi aussi », pour qui cherche une place.
  final bool passager;

  /// Par défaut : ouvre la page de publication, déjà remplie.
  final ValueChanged<TrajetSouhaite>? onProposer;

  @override
  Widget build(BuildContext context) => SuiviEspace(
    builder: (context, espace) {
      final mine = {for (final wish in espace.souhaits) wish.cle};
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const TitreBloc(
            'Des passagers attendent',
            texte: 'Vous faites une de ces routes ? Proposez vos places.',
            taille: 26,
          ),
          const SizedBox(height: 16),
          PaperSheet(
            seed: 14,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, wish) in espace.souhaites.take(max).indexed) ...[
                  if (i > 0) const CutDivider(height: 14),
                  _LigneSouhait(
                    titre: wish.route,
                    detail: majuscule(jourRelatif(wish.jour)),
                    etiquette: PaperTag(
                      pluriel(
                        wish.nombre,
                        'place demandée',
                        plusieurs: 'places demandées',
                      ),
                      tone: TagTone.tomato,
                      hole: false,
                    ),
                    actions: [
                      PaperButton(
                        label: 'Proposer ce trajet',
                        tone: PaperTone.paper,
                        onPressed: () {
                          if (onProposer case final propose?) {
                            propose(wish);
                            return;
                          }
                          souhaitAProposer.value = wish;
                          allerA(context, annonceRoute);
                        },
                      ),
                      if (passager && !mine.contains(wish.id))
                        CutLink(
                          label: 'Moi aussi',
                          onTap: () => unawaited(
                            souhaiterTrajet(
                              context,
                              depart: wish.depart,
                              arrivee: wish.arrivee,
                              date: wish.jour,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      );
    },
  );
}

class _LigneSouhait extends StatelessWidget {
  const _LigneSouhait({
    required this.titre,
    required this.detail,
    required this.actions,
    this.etiquette,
  });

  final String titre;
  final String detail;
  final Widget? etiquette;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final narrow = constraints.maxWidth < 560;
      final what = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(titre, style: TripsType.display(20, height: 1.15)),
          const SizedBox(height: 4),
          Text(
            detail,
            style: const TextStyle(color: TripsColors.inkSoft, fontSize: 15),
          ),
        ],
      );
      final buttons = Wrap(
        spacing: 16,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: actions,
      );
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: narrow
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  what,
                  if (etiquette != null) ...[
                    const SizedBox(height: 10),
                    etiquette!,
                  ],
                  const SizedBox(height: 12),
                  buttons,
                ],
              )
            : Row(
                children: [
                  Expanded(child: what),
                  if (etiquette != null) ...[
                    etiquette!,
                    const SizedBox(width: 20),
                  ],
                  buttons,
                ],
              ),
      );
    },
  );
}
