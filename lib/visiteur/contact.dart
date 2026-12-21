import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/papier/scenes.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/navigation.dart';
import 'package:url_launcher/url_launcher.dart';

const adresseAssistance = 'support@trips.ci';

/// Numéro du service client. Tant qu'il est vide, aucun numéro n'est affiché.
const _telephone = '';

const _sujets = [
  ('Réservation', Icons.confirmation_number_outlined),
  ('Annulation', Icons.event_busy_outlined),
  ('Paiement', Icons.payments_outlined),
  ('Compte utilisateur', Icons.person_outline_rounded),
  ('Vérification du compte conducteur', Icons.badge_outlined),
  ('Publication de trajet', Icons.add_road_rounded),
  (_signalement, Icons.flag_outlined),
  ('Objet perdu', Icons.backpack_outlined),
  ('Assistance technique', Icons.build_outlined),
  ('Autre', Icons.more_horiz_rounded),
];

const _signalement = 'Signalement d’utilisateur';

/// L'espace est codé « %20 » : beaucoup de messageries afficheraient un « + ».
Uri courriel(String sujet, String corps) => Uri.parse(
  'mailto:$adresseAssistance?subject=${Uri.encodeComponent(sujet)}'
  '&body=${Uri.encodeComponent(corps)}',
);

class Contact extends StatefulWidget {
  const Contact({super.key});

  @override
  State<Contact> createState() => _ContactState();
}

