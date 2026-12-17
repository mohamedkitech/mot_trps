import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/base.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/controller/trajet_service.dart' show roleEstAdmin;
import 'package:trips/dashboard/profil/etats.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/champs.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';

Future<void> _ecrire(Map<String, dynamic> data) => Base.firestore
    .collection('users')
    .doc(TripsSession.instance.uid)
    .set(data, SetOptions(merge: true));

// -----------------------------------------------------------------------------
// Informations personnelles
// -----------------------------------------------------------------------------

/// Se lit d'abord, se modifie sur la même feuille.
class InformationsPersonnelles extends StatelessWidget {
  const InformationsPersonnelles({
    super.key,
    required this.modifie,
    required this.onModifier,
  });

  /// La feuille est ouverte en écriture.
  final bool modifie;
  final ValueChanged<bool> onModifier;

  @override
  Widget build(BuildContext context) => PaperSheet(
    seed: 17,
    padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? 20 : 30),
    child: AnimatedSize(
      duration: reduceMotion(context) ? Duration.zero : TripsDurations.medium,
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: modifie
          ? _Formulaire(onDone: () => onModifier(false))
          : _Lecture(onEdit: () => onModifier(true)),
    ),
  );
}

class _Lecture extends StatelessWidget {
  const _Lecture({required this.onEdit});

  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final session = TripsSession.instance;
    final profile = session.profile;
    String shown(String key) => texteOu(profile[key], 'Non renseigné');
    final birth = naissanceDe(profile['birthDate']);
    final bio = texteDe(profile['bio']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TitreBloc(
          'Informations personnelles',
          taille: 28,
          action: PaperButton(
            label: 'Modifier',
            icon: Icons.edit_outlined,
            tone: PaperTone.sage,
            onPressed: onEdit,
          ),
        ),
        const SizedBox(height: 18),
        Text(
          bio.isEmpty
              ? 'Dites en deux phrases qui vous êtes et comment vous aimez '
                    'voyager. C’est la première chose qu’on lit avant de '
                    'partir avec vous.'
              : insecable('« $bio »'),
          style: TextStyle(
            color: bio.isEmpty ? TripsColors.muted : TripsColors.ink,
            fontSize: 18,
            height: 1.5,
          ),
        ),
        const CutDivider(height: 38),
        Grille(
          min: 230,
          max: 2,
          gap: 4,
          children: [
            Donnee(
              label: 'Nom complet',
              valeur: session.name,
              icone: Icons.person_outline_rounded,
            ),
            Donnee(
              label: 'Ville de résidence',
              valeur: shown('city'),
              icone: Icons.place_outlined,
            ),
            Donnee(
              label: 'Date de naissance',
              valeur: birth != null ? dateLongue(birth) : shown('birthDate'),
              icone: Icons.cake_outlined,
            ),
            Donnee(
              label: 'Genre',
              valeur: shown('gender'),
              icone: Icons.people_outline_rounded,
            ),
            Donnee(
              label: 'Langues parlées',
              valeur: shown('language'),
              icone: Icons.translate_rounded,
            ),
            Donnee(
              label: 'Téléphone',
              valeur: session.phone.isEmpty ? 'Non renseigné' : session.phone,
              icone: Icons.phone_outlined,
            ),
            Donnee(
              label: 'E-mail',
              valeur: session.email.isEmpty ? 'Non renseigné' : session.email,
              icone: Icons.mail_outline_rounded,
            ),
          ],
        ),
      ],
    );
  }
}

class _Formulaire extends StatefulWidget {
  const _Formulaire({required this.onDone});

  final VoidCallback onDone;

  @override
  State<_Formulaire> createState() => _FormulaireState();
}

class _FormulaireState extends State<_Formulaire> {
  static const _genders = ['Femme', 'Homme', 'Autre'];

