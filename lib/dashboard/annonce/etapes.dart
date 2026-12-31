import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/espace_membre.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/dashboard/annonce/brouillon.dart';
import 'package:trips/dashboard/app_drawer.dart';
import 'package:trips/dashboard/profil/etats.dart' show raisonDe;
import 'package:trips/dashboard/recherche/voiture.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/champs.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/navigation.dart';
import 'package:trips/widgets/verification_requise.dart';

/// Les quatre étapes de la publication. Chacune remplit le [Brouillon].

const _question = TextStyle(
  color: TripsColors.ink,
  fontSize: 17,
  height: 1.3,
  fontWeight: FontWeight.w700,
);

const _aide = TextStyle(color: TripsColors.muted, fontSize: 14.5, height: 1.45);

/// Deux champs côte à côte, l'un sous l'autre sur un petit écran.
class _Paire extends StatelessWidget {
  const _Paire(this.gauche, this.droite);

  final Widget gauche;
  final Widget droite;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => constraints.maxWidth < 480
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [gauche, const SizedBox(height: 14), droite],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: gauche),
              const SizedBox(width: 14),
              Expanded(child: droite),
            ],
          ),
  );
}

// -----------------------------------------------------------------------------
// 1. Le trajet
// -----------------------------------------------------------------------------

class EtapeTrajet extends StatelessWidget {
  const EtapeTrajet(this.b, {super.key, this.onConnexion});

  final Brouillon b;

  /// Pour un visiteur : ajouter un lieu demande un compte.
  final VoidCallback? onConnexion;

  @override
  Widget build(BuildContext context) {
    final cities = [
      for (final city in EspaceMembre.instance.villes) (city.nom, city.nom),
    ];
    Widget city(
      String label,
      String value,
      ValueChanged<String> onChanged, {
      required bool arrival,
    }) => PaperSelect<String>(
      label: label,
      icon: arrival ? Icons.flag_outlined : Icons.trip_origin_rounded,
      value: value.isEmpty ? null : value,
      items: cities,
      onChanged: onChanged,
      validator: (value) => value == null
          ? 'Choisissez la ville ${arrival ? 'd’arrivée' : 'de départ'}.'
          : null,
    );
    Widget place(
      String label,
      String ville,
      String? value,
      List<String> places,
      ValueChanged<String> onChanged, {
      required bool arrival,
    }) => PaperSelect<String>(
      label: label,
      icon: Icons.place_outlined,
      value: places.contains(value) ? value : null,
      hint: ville.isNotEmpty && places.isEmpty
          ? 'Aucun lieu : choisissez « Autre lieu »'
          : null,
      items: [
        for (final item in places) (item, item),
        // Un lieu qui manque s'ajoute à la ville choisie.
        if (ville.isNotEmpty) (_autreLieu, 'Autre lieu…'),
      ],
      onChanged: (value) => value != _autreLieu
          ? onChanged(value)
          : onConnexion != null
          ? onConnexion!()
          : _nouveauLieu(context, b, ville, arrival: arrival),
      validator: (value) => value != null && value != _autreLieu
          ? (arrival && b.memeLieu
                ? 'Dans la même ville, choisissez un point d’arrivée '
                      'différent du départ.'
                : null)
          : ville.isEmpty
          ? 'Choisissez d’abord la ville.'
          : 'Choisissez un lieu, ou ajoutez-en un avec « Autre lieu ».',
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (EspaceMembre.instance.erreur(Flux.villes) != null) ...[
          EtatErreur(
            'Les villes ne se chargent pas. Vérifiez votre connexion, puis réessayez.',
            reessayer: EspaceMembre.instance.reessayer,
          ),
          const SizedBox(height: 16),
        ],
        _Paire(
          city(
            'Ville de départ',
            b.villeDepart,
            b.choisirDepart,
            arrival: false,
          ),
          place(
            'Point de rendez-vous',
            b.villeDepart,
            b.lieuDepart,
            b.lieuxDepart,
            (value) => b.changer(() => b.lieuDepart = value),
            arrival: false,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              const Expanded(child: CutDivider(height: 12)),
              const SizedBox(width: 12),
              PaperIconButton(
                icon: Icons.swap_vert_rounded,
                tooltip: 'Inverser le départ et l’arrivée',
                color: TripsColors.sageMist,
                onPressed: b.inverser,
              ),
              const SizedBox(width: 12),
              const Expanded(child: CutDivider(height: 12)),
            ],
          ),
        ),
        _Paire(
          city(
            'Ville d’arrivée',
            b.villeArrivee,
            b.choisirArrivee,
            arrival: true,
          ),
          place(
            'Point d’arrivée',
            b.villeArrivee,
            b.lieuArrivee,
            b.lieuxArrivee,
            (value) => b.changer(() => b.lieuArrivee = value),
            arrival: true,
          ),
        ),
        const SizedBox(height: 26),
        const Text('Quand partez-vous ?', style: _question),
        const SizedBox(height: 12),
        _Paire(
          PaperDate(
            label: 'Date du départ',
            value: b.date,
            initial: b.dateProposee,
            onChanged: (value) => b.changer(() => b.date = value),
            validator: (value) =>
                value == null ? 'Choisissez la date du départ.' : null,
          ),
          PaperHeure(
            label: 'Heure du départ',
            value: b.heure,
            onChanged: (value) => b.changer(() => b.heure = value),
            validator: (value) {
              if (value == null) return 'Choisissez l’heure du départ.';
              final departure = b.departLe;
              return departure != null && !departure.isAfter(DateTime.now())
                  ? 'Cette heure est déjà passée.'
                  : null;
            },
          ),
        ),
      ],
    );
  }
}

