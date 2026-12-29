import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/connexion/acces.dart';
import 'package:trips/connexion/login.dart' show ApresInscription;
import 'package:trips/connexion/scene_acces.dart';
import 'package:trips/controller/auth.dart';
import 'package:trips/controller/formats.dart' show dateChiffres;
import 'package:trips/controller/mesure.dart';
import 'package:trips/controller/modeles.dart' show dateDeChiffres;
import 'package:trips/controller/verification_service.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/champs.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';

class SignupData {
  const SignupData({
    required this.fullName,
    required this.birth,
    required this.phone,
    required this.email,
    required this.password,
  });

  final String fullName;
  final DateTime birth;
  final String phone;
  final String email;
  final String password;
}

/// L'inscription. Chaque réponse charge un bagage sur la voiture ; quand tout
/// y est, elle part.
class SignupPage extends StatefulWidget {
  const SignupPage({super.key, this.onCreateAccount, this.onSignIn});

  final Future<void> Function(SignupData data)? onCreateAccount;
  final VoidCallback? onSignIn;

  @override
  State<SignupPage> createState() => _SignupPageState();
}

class _SignupPageState extends State<SignupPage> {
  late final _auth = AuthService();
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _birth = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _scroll = ScrollController();

  bool _accepted = false;
  bool _askTerms = false;
  bool _visible = false;
  bool _busy = false;
  bool _open = false;
  int _refusals = 0;
  String? _error;

  List<TextEditingController> get _fields => [
    _name,
    _birth,
    _phone,
    _email,
    _password,
  ];

  @override
  void initState() {
    super.initState();
    for (final field in _fields) {
      field.addListener(_refresh);
    }
  }

  @override
  void dispose() {
    for (final field in _fields) {
      field.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  void _refresh() => setState(() {});

  static String? _validName(String? value) =>
      (value?.trim() ?? '').length < 2 ? 'Entrez votre nom.' : null;

  /// La date écrite, si elle est complète et plausible.
  static DateTime? _birthOf(String? value) {
    final text = value?.trim() ?? '';
    final date = text.length == 10 ? dateDeChiffres(text) : null;
    final now = DateTime.now();
    return date == null || date.year < now.year - 120 || date.isAfter(now)
        ? null
        : date;
  }

  static bool _minor(DateTime birth) =>
      !VerificationService.estMajeur(birth, DateTime.now());

  static String? _validBirth(String? value) {
    if ((value?.trim() ?? '').length < 10) {
      return 'Écrivez votre date de naissance : JJ/MM/AAAA.';
    }
    final birth = _birthOf(value);
    if (birth == null) return 'Cette date n’existe pas.';
    return _minor(birth)
        ? 'Vous devez avoir 18 ans ou plus pour vous inscrire.'
        : null;
  }

  Future<void> _pickBirth() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _birthOf(_birth.text) ?? DateTime(today.year - 25),
      firstDate: DateTime(today.year - 120),
      lastDate: today,
      initialDatePickerMode: DatePickerMode.year,
      helpText: 'Votre date de naissance',
      cancelText: 'Annuler',
      confirmText: 'Choisir',
    );
    if (picked != null && mounted) _birth.text = dateChiffres(picked);
  }

  static String? _validPhone(String? value) =>
      (value ?? '').replaceAll(RegExp(r'\D'), '').length < 8
      ? 'Entrez un numéro de téléphone complet.'
      : null;

  static String? _validPassword(String? value) =>
      (value ?? '').length < 8 ? 'Huit caractères au minimum.' : null;

  int get _bags => [
    _validName(_name.text),
    _validBirth(_birth.text),
    _validPhone(_phone.text),
    validerEmail(_email.text),
    _validPassword(_password.text),
  ].where((error) => error == null).length;

  void _refuse(String message) {
    if (!mounted) return;
    setState(() {
      _error = message;
      _refusals++;
    });
  }