class _ContactState extends State<Contact> with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _formSection = GlobalKey();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _message = TextEditingController();
  late final _flight = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  String? _subject;
  bool _subjectMissing = false;
  bool _opened = false;

  @override
  void initState() {
    super.initState();
    TripsSession.instance.addListener(_prefill);
    _prefill();
  }

  @override
  void dispose() {
    TripsSession.instance.removeListener(_prefill);
    _flight.dispose();
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _message.dispose();
    super.dispose();
  }

  /// Une personne connectée n'a pas à redonner ce que YaPlace sait déjà.
  void _prefill() {
    final session = TripsSession.instance;
    if (!session.signedIn || !session.loaded) return;
    if (_name.text.isEmpty) _name.text = session.name;
    if (_email.text.isEmpty) _email.text = session.email;
    if (_phone.text.isEmpty) _phone.text = session.phone;
  }

  Future<bool> _launch(Uri uri) async {
    var opened = false;
    try {
      opened = await launchUrl(uri);
    } catch (_) {
      // Aucune application associée : le message ci-dessous suffit.
    }
    if (!opened && mounted) {
      annoncer(
        context,
        'Aucune messagerie ne s’est ouverte. Écrivez-nous à '
        '$adresseAssistance.',
        erreur: true,
      );
    }
    return opened;
  }

  Future<void> _send() async {
    final complete = _formKey.currentState?.validate() ?? _opened;
    setState(() => _subjectMissing = _subject == null);
    if (!complete || _subject == null) return;
    final phone = _phone.text.trim();
    final opened = await _launch(
      courriel(
        _subject!,
        [
          _message.text.trim(),
          '',
          '—',
          'Nom : ${_name.text.trim()}',
          'E-mail : ${_email.text.trim()}',
          if (phone.isNotEmpty) 'Téléphone : $phone',
        ].join('\n'),
      ),
    );
    if (!opened || !mounted) return;
    setState(() => _opened = true);
    if (reduceMotion(context)) {
      _flight.value = 1;
    } else {
      _flight.forward(from: 0);
    }
  }

  void _restart() {
    _message.clear();
    _flight.reset();
    setState(() {
      _subject = null;
      _subjectMissing = false;
      _opened = false;
    });
  }

  void _report() {
    setState(() {
      _opened = false;
      _subject = _signalement;
      _subjectMissing = false;
    });
    final target = _formSection.currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      duration: reduceMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 600),
      curve: Curves.easeInOutCubic,
    );
  }

  Future<void> _copy() async {
    await Clipboard.setData(const ClipboardData(text: adresseAssistance));
    if (mounted) annoncer(context, 'Adresse copiée.');
  }

  @override
  Widget build(BuildContext context) => PagePapier(
    route: '/contact',
    nom: 'Contact',
    publique: true,
    espace: 64,
    entete: const EnTetePage(
      titre: 'Un mot à nous glisser ?',
      texte:
          'Une réservation, un paiement, un objet oublié sur la banquette : '
          'écrivez à l’équipe YaPlace.',
      decor: Decor.contact,
    ),
    children: [
      KeyedSubtree(
        key: _formSection,
        child: DeuxColonnes(
          gauche: GrandeFeuille(
            tape: true,
            child: _opened ? _buildSent() : _buildForm(),
          ),
          droite: _buildAside(),
        ),
      ),
      const _Questions(),
    ],
  );

  Widget _buildForm() => Form(
    key: _formKey,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TitreBloc('De quoi s’agit-il ?'),
        const SizedBox(height: 18),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (label, icon) in _sujets)
              PaperChoice(
                label: label,
                icon: icon,
                selected: _subject == label,
                onTap: () => setState(() {
                  _subject = label;
                  _subjectMissing = false;
                }),
              ),
          ],
        ),
        if (_subjectMissing)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              'Choisissez un sujet.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 13.5,
              ),
            ),
          ),
        const SizedBox(height: 30),
        Grille(
          min: 240,
          gap: 16,
          max: 2,
          children: [
            TextFormField(
              controller: _name,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.name],
              validator: (value) =>
                  (value ?? '').trim().length < 2 ? 'Entrez votre nom.' : null,
              decoration: const InputDecoration(
                labelText: 'Votre nom',
                prefixIcon: Icon(Icons.person_outline_rounded, size: 21),
              ),
            ),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              validator: (value) =>
                  RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                      .hasMatch((value ?? '').trim())
                  ? null
                  : 'Entrez une adresse e-mail valide.',
              decoration: const InputDecoration(
                labelText: 'Votre adresse e-mail',
                hintText: 'vous@exemple.ci',
                prefixIcon: Icon(Icons.mail_outline_rounded, size: 21),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.telephoneNumber],
          decoration: const InputDecoration(
            labelText: 'Votre téléphone (facultatif)',
            hintText: '+225 07 00 00 00 00',
            prefixIcon: Icon(Icons.phone_outlined, size: 21),
          ),
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _message,
          minLines: 5,
          maxLines: 10,
          maxLength: 1200,
          validator: (value) => (value ?? '').trim().length < 10
              ? 'Racontez-nous en quelques mots, 10 caractères au moins.'
              : null,
          decoration: const InputDecoration(
            labelText: 'Votre message',
            hintText: 'La date du trajet et les villes nous aident beaucoup.',
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 20,
          runSpacing: 14,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            PaperButton(
              label: 'Préparer l’e-mail',
              icon: Icons.send_rounded,
              large: true,
              onPressed: _send,
            ),
            const SizedBox(
              width: 290,
              child: Text(
                'Votre messagerie s’ouvre avec le message déjà écrit. Il ne '
                'reste qu’à l’envoyer.',
                style: TextStyle(color: TripsColors.inkSoft, fontSize: 14),
              ),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _buildSent() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        height: 190,
        width: double.infinity,
        child: ClipRect(child: CustomPaint(painter: _Flight(_flight))),
      ),
      const SizedBox(height: 20),
      const TitreBloc(
        'Votre messagerie est ouverte',
        texte:
            'Appuyez sur « Envoyer » dans votre messagerie : votre message '
            'partira à ce moment-là, et la réponse arrivera dans votre boîte.',
      ),
      const SizedBox(height: 24),
      Wrap(
        spacing: 20,
        runSpacing: 14,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          PaperButton(
            label: 'Rouvrir l’e-mail',
            tone: PaperTone.sage,
            onPressed: _send,
          ),
          CutLink(label: 'Écrire autre chose', onTap: _restart),
        ],
      ),
    ],
  );

  Widget _buildAside() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _Enveloppe(
        onWrite: () => _launch(Uri(scheme: 'mailto', path: adresseAssistance)),
        onCopy: _copy,
      ),
      if (_telephone.isNotEmpty) ...[
        const SizedBox(height: 26),
        PaperSheet(
          seed: 14,
          onTap: () =>
              _launch(Uri(scheme: 'tel', path: _telephone.replaceAll(' ', ''))),
          semanticLabel: 'Appeler le $_telephone',
          child: const Donnee(
            label: 'Téléphone',
            valeur: _telephone,
            icone: Icons.phone_outlined,
          ),
        ),
      ],
      const SizedBox(height: 26),
      NoteScotchee(
        ton: NoteTon.alerte,
        icone: Icons.health_and_safety_outlined,
        titre: 'Quelqu’un est en danger ?',
        texte:
            'Appelez d’abord les secours. Prévenez-nous ensuite : nous '
            'examinerons le compte concerné.',
        action: CutLink(label: 'Faire un signalement', onTap: _report),
      ),
      const SizedBox(height: 26),
      NoteScotchee(
        icone: Icons.forum_outlined,
        titre: 'Un retard, un détail du trajet ?',
        texte:
            'Le plus rapide est d’écrire à votre conducteur ou à votre '
            'passager depuis vos messages.',
        action: CutLink(
          label: 'Ouvrir mes messages',
          onTap: () => allerA(context, '/messages'),
        ),
      ),
    ],
  );
}