/// La valeur du choix « Autre lieu » dans la liste des lieux.
const _autreLieu = '__autre_lieu__';

/// Demande le nom d'un lieu qui manque, puis l'ajoute à la ville.
Future<void> _nouveauLieu(
  BuildContext context,
  Brouillon b,
  String ville, {
  required bool arrival,
}) async {
  // Le lieu s'ajoute pour tout le monde, visiteurs compris.
  if (!await exigerVerification(context, conducteur: true) ||
      !context.mounted) {
    return;
  }
  final name = await montrerFeuille<String>(
    context,
    label: 'le nouveau lieu',
    largeur: 480,
    builder: (_) => _FeuilleLieu(ville: ville, arrivee: arrival),
  );
  if (name == null || !context.mounted) return;
  try {
    await b.ajouterLieu(name, arrivee: arrival);
    if (context.mounted) {
      annoncer(context, '« ${name.trim()} » est ajouté à $ville.');
    }
  } on StateError catch (error) {
    if (context.mounted) annoncer(context, error.message, erreur: true);
  } on Object catch (error) {
    if (context.mounted) {
      annoncer(
        context,
        'Le lieu n’a pas pu être ajouté : ${raisonDe(error)}',
        erreur: true,
      );
    }
  }
}

class _FeuilleLieu extends StatefulWidget {
  const _FeuilleLieu({required this.ville, required this.arrivee});

  final String ville;
  final bool arrivee;

  @override
  State<_FeuilleLieu> createState() => _FeuilleLieuState();
}

class _FeuilleLieuState extends State<_FeuilleLieu> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _done() {
    final text = _name.text.trim();
    if (text.length >= 2) Navigator.of(context).pop(text);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _name,
    builder: (context, _) => CorpsFeuille(
      titre: widget.arrivee ? 'Autre point d’arrivée' : 'Autre point de départ',
      texte:
          'Le lieu est ajouté à ${widget.ville} : les autres conducteurs '
          'pourront aussi le choisir.',
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        PaperButton(
          label: 'Ajouter le lieu',
          onPressed: _name.text.trim().length < 2 ? null : _done,
        ),
      ],
      children: [
        TextField(
          controller: _name,
          autofocus: true,
          maxLength: 80,
          textCapitalization: TextCapitalization.sentences,
          onSubmitted: (_) => _done(),
          decoration: const InputDecoration(
            labelText: 'Nom du lieu',
            hintText: 'Ex. : Gare routière, Carrefour de la mairie',
          ),
        ),
      ],
    ),
  );
}

// -----------------------------------------------------------------------------
// 2. La voiture et le prix
// -----------------------------------------------------------------------------

class EtapeVoiture extends StatelessWidget {
  const EtapeVoiture(this.b, {super.key});

  final Brouillon b;

