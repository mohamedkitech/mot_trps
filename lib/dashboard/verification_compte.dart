import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/controller/verification_service.dart';
import 'package:trips/dashboard/app_drawer.dart';
import 'package:trips/dashboard/profil/documents.dart';
import 'package:trips/dashboard/profil/enveloppe.dart';
import 'package:trips/dashboard/profil/etats.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/champs.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/papier/scenes.dart';
import 'package:trips/theme/trips_theme.dart';

/// Faire vérifier son identité ou son permis : les informations, les photos,
/// la relecture, puis l'envoi. Le même parcours sert aux deux dossiers.
class VerificationCompte extends StatefulWidget {
  const VerificationCompte({
    super.key,
    this.permis = false,
    this.photo = choisirPhoto,
  });

  /// Le permis de conduire plutôt que la pièce d'identité.
  final bool permis;

  /// Remplacé dans les tests, où aucune galerie n'existe.
  final ChoisirPhoto photo;

  @override
  State<VerificationCompte> createState() => _VerificationCompteState();
}

class _VerificationCompteState extends State<VerificationCompte>
    with SingleTickerProviderStateMixin {
  final _service = VerificationService();
  final _form = GlobalKey<FormState>();
  final _top = GlobalKey();
  final _lastName = TextEditingController();
  final _firstName = TextEditingController();
  final _number = TextEditingController();
  late final _sending = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3000),
  );

  final _images = <String, Uint8List>{};
  final _imageErrors = <String, String>{};
  String _type = VerificationService.typesPiece.first;
  DateTime? _birth;
  DateTime? _expiry;
  int _step = 0;

  /// Le document dont on choisit la photo.
  String? _picking;
  bool _busy = false;
  bool _sent = false;

  /// On relit le dossier rendu avant d'ouvrir le formulaire.
  bool _resuming = false;
  String? _error;

  bool get _permis => widget.permis;
  TripsSession get _session => TripsSession.instance;

  List<String> get _documents => _permis
      ? VerificationService.documentsPermis
      : VerificationService.documentsIdentite(_type);

  int get _ready => _documents.where(_images.containsKey).length;

  @override
  void initState() {
    super.initState();
    _birth = naissanceDe(_session.profile['birthDate']);
    unawaited(_resume());
  }

  /// Un dossier rendu par l'administration se corrige : on repart de ce qui
  /// avait été envoyé.
  Future<void> _resume() async {
    final checks = Verifications.de(_session);
    if (_session.uid.isEmpty ||
        !(_permis ? checks.permis : checks.identite).rendu) {
      return;
    }
    _resuming = true;
    try {
      final file = (await _service.dossier(_session.uid).first).data();
      final photos = await _service.documents(_session.uid).first;
      if (!mounted || file == null) return;
      setState(() {
        if (_permis) {
          _number.text = texteDe(file['numero_permis']);
          _expiry = _valid(dateDe(file['expiration_permis']));
        } else {
          _lastName.text = texteDe(file['nom']);
          _firstName.text = texteDe(file['prenom']);
          _number.text = texteDe(file['numero_piece']);
          _birth = dateDe(file['date_naissance']) ?? _birth;
          _expiry = _valid(dateDe(file['expiration_piece']));
          final type = texteDe(file['type_piece']);
          if (VerificationService.typesPiece.contains(type)) _type = type;
        }
        for (final photo in photos.docs) {
          final content = photo.data()['contenu'];
          if (content is Blob && _documents.contains(photo.id)) {
            _images[photo.id] = content.bytes;
          }
        }
      });
    } catch (_) {
      // Le dossier précédent n'est qu'une aide : le formulaire reste vide.
    } finally {
      if (mounted) setState(() => _resuming = false);
    }
  }

  static DateTime? _valid(DateTime? date) =>
      date != null && date.isAfter(DateTime.now()) ? date : null;

  @override
  void dispose() {
    _sending.dispose();
    _lastName.dispose();
    _firstName.dispose();
    _number.dispose();
    super.dispose();
  }

  void _goTo(int step) {
    setState(() {
      _step = step;
      _error = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = _top.currentContext;
      if (context == null) return;
      Scrollable.ensureVisible(
        context,
        alignment: .12,
        duration: reduceMotion(context)
            ? Duration.zero
            : const Duration(milliseconds: 500),
        curve: Curves.easeInOutCubic,
      );
    });
  }

  void _next() {
    if (_step == 0 && !_form.currentState!.validate()) return;
    if (_step == 1 && _ready < _documents.length) {
      setState(() {
        for (final key in _documents) {
          if (!_images.containsKey(key)) {
            _imageErrors.putIfAbsent(key, () => 'Il manque cette photo.');
          }
        }
      });
      return;
    }
    _goTo(_step + 1);
  }

  Future<void> _pick(String key) async {
    if (_picking != null) return;
    setState(() => _picking = key);
    try {
      final bytes = await widget.photo(context, key);
      if (!mounted || bytes == null) return;
      final problem = VerificationService.erreurImage(bytes);
      setState(() {
        if (problem == null) {
          _images[key] = bytes;
          _imageErrors.remove(key);
        } else {
          _imageErrors[key] =
              'Photo refusée : $problem'
              '${bytes.length > VerificationService.tailleMaxDocument ? ' Reprenez-la en qualité moins élevée.' : ''}';
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _imageErrors[key] =
            'La photo n’a pas pu être ouverte. Vérifiez l’autorisation '
            'd’accès aux photos, puis réessayez.',
      );
    } finally {
      if (mounted) setState(() => _picking = null);
    }
  }

  Future<void> _send() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final images = {for (final key in _documents) key: _images[key]!};
      if (_permis) {
        await _service.soumettrePermis(
          uid: _session.uid,
          numero: _number.text,
          expiration: _expiry!,
          images: images,
        );
      } else {
        await _service.soumettreIdentite(
          uid: _session.uid,
          identite: DossierIdentite(
            nom: _lastName.text,
            prenom: _firstName.text,
            dateNaissance: _birth!,
            typePiece: _type,
            numeroPiece: _number.text,
            expirationPiece: _expiry!,
          ),
          images: images,
        );
      }
      if (!mounted) return;
      setState(() {
        _busy = false;
        _sent = true;
      });
      _goTo(_step);
      if (reduceMotion(context)) {
        _sending.value = 1;
      } else {
        unawaited(_sending.forward());
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Le dossier n’est pas parti : ${raisonDe(error)}';
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _session,
    builder: (context, _) {
      final checks = Verifications.de(_session);
      final state = _permis ? checks.permis : checks.identite;
      final reason = _permis ? checks.motifPermis : checks.motifIdentite;
      return PagePapier(
        route: profilRoute,
        nom: 'Vérification',
        entete: EnTetePage(
          titre: _permis ? 'Votre permis' : 'Votre identité',
          texte: _permis
              ? 'Pour que vos passagers sachent que vous avez le droit de '
                    'conduire.'
              : 'Pour que les autres membres sachent que vous êtes bien vous.',
          decor: Decor.adminDossiers,
          compactSous: 900,
          avant: CutLink(
            label: 'Retour au profil',
            icon: Icons.arrow_back_rounded,
            color: TripsColors.ink,
            onTap: () => Navigator.of(context).maybePop(),
          ),
        ),
        children: [
          KeyedSubtree(
            key: _top,
            child: switch (state) {
              _ when _sent => _Suite(
                permis: _permis,
                documents: _documents.length,
                progress: _sending,
                checks: checks,
              ),
              EtatVerif.faite => _Valide(permis: _permis),
              EtatVerif.enAttente => _Suite(
                permis: _permis,
                documents: _documents.length,
                progress: kAlwaysCompleteAnimation,
                checks: checks,
              ),
              _ => _flow(checks, state, reason),
            },
          ),
        ],
      );
    },
  );

  Widget _flow(Verifications checks, EtatVerif state, String reason) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (state.rendu) ...[
        NoteScotchee(
          ton: NoteTon.alerte,
          icone: Icons.undo_rounded,
          titre: switch (state) {
            EtatVerif.aCompleter => 'Votre dossier est à compléter',
            EtatVerif.retiree => 'Votre vérification a été retirée',
            _ => 'Votre dossier a été refusé',
          },
          texte:
              '${reason.isEmpty ? 'Aucun motif n’a été précisé.' : reason}\n'
              'Corrigez ce qui doit l’être avant de renvoyer le dossier.',
        ),
        const SizedBox(height: 28),
      ],
      _Etapes(step: _step, onTap: _busy ? null : _goTo),
      const SizedBox(height: 22),
      if (_resuming)
        const Chargement(
          nombre: 1,
          hauteur: 360,
          label: 'Votre dossier précédent',
        )
      else
        DeuxColonnes(
          gauche: PaperSheet(
            seed: 14,
            padding: EdgeInsets.all(
              MediaQuery.sizeOf(context).width < 600 ? 20 : 34,
            ),
            child: AnimatedSize(
              duration: reduceMotion(context)
                  ? Duration.zero
                  : TripsDurations.medium,
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: switch (_step) {
                0 => _informations(),
                1 => _photos(),
                _ => _review(checks),
              },
            ),
          ),
          droite: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Enveloppe(
                total: _documents.length + 1,
                presents: (_step > 0 ? 1 : 0) + _ready,
              ),
              const SizedBox(height: 26),
              const _Prive(),
            ],
          ),
        ),
    ],
  );

  // --- Étape 1 ---------------------------------------------------------------

  Widget _informations() {
    final today = DateUtils.dateOnly(DateTime.now());
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Titre(
            _permis
                ? 'Ce qui est écrit sur votre permis'
                : 'Ce qui est écrit sur votre pièce',
          ),
          if (!_permis) ...[
            PaperSelect<String>(
              label: 'Type de pièce',
              value: _type,
              icon: Icons.badge_outlined,
              items: [
                for (final type in VerificationService.typesPiece) (type, type),
              ],
              onChanged: (type) => setState(() => _type = type),
            ),
            const SizedBox(height: 18),
            _Paire(
              TextFormField(
                controller: _lastName,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'Nom'),
                validator: (value) =>
                    (value ?? '').trim().isEmpty ? 'Indiquez votre nom.' : null,
              ),
              TextFormField(
                controller: _firstName,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'Prénom'),
                validator: (value) => (value ?? '').trim().isEmpty
                    ? 'Indiquez votre prénom.'
                    : null,
              ),
            ),
            const SizedBox(height: 18),
            PaperDate(
              label: 'Date de naissance',
              value: _birth,
              icon: Icons.cake_outlined,
              hint: 'À choisir',
              help: 'Votre date de naissance',
              first: DateTime(today.year - 100),
              last: today,
              initial: DateTime(today.year - 25),
              onChanged: (value) => setState(() => _birth = value),
              validator: (value) => value == null
                  ? 'Indiquez votre date de naissance.'
                  : VerificationService.estMajeur(value, today)
                  ? null
                  : 'Vous devez avoir au moins 18 ans.',
            ),
            const SizedBox(height: 18),
          ],
          _Paire(
            TextFormField(
              controller: _number,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: _permis ? 'Numéro du permis' : 'Numéro de la pièce',
              ),
              validator: (value) =>
                  VerificationService.normaliserNumero(value ?? '').length <
                      (_permis ? 4 : 5)
                  ? 'Recopiez le numéro en entier.'
                  : null,
            ),
            PaperDate(
              label: 'Expire le',
              value: _expiry,
              icon: Icons.event_outlined,
              hint: 'À choisir',
              help: 'Date d’expiration',
              first: today.add(const Duration(days: 1)),
              last: DateTime(today.year + 30),
              onChanged: (value) => setState(() => _expiry = value),
              validator: (value) =>
                  value == null ? 'Indiquez la date d’expiration.' : null,
            ),
          ),
          _Actions(onNext: _next, next: 'Continuer vers les photos'),
        ],
      ),
    );
  }

  // --- Étape 2 ---------------------------------------------------------------

  Widget _photos() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _Titre(
        'Les photos de vos documents',
        texte:
            'En JPG, PNG ou WebP, jusqu’à 900 Ko. Les photos trop grandes '
            'sont réduites pour vous.',
      ),
      Grille(
        min: 250,
        max: 2,
        gap: 28,
        children: [
          for (final key in _documents)
            CadreDocument(
              key: ValueKey(key),
              cle: key,
              titre: VerificationService.libellesDocuments[key]!,
              image: _images[key],
              erreur: _imageErrors[key],
              occupe: _picking == key,
              onPick: () => unawaited(_pick(key)),
              onRemove: () => setState(() => _images.remove(key)),
            ),
        ],
      ),
      _Actions(
        onBack: () => _goTo(0),
        onNext: _next,
        next: 'Relire le dossier',
      ),
    ],
  );

  // --- Étape 3 ---------------------------------------------------------------

  Widget _review(Verifications checks) {
    // Ce que l'administration exigera de toute façon pour valider.
    final before = [
      if (_permis && !checks.identite.ok)
        'votre identité doit aussi être vérifiée',
      if (!_permis && !checks.email.ok) 'votre e-mail doit être confirmé',
      if (!_permis && !checks.telephone.ok)
        'votre téléphone doit être confirmé',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Titre(
          'Tout est juste ?',
          texte: 'Après l’envoi, le dossier ne se modifie plus.',
        ),
        Grille(
          min: 220,
          max: 2,
          gap: 4,
          children: [
            if (!_permis) ...[
              Donnee(label: 'Type de pièce', valeur: _type),
              Donnee(
                label: 'Nom et prénom',
                valeur: '${_lastName.text.trim()} ${_firstName.text.trim()}',
              ),
              Donnee(label: 'Date de naissance', valeur: dateLongue(_birth)),
            ],
            Donnee(
              label: _permis ? 'Numéro du permis' : 'Numéro de la pièce',
              valeur: VerificationService.normaliserNumero(_number.text),
            ),
            Donnee(label: 'Expire le', valeur: dateLongue(_expiry)),
          ],
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: _busy ? null : () => _goTo(0),
            child: const Text('Modifier les informations'),
          ),
        ),
        const CutDivider(),
        const SizedBox(height: 8),
        Grille(
          min: 150,
          max: 3,
          gap: 16,
          children: [
            for (final (index, key) in _documents.indexed)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AspectRatio(
                    aspectRatio: 1.45,
                    child: PaperSheet(
                      padding: const EdgeInsets.all(6),
                      shadows: TripsShadows.card,
                      angle: index.isEven ? -.014 : .012,
                      seed: index + 3,
                      child: PhotoDocument(_images[key]!),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    VerificationService.libellesDocuments[key]!,
                    style: const TextStyle(
                      color: TripsColors.inkSoft,
                      fontSize: 14.5,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
          ],
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: _busy ? null : () => _goTo(1),
            child: const Text('Modifier les photos'),
          ),
        ),
        if (before.isNotEmpty) ...[
          const SizedBox(height: 14),
          NoteScotchee(
            ton: NoteTon.attente,
            ruban: false,
            icone: Icons.info_outline_rounded,
            texte:
                'Vous pouvez envoyer ce dossier dès maintenant. Pour qu’il '
                'soit validé, ${before.join(' et ')}.',
          ),
        ],
        if (_error case final error?) ...[
          const SizedBox(height: 16),
          NoteScotchee(texte: error, ton: NoteTon.alerte, ruban: false),
        ],
        _Actions(
          onBack: _busy ? null : () => _goTo(1),
          onNext: _send,
          next: 'Envoyer le dossier',
          loading: _busy,
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Morceaux du parcours
// -----------------------------------------------------------------------------

/// Le trait se coupe à mesure qu'on avance. Une étape passée se rouvre.
class _Etapes extends StatelessWidget {
  const _Etapes({required this.step, required this.onTap});

  final int step;
  final ValueChanged<int>? onTap;

  static const _labels = ['Informations', 'Photos', 'Relecture'];

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          for (final (index, label) in _labels.indexed)
            Expanded(
              child: Semantics(
                button: index < step,
                selected: index == step,
                label: 'Étape ${index + 1} sur 3, $label',
                excludeSemantics: true,
                child: InkWell(
                  onTap: index < step ? () => onTap?.call(index) : null,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      '${index + 1}. $label',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: TripsColors.ink,
                        fontSize: MediaQuery.sizeOf(context).width < 600
                            ? 14.5
                            : 18,
                        fontWeight: index == step
                            ? FontWeight.w800
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      LigneCoupee(valeur: (step + .5) / 3),
    ],
  );
}

class _Titre extends StatelessWidget {
  const _Titre(this.titre, {this.texte});

  final String titre;
  final String? texte;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(titre, style: TripsType.display(28, height: 1.08)),
        ),
        if (texte case final texte?) ...[
          const SizedBox(height: 8),
          Text(
            insecable(texte),
            style: const TextStyle(
              color: TripsColors.inkSoft,
              fontSize: 16.5,
              height: 1.5,
            ),
          ),
        ],
      ],
    ),
  );
}

/// Deux champs côte à côte quand la place le permet.
class _Paire extends StatelessWidget {
  const _Paire(this.first, this.second);

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) => DeuxColonnes(
    gauche: first,
    droite: second,
    flexGauche: 1,
    flexDroite: 1,
    sous: 460,
    gap: 18,
  );
}