/// L'enveloppe : la lettre sort un peu plus au survol.
class _Enveloppe extends StatefulWidget {
  const _Enveloppe({required this.onWrite, required this.onCopy});

  final VoidCallback onWrite;
  final VoidCallback onCopy;

  @override
  State<_Enveloppe> createState() => _EnveloppeState();
}

class _EnveloppeState extends State<_Enveloppe>
    with SingleTickerProviderStateMixin {
  late final _open = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
    upperBound: 1.2,
    value: .35,
  );

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  void _aim(double value) {
    if (reduceMotion(context)) return;
    _open.animateTo(value, curve: Curves.easeOutBack);
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => _aim(1),
    onExit: (_) => _aim(.35),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          label: 'Écrire à $adresseAssistance',
          excludeSemantics: true,
          child: GestureDetector(
            onTap: widget.onWrite,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: SizedBox(
                height: 250,
                child: CustomPaint(
                  painter: PaperPainter(_paint, repaint: _open, signature: 1),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 22,
          runSpacing: 10,
          children: [
            CutLink(label: 'Écrire', onTap: widget.onWrite),
            CutLink(label: 'Copier l’adresse', onTap: widget.onCopy),
          ],
        ),
      ],
    ),
  );

  void _paint(Canvas canvas, Size size) {
    final t = _open.value;
    final pen = PaperPen(canvas);
    final width = math.min(size.width - 12, 400.0);
    final left = (size.width - width) / 2;
    final body = Rect.fromLTRB(left, 84, left + width, size.height - 8);
    final middle = body.center.dx;

    // L'intérieur et le rabat, derrière la lettre.
    pen
      ..poly(
        [
          Offset(body.left + 2, body.top + 6),
          Offset(middle, body.top - 22 - 56 * t),
          Offset(body.right - 2, body.top + 6),
        ],
        TripsColors.tomatoDark,
        lift: 4,
      )
      ..rect(body, TripsColors.tomatoDark, lift: 5, radius: 4);

    // La lettre.
    final letter = Rect.fromLTRB(
      body.left + 20,
      body.top - 12 - 34 * t,
      body.right - 20,
      body.bottom - 16,
    );
    pen.rect(letter, TripsColors.card, seed: 5);
    final text = TextPainter(
      text: TextSpan(
        text: adresseAssistance,
        style: TripsType.display(
          math.min(27, width / 13.5),
          color: TripsColors.ink,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: letter.width - 20);
    text.paint(canvas, Offset(middle - text.width / 2, letter.top + 16));
    text.dispose();

    // Les trois volets de devant.
    final fold = Offset(middle, body.top + 92);
    pen
      ..poly([body.topLeft, fold, body.bottomLeft], TripsColors.tomato, seed: 3)
      ..poly(
        [body.topRight, fold, body.bottomRight],
        TripsColors.tomato,
        seed: 4,
      )
      ..poly(
        [
          body.bottomLeft,
          Offset(middle - 16, body.top + 78),
          Offset(middle + 16, body.top + 78),
          body.bottomRight,
        ],
        const Color(0xFFEE5A46),
        lift: 5,
        seed: 6,
      );
  }
}

/// L'avion en papier traverse la feuille en suivant son pointillé.
class _Flight extends CustomPainter {
  _Flight(this.animation) : super(repaint: animation);

  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    Offset at(double t) => Offset(
      20 + (size.width - 110) * t,
      size.height * (.76 - .5 * t) -
          math.sin(t * math.pi * 2.2) * size.height * .2,
    );
    final t = Curves.easeInOutCubic.transform(animation.value);
    if (t > .02) {
      paintCutLine(canvas, [
        for (var i = 0; i <= 40; i++) at(t * i / 40),
      ], color: TripsColors.tomato);
    }
    final here = at(t);
    final ahead = at(t + .02) - at(t - .02);
    canvas
      ..save()
      ..translate(here.dx + 26, here.dy)
      ..rotate(math.atan2(ahead.dy, ahead.dx) * .8)
      ..scale(1.5);
    paintPaperPlane(canvas);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Flight oldDelegate) => false;
}

