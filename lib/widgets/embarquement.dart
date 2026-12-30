import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/embarquement_service.dart';
import 'package:trips/controller/espace_membre.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/champs.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/membre.dart';
import 'package:trips/widgets/voyageurs.dart';

// -----------------------------------------------------------------------------
// Le passager : son code
// -----------------------------------------------------------------------------

/// Le code d'embarquement d'un billet. Une fois le groupe monté, l'heure le
/// remplace.
class CodeEmbarquement extends StatefulWidget {
  const CodeEmbarquement(
    this.resa, {
    super.key,
    this.encre = TripsColors.ink,
    this.taille = 38,
  });

  final Resa resa;
  final Color encre;
  final double taille;

  @override
  State<CodeEmbarquement> createState() => _CodeEmbarquementState();
}

class _CodeEmbarquementState extends State<CodeEmbarquement> {
  Future<String>? _code;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(CodeEmbarquement old) {
    super.didUpdateWidget(old);
    if (old.resa.id != widget.resa.id) _load();
  }

  void _load() => _code = widget.resa.aBord
      ? null
      : EspaceMembre.instance.codeDe(widget.resa.id);

  @override
  Widget build(BuildContext context) {
    final resa = widget.resa;
    final small = TextStyle(
      color: widget.encre.withValues(alpha: .9),
      fontSize: 13.5,
      height: 1.35,
    );
    if (resa.aBord) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            resa.labelABord,
            style: TripsType.display(24, color: widget.encre, height: 1.1),
          ),
          Text('Depuis ${heureMinute(resa.embarqueLe!)}', style: small),
        ],
      );
    }
    return FutureBuilder<String>(
      future: _code,
      builder: (context, snapshot) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Code d’embarquement', style: small),
          if (snapshot.hasError) ...[
            Text('Il ne se charge pas.', style: small),
            CutLink(
              label: 'Réessayer',
              color: widget.encre,
              onTap: () => setState(_load),
            ),
          ] else
            Semantics(
              label: snapshot.data?.split('').join(' '),
              excludeSemantics: snapshot.hasData,
              child: Text(
                snapshot.data ?? '····',
                style: TripsType.data(
                  widget.taille,
                  color: widget.encre,
                ).copyWith(letterSpacing: 5, height: 1.2),
              ),
            ),
          Text('À dire au conducteur en montant.', style: small),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Le conducteur : faire monter un groupe
// -----------------------------------------------------------------------------

/// Les groupes qu'on peut faire monter maintenant.
List<Resa> aEmbarquer(Trajet trip) => [
  for (final resa in EspaceMembre.instance.passagersDe(trip.id))
    if (resa.active && !resa.aBord && resa.embarquementOuvert) resa,
];

/// Demande le code au passager, puis note le groupe à bord.
Future<void> embarquer(BuildContext context, Resa resa) async {
  final present = await montrerFeuille<int>(
    context,
    label: 'l’embarquement',
    largeur: 480,
    builder: (_) => _FeuilleEmbarquement(resa),
  );
  if (present == null || !context.mounted) return;
  final name = EspaceMembre.instance
      .membre(resa.passagerId)
      .nomOu('Le passager');
  annoncer(
    context,
    present < resa.places
        ? '$name : $present sur ${resa.places} à bord.'
        : resa.places > 1
        ? '$name et son groupe sont à bord.'
        : '$name est à bord.',
  );
}

/// Tous les groupes d'un trajet, et l'état de chacun.
Future<void> embarquerPassagers(BuildContext context, Trajet trip) async {
  final waiting = aEmbarquer(trip);
  if (waiting.length == 1 &&
      EspaceMembre.instance.passagersDe(trip.id).length == 1) {
    return embarquer(context, waiting.single);
  }
  return montrerFeuille<void>(
    context,
    label: 'l’embarquement',
    largeur: 580,
    builder: (sheet) => SuiviEspace(
      builder: (sheet, espace) {
        final groups = espace.passagersDe(trip.id);
        final seats = groups.fold(0, (sum, resa) => sum + resa.places);
        final aboard = groups.fold(0, (sum, resa) => sum + resa.nombreABord);
        return CorpsFeuille(
          titre: 'Embarquement',
          texte:
              '$aboard sur $seats à bord. Demandez son code à chaque groupe.',
          children: [
            for (final (i, resa) in groups.indexed) ...[
              if (i > 0) const CutDivider(height: 30),
              LigneMembre(
                id: resa.passagerId,
                role: 'Passager',
                secours: resa.passagerEmail,
                detail: resa.voyageurs.isEmpty
                    ? pluriel(resa.places, 'place')
                    : resumeVoyageurs(resa.voyageurs),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (resa.aBord) EtiquetteABord(resa),
                  if (resa.active) BoutonEmbarquer(resa),
                ],
              ),
            ],
          ],
        );
      },
    ),
  );
}

