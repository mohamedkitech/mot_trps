import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/connexion/acces.dart';
import 'package:trips/connexion/scene_acces.dart';
import 'package:trips/controller/apres_connexion.dart';
import 'package:trips/controller/auth.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/champs.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';

class LoginData {
  const LoginData({required this.email, required this.password});

  final String email;
  final String password;
}

/// Ce que l'inscription transmet à la page de connexion.
class ApresInscription {
  const ApresInscription(this.email);

  final String email;
}

/// La connexion, en deux temps : e-mail et mot de passe, puis code par SMS.
/// Dans le décor, la voiture attend que la barrière se lève.
class Login extends StatefulWidget {
  const Login({
    super.key,
    this.onLogin,
    this.onForgotPassword,
    this.onCreateAccount,
  });

  final Future<void> Function(LoginData data)? onLogin;
  final Future<void> Function(String email)? onForgotPassword;
  final VoidCallback? onCreateAccount;

  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  static const _attenteRenvoi = 30;

  final _formKey = GlobalKey<FormState>();
  final _emailKey = GlobalKey<FormFieldState<String>>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  final _scroll = ScrollController();
  late final _auth = AuthService();

  PhoneOtpSession? _phone;
  bool _visible = false;
  bool _busy = false;
  bool _sendingReset = false;
  bool _open = false;
  int _refusals = 0;
  String? _error;
  String? _notice;
  Timer? _clock;
  int _wait = 0;

  @override
  void initState() {
    super.initState();
    _email.addListener(_refresh);
    _password.addListener(_refresh);
  }

  bool _arrivee = false;