// -----------------------------------------------------------------------------
// Questions fréquentes
// -----------------------------------------------------------------------------

const _questions = [
  (
    'Comment réserver un trajet ?',
    'Cherchez votre destination, choisissez un trajet et le nombre de places. '
        'Elles sont à vous tout de suite : votre billet vous attend dans '
        '« Mes réservations ».',
  ),
  (
    'Comment annuler une réservation ?',
    'Seule l’équipe YaPlace peut annuler. Choisissez le sujet « Annulation » '
        'sur cette page, avec la date et les villes, et prévenez votre '
        'conducteur par message.',
  ),
  (
    'Comment devenir conducteur ?',
    'Créez un compte, envoyez votre permis depuis votre profil, puis publiez '
        'votre premier trajet depuis « Publier un trajet ».',
  ),
  (
    'J’ai oublié un objet dans la voiture',
    'Écrivez d’abord au conducteur depuis vos messages. Sans réponse, '
        'contactez-nous avec la date, le trajet et une description de '
        'l’objet.',
  ),
  (
    'Comment signaler quelqu’un ?',
    'Depuis la réservation concernée, ou ici avec le sujet « Signalement '
        'd’utilisateur ».',
  ),
  (
    'Puis-je me faire rembourser ?',
    'Cela dépend des conditions d’annulation du trajet. Écrivez-nous avec la '
        'date et les villes : nous regarderons votre réservation.',
  ),
];

class _Questions extends StatefulWidget {
  const _Questions();

  @override
  State<_Questions> createState() => _QuestionsState();
}

class _QuestionsState extends State<_Questions> {
  int _open = 0;

  @override
  Widget build(BuildContext context) => DeuxColonnes(
    flexGauche: 2,
    flexDroite: 3,
    gauche: const Padding(
      padding: EdgeInsets.only(top: 10),
      child: TitreBloc(
        'La réponse est peut-être déjà là',
        taille: 44,
        texte: 'Six questions que l’on se pose avant de partir.',
      ),
    ),
    droite: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, (question, answer)) in _questions.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: _Question(
              question: question,
              answer: answer,
              seed: 20 + i,
              open: _open == i,
              onTap: () => setState(() => _open = _open == i ? -1 : i),
            ),
          ),
      ],
    ),
  );
}

class _Question extends StatelessWidget {
  const _Question({
    required this.question,
    required this.answer,
    required this.seed,
    required this.open,
    required this.onTap,
  });

  final String question;
  final String answer;
  final int seed;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final duration = reduceMotion(context)
        ? Duration.zero
        : TripsDurations.medium;
    return Semantics(
      expanded: open,
      child: PaperSheet(
        seed: seed,
        padding: const EdgeInsets.fromLTRB(22, 18, 20, 18),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    question,
                    style: TripsType.display(20, height: 1.15),
                  ),
                ),
                const SizedBox(width: 14),
                AnimatedRotation(
                  turns: open ? .125 : 0,
                  duration: duration,
                  curve: Curves.easeOutBack,
                  child: const Icon(
                    Icons.add_rounded,
                    color: TripsColors.tomato,
                    size: 28,
                  ),
                ),
              ],
            ),
            AnimatedSize(
              duration: duration,
              curve: Curves.easeOutCubic,
              alignment: Alignment.topLeft,
              child: open
                  ? Padding(
                      padding: const EdgeInsets.only(top: 12, right: 30),
                      child: Text(
                        answer,
                        style: const TextStyle(
                          fontSize: 16.5,
                          height: 1.55,
                          color: TripsColors.inkSoft,
                        ),
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }
}