class _Actions extends StatelessWidget {
  const _Actions({
    required this.onNext,
    required this.next,
    this.onBack,
    this.loading = false,
  });

  final VoidCallback onNext;
  final String next;
  final VoidCallback? onBack;
  final bool loading;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 30),
    child: Wrap(
      spacing: 14,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        PaperButton(label: next, loading: loading, onPressed: onNext),
        if (onBack != null)
          TextButton(
            onPressed: onBack,
            child: const Text('Revenir en arrière'),
          ),
      ],
    ),
  );
}

class _Prive extends StatelessWidget {
  const _Prive();

  @override
  Widget build(BuildContext context) => const NoteScotchee(
    icone: Icons.lock_outline_rounded,
    titre: 'Vos documents sont privés',
    texte:
        'Seuls vous et l’administration de Trips pouvez les consulter. Les '
        'autres membres voient seulement que vous êtes vérifié.',
  );
}

// -----------------------------------------------------------------------------
// Après l'envoi
// -----------------------------------------------------------------------------

/// L'enveloppe se ferme au milieu du tapis, se range à droite, et la page dit
/// ce qui se passe ensuite.
class _Suite extends StatelessWidget {
  const _Suite({
    required this.permis,
    required this.documents,
    required this.progress,
    required this.checks,
  });