  Future<void> _submit() async {
    if (_busy || _open) return;
    FocusScope.of(context).unfocus();
    final valid = _formKey.currentState?.validate() ?? false;
    setState(() {
      _askTerms = !_accepted;
      _error = null;
    });
    final birth = _birthOf(_birth.text);
    if (birth != null && _minor(birth)) return _refuse(AuthService.refusMineur);
    if (!valid || !_accepted || birth == null) return;
    setState(() => _busy = true);
    try {
      final data = SignupData(
        fullName: _name.text.trim(),
        birth: birth,
        phone: _phone.text.trim(),
        email: _email.text.trim(),
        password: _password.text,
      );
      if (widget.onCreateAccount case final create?) {
        await create(data);
      } else {
        final role = await _auth.signup(
          name: data.fullName,
          numero: normalizePhoneNumber(data.phone),
          email: data.email,
          password: data.password,
          naissance: data.birth,
        );
        mesurer('inscription_reussie', {'role': role});
        // Firebase connecte le compte qu'il vient de créer : on le déconnecte
        // pour que la personne passe par la page de connexion.
        await _auth.signOut();
        await _leave(data.email);
      }
    } on FirebaseAuthException catch (error) {
      _refuse(messageAuth(error));
    } on FirebaseException catch (error) {
      _refuse(
        'Le service ne répond pas (${error.message ?? error.code}). '
        'Réessayez dans un instant.',
      );
    } on StateError catch (error) {
      _refuse(error.message);
    } on Object catch (error) {
      _refuse('Le compte n’a pas pu être créé : $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Le compte est créé : direction la page de connexion, l'e-mail déjà saisi.
  Future<void> _leave(String email) async {
    if (!mounted) return;
    setState(() => _open = true);
    if (!reduceMotion(context)) {
      if (_scroll.hasClients) {
        unawaited(
          _scroll.animateTo(
            0,
            duration: TripsDurations.medium,
            curve: Curves.easeOutCubic,
          ),
        );
      }
      await Future<void>.delayed(SceneAcces.depart);
    }
    if (!mounted) return;
    unawaited(
      Navigator.of(context).pushNamedAndRemoveUntil(
        '/connexion',
        (route) => false,
        arguments: ApresInscription(email),
      ),
    );
  }

  void _signIn() {
    if (widget.onSignIn case final signIn?) return signIn();
    unawaited(Navigator.of(context).pushReplacementNamed('/connexion'));
  }

  void _read(String route) => unawaited(Navigator.of(context).pushNamed(route));

  @override
  Widget build(BuildContext context) {
    const body = TextStyle(
      color: TripsColors.inkSoft,
      fontSize: 15.5,
      height: 1.5,
    );
    return PageAcces(
      controller: _scroll,
      barriere: false,
      etape: _bags,
      ouvert: _open,
      refus: _refusals,
      titre: 'Montez à bord.',
      texte: 'Cinq réponses, cinq bagages sur le toit, et vous partez.',
      child: Form(
        key: _formKey,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Créer un compte', style: TripsType.display(36)),
              const SizedBox(height: 24),
              TextFormField(
                controller: _name,
                enabled: !_busy,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.name],
                validator: _validName,
                decoration: const InputDecoration(
                  labelText: 'Nom et prénom',
                  hintText: 'Awa Koné',
                  prefixIcon: Icon(Icons.badge_outlined, size: 21),
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _birth,
                enabled: !_busy,
                keyboardType: TextInputType.datetime,
                textInputAction: TextInputAction.next,
                inputFormatters: const [FormatDate()],
                validator: _validBirth,
                decoration: InputDecoration(
                  labelText: 'Date de naissance',
                  hintText: 'JJ/MM/AAAA',
                  helperText: 'Vous devez avoir 18 ans ou plus.',
                  errorMaxLines: 2,
                  prefixIcon: const Icon(Icons.cake_outlined, size: 21),
                  suffixIcon: IconButton(
                    tooltip: 'Choisir sur le calendrier',
                    onPressed: _busy ? null : _pickBirth,
                    icon: const Icon(Icons.calendar_today_outlined, size: 20),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _phone,
                enabled: !_busy,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.telephoneNumber],
                validator: _validPhone,
                decoration: const InputDecoration(
                  labelText: 'Téléphone',
                  hintText: '07 00 00 00 00',
                  prefixText: '+225 ',
                  helperText: 'Un code y sera envoyé à chaque connexion.',
                  prefixIcon: Icon(Icons.phone_outlined, size: 21),
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _email,
                enabled: !_busy,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autocorrect: false,
                autofillHints: const [AutofillHints.email],
                validator: validerEmail,
                decoration: const InputDecoration(
                  labelText: 'Adresse e-mail',
                  hintText: 'vous@exemple.ci',
                  prefixIcon: Icon(Icons.mail_outline_rounded, size: 21),
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _password,
                enabled: !_busy,
                obscureText: !_visible,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.newPassword],
                onFieldSubmitted: (_) => _submit(),
                validator: _validPassword,
                decoration: InputDecoration(
                  labelText: 'Mot de passe',
                  hintText: '8 caractères minimum',
                  prefixIcon: const Icon(Icons.lock_outline_rounded, size: 21),
                  suffixIcon: OeilMotDePasse(
                    visible: _visible,
                    onChanged: (value) => setState(() => _visible = value),
                  ),
                ),
              ),
              _Solidite(_password.text),
              const SizedBox(height: 12),
              PaperCheck(
                value: _accepted,
                error: _askTerms && !_accepted,
                label: 'Accepter les conditions et la confidentialité',
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _accepted = value),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text('J’accepte les ', style: body),
                    CutLink(
                      label: 'conditions d’utilisation',
                      size: 15.5,
                      onTap: () => _read('/condition'),
                    ),
                    const Text(' et la ', style: body),
                    CutLink(
                      label: 'politique de confidentialité',
                      size: 15.5,
                      onTap: () => _read('/politique'),
                    ),
                    const Text('.', style: body),
                  ],
                ),
              ),
              if (_askTerms && !_accepted)
                const Padding(
                  padding: EdgeInsets.only(left: 47, top: 4),
                  child: Text(
                    'Cochez cette case pour créer votre compte.',
                    style: TextStyle(
                      color: TripsColors.danger,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              if (_error case final error?) ...[
                const SizedBox(height: 16),
                NoteScotchee(
                  ton: NoteTon.alerte,
                  icone: Icons.error_outline_rounded,
                  ruban: false,
                  texte: error,
                ),
              ],
              const SizedBox(height: 22),
              PaperButton(
                label: 'Créer mon compte',
                large: true,
                expanded: true,
                loading: _busy || _open,
                onPressed: _submit,
              ),
              const CutDivider(height: 46),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  const Text(
                    'Déjà un compte ?',
                    style: TextStyle(color: TripsColors.inkSoft, fontSize: 16),
                  ),
                  CutLink(
                    label: 'Se connecter',
                    size: 16,
                    weight: FontWeight.w800,
                    color: TripsColors.tomatoDark,
                    onTap: _signIn,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Solidité du mot de passe, dite en un mot.
class _Solidite extends StatelessWidget {
  const _Solidite(this.password);

  final String password;

  int get _score => [
    password.length >= 8,
    password.length >= 12,
    RegExp(r'\d').hasMatch(password) && RegExp(r'[a-zA-Z]').hasMatch(password),
    RegExp(r'[^a-zA-Z0-9]').hasMatch(password) ||
        (RegExp('[a-z]').hasMatch(password) &&
            RegExp('[A-Z]').hasMatch(password)),
  ].where((check) => check).length;

  @override
  Widget build(BuildContext context) {
    final score = password.length < 8 ? 0 : _score;
    const words = ['trop court', 'faible', 'correct', 'bon', 'solide'];
    return AnimatedSize(
      duration: TripsDurations.medium,
      curve: Curves.easeOutCubic,
      child: password.isEmpty
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                children: [
                  for (var i = 0; i < 4; i++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: AnimatedContainer(
                          duration: TripsDurations.medium,
                          height: 7,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(1.5),
                            color: i < score
                                ? (score < 2
                                      ? TripsColors.tomato
                                      : TripsColors.sageMid)
                                : TripsColors.line,
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 78,
                    child: Text(
                      words[score],
                      textAlign: TextAlign.end,
                      style: const TextStyle(
                        color: TripsColors.inkSoft,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