/// « Faire monter », puis « Corriger » tant que quelqu'un manque.
class BoutonEmbarquer extends StatelessWidget {
  const BoutonEmbarquer(this.resa, {super.key});

  final Resa resa;

  @override
  Widget build(BuildContext context) {
    if (!resa.active || !resa.embarquementOuvert) {
      return const SizedBox.shrink();
    }
    if (!resa.aBord) {
      return PaperButton(
        label: 'Faire monter',
        icon: Icons.pin_outlined,
        onPressed: () => unawaited(embarquer(context, resa)),
      );
    }
    if (resa.nombreABord >= resa.places) return const SizedBox.shrink();
    return CutLink(
      label: 'Une personne de plus est montée',
      onTap: () => unawaited(_oneMore(context)),
    );
  }

  Future<void> _oneMore(BuildContext context) async {
    try {
      await EmbarquementService().corriger(
        resa: resa,
        presents: resa.nombreABord + 1,
      );
    } on FirebaseException {
      if (!context.mounted) return;
      annoncer(
        context,
        'L’enregistrement n’a pas abouti. Réessayez.',
        erreur: true,
      );
    }
  }
}

class _FeuilleEmbarquement extends StatefulWidget {
  const _FeuilleEmbarquement(this.resa);

  final Resa resa;

  @override
  State<_FeuilleEmbarquement> createState() => _FeuilleEmbarquementState();
}

class _FeuilleEmbarquementState extends State<_FeuilleEmbarquement> {
  final _code = TextEditingController();
  late int _present = widget.resa.places;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    if (_busy) return;
    if (_code.text.length < 4) {
      setState(() => _error = 'Saisissez les quatre chiffres du code.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    String problem;
    try {
      await EmbarquementService().embarquer(
        resa: widget.resa,
        code: _code.text,
        presents: _present,
      );
      if (mounted) Navigator.of(context).pop(_present);
      return;
    } on StateError catch (error) {
      problem = error.message;
    } on FirebaseException {
      problem = 'La vérification n’a pas abouti. Vérifiez votre connexion.';
    }
    if (!mounted) return;
    _code.clear();
    setState(() {
      _busy = false;
      _error = problem;
    });
  }

  @override
  Widget build(BuildContext context) => SuiviEspace(
    builder: (context, espace) {
      final resa = widget.resa;
      final name = espace.membre(resa.passagerId).nomOu('Passager');
      return CorpsFeuille(
        titre: name,
        texte:
            '${pluriel(resa.places, 'personne attendue', plusieurs: 'personnes attendues')}'
            '${resa.voyageurs.isEmpty ? '' : ' : ${resumeVoyageurs(resa.voyageurs)}'}. '
            'Demandez le code à quatre chiffres écrit sur le billet.',
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: const Text('Retour'),
          ),
          PaperButton(
            label: 'Valider le code',
            loading: _busy,
            onPressed: _busy ? null : _check,
          ),
        ],
        children: [
          if (resa.voyageurs.isNotEmpty) ...[
            ListeVoyageurs(resa),
            const SizedBox(height: 20),
          ],
          if (resa.places > 1) ...[
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Combien sont là ?',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
                PaperStepper(
                  label: 'personnes présentes',
                  value: _present,
                  max: resa.places,
                  onChanged: (value) {
                    if (!_busy) setState(() => _present = value);
                  },
                ),
              ],
            ),
            const SizedBox(height: 20),
          ],
          Center(
            child: PaperCode(
              controller: _code,
              length: 4,
              enabled: !_busy,
              label: 'Code d’embarquement du passager',
              onCompleted: _check,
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