  final bool permis;
  final int documents;
  final Animation<double> progress;
  final Verifications checks;

  @override
  Widget build(BuildContext context) {
    final sentOn = permis ? checks.permisEnvoyeLe : checks.identiteEnvoyeeLe;
    final left = [
      if (!permis && !checks.email.ok) 'Confirmez votre e-mail',
      if (!permis && !checks.telephone.ok) 'Confirmez votre téléphone',
      if (permis && checks.identite.ouvert) 'Faites vérifier votre identité',
    ];
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          liveRegion: true,
          header: true,
          child: Text(
            'Votre dossier est parti.',
            style: TripsType.display(
              MediaQuery.sizeOf(context).width < 600 ? 36 : 54,
              height: 1,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          insecable(
            '${sentOn == null ? '' : 'Envoyé le ${dateLongue(sentOn)}. '}'
            'L’équipe Trips compare les photos et les informations que vous '
            'avez données. Le résultat s’affichera sur votre profil. Si '
            'quelque chose manque, vous verrez quoi corriger.',
          ),
          style: const TextStyle(
            color: TripsColors.ink,
            fontSize: 17.5,
            height: 1.55,
          ),
        ),
        if (left.isNotEmpty) ...[
          const SizedBox(height: 24),
          NoteScotchee(
            ton: NoteTon.attente,
            icone: Icons.info_outline_rounded,
            titre: 'Il vous reste à faire',
            texte:
                '${left.join('. ')}. Sans cela, le dossier ne pourra pas '
                'être validé.',
          ),
        ],
        const SizedBox(height: 26),
        PaperButton(
          label: 'Revenir au profil',
          tone: PaperTone.paper,
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;
        return AnimatedBuilder(
          animation: progress,
          child: words,
          builder: (context, words) {
            final t = progress.value;
            final aside = Curves.easeInOutCubic.transform(interval(t, .7, .95));
            final shown = Curves.easeOut.transform(interval(t, .8, 1));
            final envelope = Enveloppe(
              total: documents + 1,
              presents: documents + 1,
              envoi: interval(t, .06, .74),
              hauteur: wide ? 400 : 280,
            );
            final text = IgnorePointer(
              ignoring: shown < 1,
              child: Opacity(
                opacity: shown,
                child: Transform.translate(
                  offset: Offset(0, 18 * (1 - shown)),
                  child: words,
                ),
              ),
            );
            if (!wide) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [envelope, const SizedBox(height: 30), text],
              );
            }
            return Row(
              children: [
                Expanded(flex: 11, child: text),
                const SizedBox(width: 40),
                Expanded(
                  flex: 9,
                  child: Transform.translate(
                    offset: Offset(
                      -constraints.maxWidth * .28 * (1 - aside),
                      0,
                    ),
                    child: envelope,
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

/// Déjà vérifié : il n'y a rien à remplir.
class _Valide extends StatelessWidget {
  const _Valide({required this.permis});

  final bool permis;

  @override
  Widget build(BuildContext context) => PaperSheet(
    seed: 9,
    padding: const EdgeInsets.all(34),
    child: Wrap(
      spacing: 40,
      runSpacing: 26,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                permis
                    ? 'Votre permis est vérifié.'
                    : 'Votre identité est vérifiée.',
                style: TripsType.display(34, height: 1.05),
              ),
              const SizedBox(height: 10),
              const Text(
                'Vous n’avez rien à faire. Les autres membres le voient sur '
                'votre profil.',
                style: TextStyle(
                  color: TripsColors.inkSoft,
                  fontSize: 17,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 24),
              PaperButton(
                label: 'Revenir au profil',
                tone: PaperTone.sage,
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ],
          ),
        ),
        const PaperStamp('Vérifié', size: 34, animate: true),
      ],
    ),
  );
}