  /// Au retour de l'inscription : l'e-mail est déjà saisi, il ne reste que le
  /// mot de passe.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_arrivee) return;
    _arrivee = true;
    if (ModalRoute.of(context)?.settings.arguments case ApresInscription(
      :final email,
    )) {
      _email.text = email;
      _notice =
          'Votre compte est créé. Connectez-vous avec votre mot de passe '
          'pour continuer.';
    }
  }

  @override
  void dispose() {
    _clock?.cancel();
    _email.dispose();
    _password.dispose();
    _code.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _refresh() => setState(() {});

  /// Le feu passe à l'orange quand il ne manque plus rien.
  int get _light =>
      _phone != null ||
          (emailValide.hasMatch(_email.text.trim()) &&
              _password.text.isNotEmpty)
      ? 1
      : 0;

  void _refuse(String message) {
    if (!mounted) return;
    setState(() {
      _error = message;
      _notice = null;
      _refusals++;
    });
  }

  /// Exécute une étape et traduit ses erreurs.
  Future<void> _run(Future<void> Function() step) async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      await step();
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
      _refuse('La connexion a échoué : $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      setState(() => _refusals++);
      return;
    }
    final data = LoginData(email: _email.text.trim(), password: _password.text);
    await _run(() async {
      if (widget.onLogin case final signIn?) {
        await signIn(data);
        return;
      }
      final login = await _auth.login(
        email: data.email,
        password: data.password,
      );
      await _sendCode(login.phoneNumber);
    });
  }

  Future<void> _sendCode(String phone) async {
    final session = await _auth.sendPhoneCode(
      phoneNumber: phone,
      onAutoVerified: (role) => unawaited(_enter(role)),
    );
    if (!mounted || session.automaticallyVerified) return;
    setState(() {
      _phone = session;
      _code.clear();
      _wait = _attenteRenvoi;
    });
    _clock?.cancel();
    _clock = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _wait <= 1) timer.cancel();
      if (mounted) setState(() => _wait--);
    });
  }

  Future<void> _verify() async {
    final session = _phone;
    if (session == null) return;
    if (_code.text.length < 6) {
      _refuse('Le code compte six chiffres.');
      return;
    }
    await _run(() async {
      final role = await _auth.verifyPhoneCode(
        session: session,
        smsCode: _code.text,
      );
      await _enter(role);
    });
    if (mounted && !_open) _code.clear();
  }

  /// La barrière se lève, la voiture passe, l'espace s'ouvre.
  Future<void> _enter(String role) async {
    if (!mounted || _open) return;
    setState(() {
      _open = true;
      _error = null;
    });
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
    if (mounted) ouvrirEspace(context, role);
  }

  Future<void> _changeAccount() async {
    await _run(() async {
      await _auth.signOut();
      if (!mounted) return;
      _clock?.cancel();
      setState(() {
        _phone = null;
        _code.clear();
      });
    });
  }

  Future<void> _resetPassword() async {
    if (!(_emailKey.currentState?.validate() ?? false)) return;
    setState(() => _sendingReset = true);
    await _run(() async {
      final email = _email.text.trim();
      if (widget.onForgotPassword case final reset?) {
        await reset(email);
      } else {
        await _auth.sendPasswordResetEmail(email);
      }
      if (mounted) {
        setState(
          () => _notice =
              'Si un compte existe pour $email, un lien vient d’être envoyé. '
              'Pensez à regarder dans les courriers indésirables.',
        );
      }
    });
    if (mounted) setState(() => _sendingReset = false);
  }

  void _signup() {
    if (widget.onCreateAccount case final create?) return create();
    unawaited(Navigator.of(context).pushReplacementNamed('/inscription'));
  }

  @override
  Widget build(BuildContext context) {
    return PageAcces(
      controller: _scroll,
      barriere: true,
      etape: _light,
      ouvert: _open,
      refus: _refusals,
      titre: 'Bon retour.',
      texte: switch (ApresConnexion.enAttente) {
        RechercheInterrompue(:final recherche)
            when recherche.resume.isNotEmpty =>
          'Votre trajet ${recherche.resume} vous attend de l’autre côté de la '
              'barrière.',
        AnnonceEnAttente() =>
          'Votre annonce vous attend de l’autre côté de la barrière.',
        _ => 'Connectez-vous, et la barrière se lève.',
      },
      child: AnimatedSize(
        duration: TripsDurations.medium,
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: AnimatedSwitcher(
          duration: TripsDurations.medium,
          child: _phone == null
              ? KeyedSubtree(
                  key: const ValueKey('compte'),
                  child: _buildAccount(),
                )
              : KeyedSubtree(
                  key: const ValueKey('code'),
                  child: _buildCode(_phone!),
                ),
        ),
      ),
    );
  }

  List<Widget> _messages() => [
    if (_error case final error?) ...[
      const SizedBox(height: 16),
      NoteScotchee(
        ton: NoteTon.alerte,
        icone: Icons.front_hand_outlined,
        ruban: false,
        texte: error,
      ),
    ],
    if (_notice case final notice?) ...[
      const SizedBox(height: 16),
      NoteScotchee(
        icone: Icons.mark_email_read_outlined,
        ruban: false,
        texte: notice,
      ),
    ],
  ];

  Widget _buildAccount() => Form(
    key: _formKey,
    child: AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Se connecter', style: TripsType.display(36)),
          const SizedBox(height: 24),
          TextFormField(
            key: _emailKey,
            controller: _email,
            enabled: !_busy,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autocorrect: false,
            autofillHints: const [AutofillHints.username, AutofillHints.email],
            validator: validerEmail,
            decoration: const InputDecoration(
              labelText: 'Adresse e-mail',
              hintText: 'vous@exemple.ci',
              prefixIcon: Icon(Icons.mail_outline_rounded, size: 21),
            ),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _password,
            enabled: !_busy,
            obscureText: !_visible,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.password],
            onFieldSubmitted: (_) => _submit(),
            validator: (value) =>
                (value ?? '').isEmpty ? 'Entrez votre mot de passe.' : null,
            decoration: InputDecoration(
              labelText: 'Mot de passe',
              prefixIcon: const Icon(Icons.lock_outline_rounded, size: 21),
              suffixIcon: OeilMotDePasse(
                visible: _visible,
                onChanged: (value) => setState(() => _visible = value),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerRight,
            child: _sendingReset
                ? const PaperLoader(width: 64)
                : CutLink(
                    label: 'Mot de passe oublié ?',
                    onTap: _resetPassword,
                  ),
          ),
          ..._messages(),
          const SizedBox(height: 20),
          PaperButton(
            label: 'Se connecter',
            large: true,
            expanded: true,
            loading: _busy && !_sendingReset,
            onPressed: _submit,
          ),
          const CutDivider(height: 52),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              const Text(
                'Pas encore de compte ?',
                style: TextStyle(color: TripsColors.inkSoft, fontSize: 16),
              ),
              CutLink(
                label: 'Créer un compte',
                size: 16,
                weight: FontWeight.w800,
                color: TripsColors.tomatoDark,
                onTap: _signup,
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _buildCode(PhoneOtpSession session) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Un code, et c’est ouvert', style: TripsType.display(36)),
      const SizedBox(height: 12),
      Text(
        'Il vient de partir par SMS au ${_masked(session.phoneNumber)}.',
        style: const TextStyle(
          color: TripsColors.inkSoft,
          fontSize: 16.5,
          height: 1.45,
        ),
      ),
      const SizedBox(height: 26),
      Center(
        child: PaperCode(
          controller: _code,
          enabled: !_busy && !_open,
          onCompleted: _verify,
        ),
      ),
      ..._messages(),
      const SizedBox(height: 26),
      PaperButton(
        label: 'Vérifier le code',
        large: true,
        expanded: true,
        loading: _busy || _open,
        onPressed: _verify,
      ),
      const SizedBox(height: 22),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 18,
        runSpacing: 10,
        children: [
          CutLink(
            label: 'Changer de compte',
            icon: Icons.arrow_back_rounded,
            onTap: _changeAccount,
          ),
          if (_wait > 0)
            Text(
              'Nouveau code possible dans $_wait s',
              style: const TextStyle(color: TripsColors.muted, fontSize: 15),
            )
          else
            CutLink(
              label: 'Renvoyer le code',
              onTap: () => _run(() => _sendCode(session.phoneNumber)),
            ),
        ],
      ),
    ],
  );

  /// « +225 •• •• •• 03 04 » : assez pour se reconnaître, pas plus.
  static String _masked(String phone) {
    if (phone.length < 6) return phone;
    final end = phone.substring(phone.length - 4);
    return '•• •• ${end.substring(0, 2)} ${end.substring(2)}';
  }
}