  /// Ce que demandent les autres conducteurs sur la même route.
  String? get _repere {
    final prices = [
      for (final trip in EspaceMembre.instance.offres)
        if (trip.prix > 0 &&
            !EspaceMembre.instance.estLeMien(trip) &&
            sansAccents(trip.villeDepart) == sansAccents(b.villeDepart) &&
            sansAccents(trip.villeArrivee) == sansAccents(b.villeArrivee))
          trip.prix,
    ]..sort();
    if (prices.isEmpty) return null;
    return prices.first == prices.last
        ? 'Sur cette route, le trajet en ligne est à ${montant(prices.first)}.'
        : 'Sur cette route, les trajets en ligne vont de '
              '${nombre(prices.first)} à ${montant(prices.last)}.';
  }

  @override
  Widget build(BuildContext context) {
    final cars = EspaceMembre.instance.vehicules;
    final price = b.prixSaisi;
    final hint = _repere;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FormField<String>(
          validator: (_) => b.voiture == null
              ? 'Choisissez une voiture, ou une voiture louée.'
              : null,
          builder: (field) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Grille(
                min: 168,
                gap: 14,
                max: 3,
                children: [
                  for (final car in cars)
                    _Voiture(
                      nom: car.nom,
                      detail: car.immatriculation.isEmpty
                          ? 'Plaque à compléter'
                          : car.immatriculation,
                      papier: papierVoiture(car.couleur),
                      choisie: b.voiture == car.id,
                      onTap: () {
                        b.choisirVoiture(car);
                        field.didChange(car.id);
                      },
                    ),
                  _Voiture(
                    // Un visiteur n'a pas encore de voiture enregistrée.
                    nom: EspaceMembre.instance.visiteur
                        ? 'Ma voiture'
                        : 'Voiture louée',
                    detail: 'À décrire ici',
                    papier: TripsColors.kraft,
                    choisie: b.voiture == Brouillon.louee,
                    onTap: () {
                      b.choisirLouee();
                      field.didChange(Brouillon.louee);
                    },
                  ),
                ],
              ),
              if (field.errorText case final error?) ...[
                const SizedBox(height: 10),
                Text(
                  error,
                  style: const TextStyle(
                    color: TripsColors.tomatoDark,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (cars.isEmpty && !EspaceMembre.instance.visiteur) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'Enregistrez votre voiture pour ne plus la décrire.',
                style: _aide,
              ),
              CutLink(
                label: 'Ouvrir mon profil',
                onTap: () => allerA(context, profilRoute),
              ),
            ],
          ),
        ],
        // Une voiture enregistrée sans plaque se complète ici.
        if (b.voiture != null &&
            (b.voiture == Brouillon.louee || _plaqueManquante(cars))) ...[
          const SizedBox(height: 22),
          if (b.voiture == Brouillon.louee)
            _Paire(_nom(), _plaque())
          else
            _plaque(),
          if (b.voiture == Brouillon.louee) ...[
            const SizedBox(height: 14),
            PaperSelect<String>(
              label: 'Couleur',
              icon: Icons.palette_outlined,
              value: b.couleur.isEmpty ? null : b.couleur,
              items: [
                for (final color in {
                  ...couleursVoiture,
                  if (b.couleur.isNotEmpty) b.couleur,
                })
                  (color, color),
              ],
              onChanged: (value) => b.changer(() => b.couleur = value),
              validator: (value) =>
                  value == null ? 'Choisissez la couleur de la voiture.' : null,
            ),
          ],
        ],
        if (b.voiture != null) ...[
          const SizedBox(height: 26),
          Wrap(
            spacing: 24,
            runSpacing: 12,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Places à proposer', style: _question),
                  Text(
                    insecable('${b.capacite} au maximum dans cette voiture'),
                    style: _aide,
                  ),
                ],
              ),
              PaperStepper(
                value: b.places,
                max: b.capacite,
                label: 'Places proposées',
                onChanged: (value) => b.changer(() => b.places = value),
              ),
            ],
          ),
        ],
        const SizedBox(height: 26),
        const Text('Votre prix par place', style: _question),
        const SizedBox(height: 12),
        _Prix(b),
        if (hint != null || (price != null && b.voiture != null)) ...[
          const SizedBox(height: 10),
          Text(
            insecable(
              [
                ?hint,
                if (price != null && b.voiture != null && b.places > 1)
                  'Voiture pleine, vous recevez ${montant(price * b.places)}.',
              ].join(' '),
            ),
            style: _aide,
          ),
        ],
        // const SizedBox(height: 22),
        // const Text('Comment les passagers vous paient', style: _question),
        // const SizedBox(height: 12),
        // Wrap(
        //   spacing: 10,
        //   runSpacing: 10,
        //   children: [
        //     for (final (value, label, icon) in const [
        //       (Brouillon.surLeSite, 'Sur le site', Icons.credit_card_rounded),
        //       (
        //         Brouillon.comptant,
        //         'En espèces, au départ',
        //         Icons.payments_outlined,
        //       ),
        //     ])
        //       PaperChoice(
        //         label: label,
        //         icon: icon,
        //         selected: b.paiement == value,
        //         onTap: () => b.changer(() => b.paiement = value),
        //       ),
        //   ],
        // ),
      ],
    );
  }

  bool _plaqueManquante(List<Vehicule> cars) =>
      cars.any((car) => car.id == b.voiture && car.immatriculation.isEmpty);

  Widget _nom() => TextFormField(
    controller: b.nom,
    textCapitalization: TextCapitalization.words,
    decoration: const InputDecoration(
      labelText: 'Modèle de la voiture',
      hintText: 'Toyota Corolla',
    ),
    validator: (value) => value == null || value.trim().isEmpty
        ? 'Écrivez le modèle de la voiture.'
        : null,
  );

  Widget _plaque() => TextFormField(
    controller: b.plaque,
    textCapitalization: TextCapitalization.characters,
    decoration: const InputDecoration(
      labelText: 'Immatriculation',
      hintText: '1234 AB 01',
    ),
    validator: (value) => value == null || value.trim().isEmpty
        ? 'Écrivez l’immatriculation.'
        : null,
  );
}