  final _form = GlobalKey<FormState>();
  final _profile = TripsSession.instance.profile;
  late final _name = TextEditingController(text: TripsSession.instance.name);
  late final _city = TextEditingController(text: texteDe(_profile['city']));
  late final _language = TextEditingController(
    text: texteDe(_profile['language']),
  );
  late final _bio = TextEditingController(text: texteDe(_profile['bio']));
  late String _gender = texteDe(_profile['gender']);
  late DateTime? _birth = naissanceDe(_profile['birthDate']);
  bool _birthChanged = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final field in [_name, _city, _language, _bio]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final name = _name.text.trim();
    try {
      await _ecrire({
        'name': name,
        'city': _city.text.trim(),
        'gender': _gender,
        'language': _language.text.trim(),
        'bio': _bio.text.trim(),
        // Une date ancienne écrite en toutes lettres reste telle quelle.
        if (_birthChanged)
          'birthDate': _birth == null ? '' : dateChiffres(_birth),
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Enregistrement impossible : ${raisonDe(error)}';
      });
      return;
    }
    // Le nom du compte suit celui du profil ; le profil fait foi.
    final user = TripsSession.instance.user;
    if (user != null && user.displayName != name) {
      unawaited(user.updateDisplayName(name).catchError((Object _) {}));
    }
    if (!mounted) return;
    annoncer(context, 'Votre profil est à jour.');
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.dateOnly(DateTime.now());
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const TitreBloc('Modifier mes informations', taille: 28),
          const SizedBox(height: 22),
          TextFormField(
            controller: _name,
            enabled: !_saving,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Nom complet',
              helperText: 'Le même que sur votre pièce d’identité.',
            ),
            validator: (value) =>
                (value ?? '').trim().length < 2 ? 'Indiquez votre nom.' : null,
          ),
          const SizedBox(height: 18),
          TextFormField(
            controller: _bio,
            enabled: !_saving,
            minLines: 3,
            maxLines: 6,
            maxLength: 400,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Votre présentation',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 14),
          _pair(
            TextFormField(
              controller: _city,
              enabled: !_saving,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Ville de résidence',
              ),
            ),
            TextFormField(
              controller: _language,
              enabled: !_saving,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Langues parlées'),
            ),
          ),
          const SizedBox(height: 18),
          _pair(
            PaperDate(
              label: 'Date de naissance',
              value: _birth,
              icon: Icons.cake_outlined,
              help: 'Votre date de naissance',
              hint: texteOu(_profile['birthDate'], 'À choisir'),
              first: DateTime(today.year - 100),
              last: today,
              initial: DateTime(today.year - 25),
              onChanged: _saving
                  ? null
                  : (value) => setState(() {
                      _birth = value;
                      _birthChanged = true;
                    }),
              onClear: () => setState(() {
                _birth = null;
                _birthChanged = true;
              }),
            ),
            PaperSelect<String>(
              label: 'Genre',
              value: _gender,
              items: [
                for (final gender in _genders) (gender, gender),
                if (_gender.isNotEmpty && !_genders.contains(_gender))
                  (_gender, _gender),
                ('', 'Ne pas préciser'),
              ],
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _gender = value),
            ),
          ),
          if (_error case final error?) ...[
            const SizedBox(height: 20),
            NoteScotchee(texte: error, ton: NoteTon.alerte, ruban: false),
          ],
          const SizedBox(height: 28),
          Wrap(
            spacing: 14,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              PaperButton(
                label: 'Enregistrer',
                loading: _saving,
                onPressed: _save,
              ),
              TextButton(
                onPressed: _saving ? null : widget.onDone,
                child: const Text('Annuler'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _pair(Widget first, Widget second) => DeuxColonnes(
    gauche: first,
    droite: second,
    flexGauche: 1,
    flexDroite: 1,
    sous: 480,
    gap: 18,
  );
}

// -----------------------------------------------------------------------------
// Préférences
// -----------------------------------------------------------------------------

/// Chaque bascule s'enregistre aussitôt.
class PreferencesVoyage extends StatefulWidget {
  const PreferencesVoyage({super.key});

  @override
  State<PreferencesVoyage> createState() => _PreferencesVoyageState();
}

class _PreferencesVoyageState extends State<PreferencesVoyage> {
  /// Les champs enregistrés et la valeur qui allume la bascule. « Sans fumée »
  /// est vrai quand fumer n'est pas permis.
  static const _choices = [
    ('smokingAllowed', false, 'Voyage sans fumée', Icons.smoke_free_rounded),
    ('musicAllowed', true, 'Musique à bord', Icons.music_note_outlined),
    ('likesChatting', true, 'J’aime discuter', Icons.chat_bubble_outline),
    ('petsAccepted', true, 'Animaux acceptés', Icons.pets_outlined),
    ('luggageAccepted', true, 'Bagages acceptés', Icons.luggage_outlined),
  ];

  /// Ce qu'on vient de toucher, affiché avant la réponse de la base.
  final _pending = <String, bool>{};

  Future<void> _set(String key, bool stored) async {
    setState(() => _pending[key] = stored);
    try {
      await _ecrire({
        'preferences': {key: stored},
      });
    } catch (error) {
      if (!mounted) return;
      annoncer(
        context,
        'Préférence non enregistrée : ${raisonDe(error)}',
        erreur: true,
      );
    }
    if (mounted) setState(() => _pending.remove(key));
  }

  @override
  Widget build(BuildContext context) {
    final stored = carteDe(TripsSession.instance.profile['preferences']);
    return PaperSheet(
      seed: 31,
      color: TripsColors.sageMist,
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? 20 : 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const TitreBloc(
            'En voyage',
            taille: 28,
            texte: 'Ce que vous aimez, au volant comme en passager.',
          ),
          const SizedBox(height: 12),
          for (final (key, on, label, icon) in _choices)
            PaperToggle(
              label: label,
              icon: icon,
              value: (_pending[key] ?? stored[key]) == on,
              onChanged: (value) => unawaited(_set(key, value == on)),
            ),
        ],
      ),
    );
  }
}

/// Les rôles imprimés sur la carte.
List<(String, IconData)> rolesDe(Map<String, dynamic> profile) {
  final role = texteDe(profile['role']).toLowerCase();
  return [
    if (roleEstAdmin(profile['role']))
      ('Administration', Icons.shield_outlined)
    else ...[
      if (role != 'passager') ('Conducteur', Icons.directions_car_outlined),
      if (role != 'conducteur')
        ('Passager', Icons.airline_seat_recline_normal_outlined),
    ],
  ];
}