/// Le prix par place, choisi au curseur (à la souris ou au doigt), de 100 en
/// 100 FCFA jusqu'au prix maximum du trajet. Les boutons moins et plus
/// l'ajustent finement.
class _Prix extends StatefulWidget {
  const _Prix(this.b);

  final Brouillon b;

  @override
  State<_Prix> createState() => _PrixState();
}

class _PrixState extends State<_Prix> {
  int? _plafondVu;

  Brouillon get b => widget.b;

  /// Un nouveau plafond : un prix vide reçoit une proposition, un prix trop
  /// haut redescend au plafond.
  void _ajuster(int cap) {
    if (!mounted || b.plafond != cap) return;
    final price = b.prixSaisi;
    if (price == null) {
      b.choisirPrix(Brouillon.prixPropose(cap));
    } else if (price > cap) {
      b.choisirPrix(cap);
    }
  }

  @override
  Widget build(BuildContext context) {
    final espace = EspaceMembre.instance;
    final cap = b.plafond;
    if (cap != null && cap != _plafondVu) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _ajuster(cap));
    }
    _plafondVu = cap;
    return FormField<int>(
      validator: (_) {
        if (b.villeDepart.isEmpty || b.villeArrivee.isEmpty) {
          return 'Choisissez d’abord le départ et l’arrivée.';
        }
        if (cap == null) return _sansPlafond;
        final price = b.prixSaisi;
        if (price == null) return 'Choisissez votre prix avec le curseur.';
        return price > cap
            ? 'Le prix ne peut pas dépasser ${montant(cap)} pour ce trajet.'
            : null;
      },
      builder: (field) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (b.villeDepart.isEmpty || b.villeArrivee.isEmpty)
            const Text(
              'Choisissez d’abord le départ et l’arrivée : le prix maximum '
              'en dépend.',
              style: _aide,
            )
          else if (espace.erreur(Flux.parametres) != null)
            EtatErreur(
              'Le prix maximum ne se charge pas. Vérifiez votre connexion, '
              'puis réessayez.',
              reessayer: espace.reessayer,
            )
          else if (!espace.charge(Flux.parametres))
            const Text('Lecture du prix maximum…', style: _aide)
          else if (cap == null)
            Text(_sansPlafond, style: _aide)
          else
            _curseur(cap),
          if (field.errorText case final error?) ...[
            const SizedBox(height: 8),
            Text(
              error,
              style: const TextStyle(
                color: TripsColors.tomatoDark,
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }

  String get _sansPlafond =>
      'Ce trajet n’a pas encore de prix maximum : la publication est '
      'impossible pour l’instant. Contactez l’équipe YaPlace pour '
      'l’ajouter.';

  Widget _curseur(int cap) {
    final stops = Brouillon.paliers(cap);
    final price = (b.prixSaisi ?? Brouillon.prixPropose(cap)).clamp(0, cap);
    // Le palier le plus proche du prix actuel.
    var index = 0;
    for (var i = 0; i < stops.length; i++) {
      if ((stops[i] - price).abs() < (stops[index] - price).abs()) index = i;
    }
    final value = b.prixSaisi == null ? stops[index] : price.toInt();
    void choose(int i) => b.choisirPrix(stops[i.clamp(0, stops.length - 1)]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            PaperIconButton(
              icon: Icons.remove_rounded,
              tooltip: 'Baisser de ${Brouillon.pasPrix} FCFA',
              onPressed: index > 0 ? () => choose(index - 1) : null,
            ),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  montant(value),
                  textAlign: TextAlign.center,
                  style: TripsType.display(32, height: 1.1),
                ),
              ),
            ),
            PaperIconButton(
              icon: Icons.add_rounded,
              tooltip: 'Monter de ${Brouillon.pasPrix} FCFA',
              onPressed: index < stops.length - 1
                  ? () => choose(index + 1)
                  : null,
            ),
          ],
        ),
        if (stops.length > 1)
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 8,
              activeTrackColor: TripsColors.forest,
              inactiveTrackColor: TripsColors.sageMist,
              thumbColor: TripsColors.tomato,
              overlayColor: TripsColors.tomato.withValues(alpha: .16),
              tickMarkShape: SliderTickMarkShape.noTickMark,
              showValueIndicator: ShowValueIndicator.onDrag,
              valueIndicatorColor: TripsColors.forest,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 13),
            ),
            child: Slider(
              value: index.toDouble(),
              max: (stops.length - 1).toDouble(),
              divisions: stops.length - 1,
              label: montant(stops[index]),
              semanticFormatterCallback: (position) =>
                  montant(stops[position.round()]),
              onChanged: (position) => choose(position.round()),
            ),
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Text(montant(stops.first), style: _aide)),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: Text(
                'Maximum ${montant(cap)}',
                textAlign: TextAlign.end,
                style: _aide,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          insecable(
            'Prix maximum pour ${b.villeDepart} → ${b.villeArrivee} : '
            '${montant(cap)} (${b.calculPlafond}).',
          ),
          style: _aide,
        ),
      ],
    );
  }
}

class _Voiture extends StatelessWidget {
  const _Voiture({
    required this.nom,
    required this.detail,
    required this.papier,
    required this.choisie,
    required this.onTap,
  });

  final String nom;
  final String detail;
  final Color papier;
  final bool choisie;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: choisie,
    child: PaperSheet(
      color: choisie ? TripsColors.sageLight : TripsColors.paper,
      shadows: choisie ? TripsShadows.card : TripsShadows.soft,
      pin: choisie,
      padding: const EdgeInsets.fromLTRB(14, 18, 14, 14),
      onTap: onTap,
      child: LayoutBuilder(
        builder: (context, constraints) => constraints.maxWidth > 230
            // Sur toute la largeur, la voiture se gare à gauche du nom.
            ? Row(
                children: [
                  SizedBox(width: 118, child: _dessin(context)),
                  const SizedBox(width: 16),
                  Expanded(child: _texte()),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _dessin(context),
                  const SizedBox(height: 10),
                  _texte(),
                ],
              ),
      ),
    ),
  );

  Widget _dessin(BuildContext context) => SizedBox(
    height: 68,
    width: double.infinity,
    child: TweenAnimationBuilder<double>(
      tween: Tween(end: choisie ? 1 : 0),
      duration: reduceMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 700),
      curve: Curves.easeOutBack,
      builder: (context, t, _) => CustomPaint(
        painter: PaperPainter((canvas, size) {
          final s = math.min(size.height / 146, size.width / 260);
          canvas
            ..translate(size.width / 2 - 8 * (1 - t), size.height - 4)
            ..scale(s);
          paintCar(canvas, body: papier, roll: 60 * t, passengers: 1, lift: 3);
        }, signature: (papier, t)),
      ),
    ),
  );

  Widget _texte() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        nom,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: TripsColors.ink,
          fontSize: 16,
          height: 1.25,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 2),
      Text(
        detail,
        style: const TextStyle(
          color: TripsColors.inkSoft,
          fontSize: 14.5,
          height: 1.3,
        ),
      ),
    ],
  );
}

// -----------------------------------------------------------------------------
// 3. À bord
// -----------------------------------------------------------------------------

class EtapeBord extends StatelessWidget {
  const EtapeBord(this.b, {super.key});

  final Brouillon b;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text('Les bagages que vous acceptez', style: _question),
      const SizedBox(height: 4),
      PaperToggle(
        label: 'Un sac de voyage',
        detail: 'sac au dos ou sac a main',
        icon: Icons.shopping_bag_outlined,
        value: b.sacVoyage,
        onChanged: (value) => b.changer(() => b.sacVoyage = value),
      ),
      PaperNombre(
        label: 'Nombre de bagages',
        icon: Icons.luggage_outlined,
        value: b.bagages,
        max: Brouillon.maxBagages,
        onChanged: (value) => b.changer(() => b.bagages = value),
      ),
      if (b.bagages > 0)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
          child: TextField(
            controller: b.precisionBagage,
            inputFormatters: [
              LengthLimitingTextInputFormatter(40),
              // Assez pour un poids, pas pour un numéro de téléphone : les
              // visiteurs lisent ce texte sans compte.
              TextInputFormatter.withFunction(
                (before, after) =>
                    RegExp(r'\d').allMatches(after.text).length > 4
                    ? before
                    : after,
              ),
            ],
            decoration: const InputDecoration(
              labelText: 'Précisez le bagage (facultatif)',
              hintText: 'valise, carton, 23 kg maximum',
            ),
          ),
        ),
      PaperToggle(
        label: 'Aucun bagage',
        detail: 'Le coffre est déjà plein',
        icon: Icons.no_luggage_outlined,
        value: b.aucunBagage,
        onChanged: (value) => b.changer(() {
          b.bagages = value ? 0 : 1;
          if (value) b.sacVoyage = false;
        }),
      ),
      const SizedBox(height: 18),
      const Text('Pendant la route', style: _question),
      const SizedBox(height: 4),
      PaperToggle(
        label: 'On peut fumer dans la voiture',
        icon: Icons.smoking_rooms_outlined,
        value: b.fumeur,
        onChanged: (value) => b.changer(() => b.fumeur = value),
      ),
      const SizedBox(height: 18),
      const Text(
        'Combien de temps attendez-vous un retard ?',
        style: _question,
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final value in const ['10 min', '20 min'])
            PaperChoice(
              label: value.replaceFirst('min', 'minutes'),
              icon: Icons.alarm_outlined,
              selected: b.retard == value,
              onTap: () => b.changer(() => b.retard = value),
            ),
        ],
      ),
    ],
  );
}

// -----------------------------------------------------------------------------
// 4. Relire
// -----------------------------------------------------------------------------

class EtapeRelire extends StatelessWidget {
  const EtapeRelire(this.b, {super.key});

  final Brouillon b;

  @override
  Widget build(BuildContext context) {
    final price = b.prixSaisi ?? 0;
    final session = TripsSession.instance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Donnee(
          label: 'Départ',
          icone: Icons.trip_origin_rounded,
          valeur:
              '${b.villeDepart}, ${b.lieuDepart}\n'
              'Le ${dateLongue(b.date)} à '
              '${b.heure == null ? '' : PaperHeure.texte(b.heure!)}',
        ),
        Donnee(
          label: 'Arrivée',
          icone: Icons.flag_outlined,
          valeur: '${b.villeArrivee}, ${b.lieuArrivee}',
        ),
        Donnee(
          label: 'Voiture',
          icone: Icons.directions_car_outlined,
          valeur: [
            b.nom.text.trim(),
            if (b.couleur.isNotEmpty) b.couleur.toLowerCase(),
            b.plaque.text.trim(),
          ].join(', '),
        ),
        Donnee(
          label: 'Places et prix',
          icone: Icons.event_seat_outlined,
          valeur:
              '${pluriel(b.places, 'place')} à ${montant(price)}'
              '${b.places > 1 ? ', soit ${montant(price * b.places)} si tout est réservé' : ''}'
              '${b.plafond == null ? '' : '\nPrix maximum de ce trajet : ${montant(b.plafond!)}'}',
        ),
        Donnee(
          label: 'À bord',
          icone: Icons.luggage_outlined,
          valeur: b.preferences.join(', '),
        ),
        Donnee(
          label: 'Conducteur',
          icone: Icons.person_outline_rounded,
          valeur: session.signedIn
              ? '${session.name}\n${session.email}'
              : 'Vous, une fois connecté',
        ),
        const SizedBox(height: 8),
        const Text(
          'Votre trajet sera visible tout de suite dans la recherche. Vous '
          'pourrez l’annuler depuis « Mes trajets ».',
          style: _aide,
        ),
      ],
    );
  }
}
