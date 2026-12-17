import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/administrateur/admin_widgets.dart';
import 'package:trips/controller/espace_admin.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/controller/verification_service.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:url_launcher/url_launcher.dart';

/// Ouvre un dossier de vérification sur la table d'examen : les photos, ce
/// qu'il faut comparer, les contrôles, puis la décision.
Future<void> ouvrirDossier(BuildContext context, String uid) =>
    montrerFeuille<void>(
      context,
      label: 'le dossier',
      largeur: 1140,
      ruban: false,
      couleur: TripsColors.kraftSoft,
      builder: (_) => _TableExamen(uid),
    );

// -----------------------------------------------------------------------------
// Lecture d'un dossier
// -----------------------------------------------------------------------------

/// Les deux parties d'un dossier. Chacune a son statut et sa décision.
enum PartieDossier {
  identite('Identité'),
  permis('Permis de conduire');

  const PartieDossier(this.label);

  final String label;

  EtatDossier etat(Compte account) {
    final own = texteDe(
      account.data[this == permis ? 'statutPermis' : 'statutVerification'],
    );
    final verified = this == permis ? account.permisVerifie : account.verifie;
    return switch (own) {
      'en_attente' => EtatDossier.attente,
      'a_completer' => EtatDossier.incomplet,
      'rejete' => EtatDossier.rejete,
      'revoque' => EtatDossier.revoque,
      'verifie' => EtatDossier.verifie,
      _ when verified => EtatDossier.verifie,
      _ when this == permis => EtatDossier.aucun,
      // Un dossier d'avant le permis n'a qu'un statut général.
      _ => account.dossier,
    };
  }

  List<String> documents(Map<String, dynamic>? file) => this == permis
      ? (file?['numero_permis'] == null
            ? const []
            : VerificationService.documentsPermis)
      : (file?['type_piece'] == null
            ? const []
            : VerificationService.documentsIdentite(
                texteDe(file?['type_piece']),
              ));

  /// « valide », « refuse », ou vide tant que personne n'a regardé.
  String controle(Map<String, dynamic>? file, String document) => texteDe(
    carteDe(
      file?[this == permis ? 'controle_permis' : 'controle_identite'],
    )[document],
  );
}

/// L'étiquette d'un état.
class EtiquetteDossier extends StatelessWidget {
  const EtiquetteDossier(this.etat, {super.key});

  final EtatDossier etat;

  @override
  Widget build(BuildContext context) => PaperTag(
    etat.label,
    tone: switch (etat) {
      EtatDossier.attente => TagTone.kraft,
      EtatDossier.verifie => TagTone.sage,
      EtatDossier.aucun || EtatDossier.incomplet => TagTone.paper,
      EtatDossier.rejete || EtatDossier.revoque => TagTone.tomato,
    },
  );
}

/// Une décision déjà prise sur un dossier.
typedef DecisionPrise = ({
  Compte compte,
  String titre,
  String motif,
  String par,
  DateTime? le,
});

/// Les décisions prises sur un compte, la dernière d'abord.
List<DecisionPrise> decisionsDe(Compte account) {
  String title(String action, bool licence) {
    bool has(String part) => action.contains(part);
    if (has('complet')) {
      return licence ? 'Permis à compléter' : 'Complément d’identité demandé';
    }
    if (has('revo')) return licence ? 'Permis révoqué' : 'Identité révoquée';
    if (has('rejet') || has('refus')) {
      return licence ? 'Permis rejeté' : 'Identité rejetée';
    }
    return licence ? 'Permis validé' : 'Identité validée';
  }

  final history = account.data['verificationHistory'];
  final entries = <DecisionPrise>[
    if (history is List)
      for (final item in history)
        if (carteDe(item) case final entry when entry.isNotEmpty)
          (
            compte: account,
            titre: title(
              texteDe(entry['action']).toLowerCase(),
              entry['objet'] == 'permis',
            ),
            motif: texteDe(entry['commentaire']),
            par: texteOu(
              entry['adminName'],
              EspaceAdmin.instance.nomDe(
                texteDe(entry['adminUid']),
                secours: 'un administrateur',
              ),
            ),
            le: dateDe(entry['date']),
          ),
  ];
  final date = dateDe(account.data['verificationDecisionAt']);
  final status = PartieDossier.identite.etat(account);
  // Les premières décisions n'avaient pas d'historique.
  if (entries.isEmpty &&
      date != null &&
      status != EtatDossier.attente &&
      status != EtatDossier.aucun) {
    entries.add((
      compte: account,
      titre: title(switch (status) {
        EtatDossier.incomplet => 'complet',
        EtatDossier.rejete => 'rejet',
        EtatDossier.revoque => 'revo',
        _ => 'verifie',
      }, false),
      motif: texteOu(
        account.data['verificationRejectionReason'],
        texteDe(account.data['verificationComment']),
      ),
      par: texteOu(
        account.data['verificationDecisionByName'],
        EspaceAdmin.instance.nomDe(
          texteDe(account.data['verificationDecisionBy']),
          secours: 'un administrateur',
        ),
      ),
      le: date,
    ));
  }
  return entries..sort(
    (a, b) => (b.le ?? DateTime(1970)).compareTo(a.le ?? DateTime(1970)),
  );
}

/// Les photos d'un dossier, en direct : une pièce remplacée par le membre
/// remplace aussitôt celle qu'on regarde.
class _Photos extends ChangeNotifier {
  _Photos(String uid) {
    _listener = VerificationService()
        .documents(uid)
        .listen(
          (snapshot) {
            _images = {
              for (final doc in snapshot.docs)
                if (doc.data()['contenu'] case final Blob blob)
                  doc.id: blob.bytes,
            };
            erreur = false;
            notifyListeners();
          },
          onError: (Object error) {
            debugPrint('Documents du dossier indisponibles : $error');
            erreur = true;
            notifyListeners();
          },
        );
  }

  late final StreamSubscription<Object?> _listener;
  Map<String, Uint8List>? _images;
  bool erreur = false;

  bool get charge => _images != null;
  Uint8List? operator [](String document) => _images?[document];

  @override
  void dispose() {
    unawaited(_listener.cancel());
    super.dispose();
  }
}

// -----------------------------------------------------------------------------
// Table d'examen
// -----------------------------------------------------------------------------

class _TableExamen extends StatefulWidget {
  const _TableExamen(this.uid);

  final String uid;

  @override
  State<_TableExamen> createState() => _TableExamenState();
}

class _TableExamenState extends State<_TableExamen> {
  late final _photos = _Photos(widget.uid);
  late PartieDossier _part = _firstPart();

  /// Les tampons frappés depuis l'ouverture tombent ; les autres sont là.
  final _stamped = <String>{};

  /// Ce qui est en train de s'enregistrer : un document, ou une décision.
  String? _busy;

  PartieDossier _firstPart() {
    final account = EspaceAdmin.instance.compte(widget.uid);
    final identityDone =
        account != null &&
        PartieDossier.identite.etat(account) != EtatDossier.attente;
    return identityDone && account.permisEnAttente
        ? PartieDossier.permis
        : PartieDossier.identite;
  }

  @override
  void dispose() {
    _photos.dispose();
    super.dispose();
  }

  Future<bool> _save(
    String key,
    Future<void> Function() action,
    String success,
  ) async {
    if (_busy != null) return false;
    setState(() => _busy = key);
    final done = await executer(context, action, succes: success);
    if (mounted) setState(() => _busy = null);
    return done;
  }

  Future<void> _check(String document, bool valid) async {
    final label = VerificationService.libellesDocuments[document] ?? document;
    _stamped.add(document);
    await _save(
      document,
      () => VerificationService().controlerDocument(
        uid: widget.uid,
        adminId: TripsSession.instance.uid,
        document: document,
        valide: valid,
      ),
      valid ? '$label : validé.' : '$label : refusé.',
    );
  }

  Future<void> _decide(Compte account, DecisionVerification decision) async {
    final licence = _part == PartieDossier.permis;
    final name = account.nomOu('Ce membre');
    final subject = licence ? 'le permis' : 'l’identité';
    String? reason = '';
    if (decision == DecisionVerification.valider) {
      final agreed = await confirmer(
        context,
        titre: licence ? 'Valider ce permis ?' : 'Valider cette identité ?',
        texte: licence
            ? '$name sera reconnu comme conducteur au permis vérifié.'
            : '$name portera la marque des membres vérifiés.',
        action: 'Valider $subject',
      );
      if (!agreed) return;
    } else {
      reason = await demanderMotif(
        context,
        titre: switch (decision) {
          DecisionVerification.demanderComplement => 'Que faut-il compléter ?',
          DecisionVerification.revoquer =>
            licence ? 'Révoquer ce permis ?' : 'Révoquer cette identité ?',
          _ => licence ? 'Rejeter ce permis ?' : 'Rejeter cette identité ?',
        },
        texte: '$name lira ce motif dans son espace. Soyez précis.',
        action: switch (decision) {
          DecisionVerification.demanderComplement => 'Envoyer la demande',
          DecisionVerification.revoquer => 'Révoquer',
          _ => 'Rejeter',
        },
        danger: decision != DecisionVerification.demanderComplement,
        suggestions: [
          'Document illisible',
          'Document expiré',
          'Informations incohérentes',
          'Mauvaise pièce fournie',
          if (!licence) ...['Selfie non conforme', 'E-mail non vérifié'],
        ],
      );
      if (reason == null) return;
    }
    if (!mounted) return;
    final service = VerificationService();
    final session = TripsSession.instance;
    await _save(
      decision.statut,
      () => licence
          ? service.deciderPermis(
              uid: widget.uid,
              adminId: session.uid,
              adminName: session.name,
              decision: decision,
              motif: reason!,
            )
          : service.deciderIdentite(
              uid: widget.uid,
              adminId: session.uid,
              adminName: session.name,
              decision: decision,
              motif: reason!,
            ),
      switch (decision) {
        DecisionVerification.valider =>
          licence ? 'Le permis est validé.' : 'L’identité est validée.',
        DecisionVerification.rejeter => 'La demande est rejetée.',
        DecisionVerification.demanderComplement =>
          'La demande de complément est envoyée.',
        DecisionVerification.revoquer => 'La vérification est révoquée.',
      },
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([EspaceAdmin.instance, _photos]),
    builder: (context, _) {
      final space = EspaceAdmin.instance;
      final account = space.compte(widget.uid);
      if (account == null) {
        return const CorpsFeuille(
          titre: 'Dossier introuvable',
          texte: 'Ce compte n’existe plus.',
        );
      }
      final file = space.dossierDe(widget.uid);
      final decisions = decisionsDe(account);
      // Sur un grand écran, le compte occupe la place libre sous les photos.
      final wide = MediaQuery.sizeOf(context).width >= 960;
      final about = _LeCompte(partie: _part, compte: account, dossier: file);
      final hasLicence =
          PartieDossier.permis.etat(account) != EtatDossier.aucun;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _header(account),
          if (hasLicence) ...[
            const SizedBox(height: 22),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final part in PartieDossier.values)
                  PaperChoice(
                    label:
                        '${part.label} : '
                        '${part.etat(account).label.toLowerCase()}',
                    icon: part == PartieDossier.permis
                        ? Icons.directions_car_outlined
                        : Icons.badge_outlined,
                    selected: part == _part,
                    onTap: () => setState(() => _part = part),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 26),
          DeuxColonnes(
            sous: 820,
            flexGauche: 6,
            flexDroite: 5,
            gap: 28,
            gauche: wide
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _documents(account, file),
                      const SizedBox(height: 26),
                      about,
                    ],
                  )
                : _documents(account, file),
            droite: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Comparaison(partie: _part, compte: account, dossier: file),
                if (!wide) ...[const SizedBox(height: 22), about],
              ],
            ),
          ),
          const SizedBox(height: 28),
          _decision(account, file),
          if (decisions.isNotEmpty) ...[
            const SizedBox(height: 30),
            Text('Décisions précédentes', style: TripsType.display(22)),
            const SizedBox(height: 4),
            for (final decision in decisions)
              LigneDecision(decision, avecNom: false),
          ],
        ],
      );
    },
  );

  Widget _header(Compte account) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      PaperAvatar(
        account.nomOu('?'),
        size: MediaQuery.sizeOf(context).width < 560 ? 54 : 68,
        verified: account.verifie,
      ),
      const SizedBox(width: 16),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                account.nomOu('Compte sans nom'),
                style: TripsType.display(32, height: 1.02),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                EtiquetteDossier(account.dossier),
                Text(
                  account.demandeLe == null
                      ? 'Demande non datée'
                      : 'Demande du ${dateLongue(account.demandeLe)}',
                  style: const TextStyle(
                    color: TripsColors.inkSoft,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      IconButton(
        tooltip: 'Fermer',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.close_rounded),
      ),
    ],
  );

  Widget _documents(Compte account, Map<String, dynamic>? file) {
    final keys = _part.documents(file);
    if (keys.isEmpty) {
      return _part == PartieDossier.identite
          ? _PieceAncienne(account)
          : const _SansDocument('Aucun document fourni.');
    }
    if (_photos.erreur) {
      return const NoteScotchee(
        ton: NoteTon.alerte,
        icone: Icons.cloud_off_outlined,
        texte:
            'Les photos n’ont pas pu être lues. Fermez le dossier, puis '
            'rouvrez-le.',
      );
    }
    if (!_photos.charge) return const PaperLoader(label: 'Lecture des photos');
    return Grille(
      min: 220,
      max: 2,
      gap: 26,
      children: [
        for (final (i, key) in keys.indexed)
          _PhotoEpinglee(
            key: ValueKey(key),
            rang: i,
            label: VerificationService.libellesDocuments[key] ?? key,
            image: _photos[key],
            controle: _part.controle(file, key),
            tombe: _stamped.contains(key),
            occupe: _busy == key,
            onOuvrir: () => _zoom(key),
            onControle: _busy == null ? (valid) => _check(key, valid) : null,
          ),
      ],
    );
  }

  void _zoom(String document) {
    final part = _part;
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Fermer la photo',
      barrierColor: const Color(0xE61C2216),
      transitionDuration: TripsDurations.medium,
      pageBuilder: (context, _, _) => _Loupe(
        photos: _photos,
        uid: widget.uid,
        partie: part,
        depart: document,
      ),
    );
  }

  Widget _decision(Compte account, Map<String, dynamic>? file) {
    final licence = _part == PartieDossier.permis;
    final state = _part.etat(account);
    final verified = state == EtatDossier.verifie;
    final missing = [
      for (final check in _controles(_part, account, file))
        if (check.bloquant && !check.ok) check.manque,
    ];
    final reason = texteOu(
      account.data[licence ? 'motifPermis' : 'verificationRejectionReason'],
      licence ? '' : texteDe(account.data['verificationComment']),
    );
    final decided = const [
      EtatDossier.incomplet,
      EtatDossier.rejete,
      EtatDossier.revoque,
    ].contains(state);
    final other = licence ? PartieDossier.identite : PartieDossier.permis;
    final otherWaits = other.etat(account) == EtatDossier.attente;

    Widget button(
      DecisionVerification decision,
      String label,
      IconData icon,
      PaperTone tone, {
      bool enabled = true,
    }) => PaperButton(
      label: label,
      icon: icon,
      tone: tone,
      loading: _busy == decision.statut,
      onPressed: enabled && _busy == null
          ? () => _decide(account, decision)
          : null,
    );

    return PaperSheet(
      seed: 21,
      tape: true,
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Text(switch (state) {
              EtatDossier.verifie =>
                licence ? 'Ce permis est validé' : 'Cette identité est validée',
              EtatDossier.incomplet => 'Un complément est attendu',
              EtatDossier.rejete => 'Cette demande a été rejetée',
              EtatDossier.revoque => 'Cette vérification a été révoquée',
              _ => 'Votre décision',
            }, style: TripsType.display(26, height: 1.05)),
          ),
          if (decided && reason.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Motif communiqué : $reason',
              style: const TextStyle(fontSize: 16, height: 1.5),
            ),
          ],
          if (!verified && missing.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              insecable('Avant de valider : ${missing.join(', ')}.'),
              style: const TextStyle(
                color: TripsColors.kraftDark,
                fontSize: 16,
                height: 1.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 18),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              if (verified)
                button(
                  DecisionVerification.revoquer,
                  licence ? 'Révoquer le permis' : 'Révoquer l’identité',
                  Icons.undo_rounded,
                  PaperTone.tomato,
                )
              else ...[
                button(
                  DecisionVerification.valider,
                  licence ? 'Valider le permis' : 'Valider l’identité',
                  Icons.check_rounded,
                  PaperTone.forest,
                  enabled: missing.isEmpty,
                ),
                if (!decided) ...[
                  button(
                    DecisionVerification.demanderComplement,
                    'Demander un complément',
                    Icons.edit_note_rounded,
                    PaperTone.paper,
                  ),
                  button(
                    DecisionVerification.rejeter,
                    'Rejeter',
                    Icons.close_rounded,
                    PaperTone.tomato,
                  ),
                ],
              ],
              if (state != EtatDossier.attente && otherWaits)
                PaperButton(
                  label: licence ? 'Examiner l’identité' : 'Examiner le permis',
                  tone: PaperTone.sage,
                  onPressed: () => setState(() => _part = other),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Photos
// -----------------------------------------------------------------------------

/// Une photo épinglée. Un clic l'agrandit ; un tampon dit ce qui a été décidé.
class _PhotoEpinglee extends StatelessWidget {
  const _PhotoEpinglee({
    super.key,
    required this.rang,
    required this.label,
    required this.image,
    required this.controle,
    required this.tombe,
    required this.occupe,
    required this.onOuvrir,
    required this.onControle,
  });

  final int rang;
  final String label;
  final Uint8List? image;
  final String controle;
  final bool tombe;
  final bool occupe;
  final VoidCallback onOuvrir;
  final ValueChanged<bool>? onControle;

  @override
  Widget build(BuildContext context) {
    final image = this.image;
    final usable = image == null || occupe ? null : onControle;
    return PaperSheet(
      pin: true,
      seed: 30 + rang,
      angle: paperNoise(4, rang) * .014,
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 3 / 2,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: image == null
                      ? const ColoredBox(
                          color: TripsColors.greenTint,
                          child: Center(child: _Illisible('Photo non reçue')),
                        )
                      : Semantics(
                          button: true,
                          label: 'Agrandir : $label',
                          child: Material(
                            color: TripsColors.greenTint,
                            child: InkWell(
                              mouseCursor: SystemMouseCursors.zoomIn,
                              onTap: onOuvrir,
                              child: _Image(image),
                            ),
                          ),
                        ),
                ),
                if (image != null)
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: const BoxDecoration(
                          color: TripsColors.card,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.zoom_in_rounded, size: 20),
                      ),
                    ),
                  ),
                if (controle.isNotEmpty)
                  IgnorePointer(
                    child: _Tampon(
                      key: ValueKey(controle),
                      controle,
                      tombe: tombe,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            label,
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          _BoutonsControle(controle: controle, onControle: usable),
        ],
      ),
    );
  }
}

class _Tampon extends StatelessWidget {
  const _Tampon(this.controle, {super.key, required this.tombe});

  final String controle;
  final bool tombe;

  @override
  Widget build(BuildContext context) {
    final valid = controle == 'valide';
    return DecoratedBox(
      // Un voile de papier garde l'encre lisible sur une photo sombre.
      decoration: BoxDecoration(
        color: TripsColors.card.withValues(alpha: .74),
        borderRadius: BorderRadius.circular(TripsRadii.sm),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        child: PaperStamp(
          valid ? 'VALIDÉ' : 'REFUSÉ',
          color: valid ? TripsColors.moss : TripsColors.tomato,
          size: 24,
          animate: tombe,
        ),
      ),
    );
  }
}

class _BoutonsControle extends StatelessWidget {
  const _BoutonsControle({required this.controle, required this.onControle});

  final String controle;
  final ValueChanged<bool>? onControle;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 4,
    children: [
      if (controle != 'valide')
        TextButton.icon(
          onPressed: onControle == null ? null : () => onControle!(true),
          style: TextButton.styleFrom(foregroundColor: TripsColors.moss),
          icon: const Icon(Icons.check_rounded, size: 20),
          label: const Text('Conforme'),
        ),
      if (controle != 'refuse')
        TextButton.icon(
          onPressed: onControle == null ? null : () => onControle!(false),
          style: TextButton.styleFrom(foregroundColor: TripsColors.tomatoDark),
          icon: const Icon(Icons.close_rounded, size: 20),
          label: const Text('Refuser'),
        ),
    ],
  );
}

class _Image extends StatelessWidget {
  const _Image(this.octets);

  final Uint8List octets;

  @override
  Widget build(BuildContext context) => Image.memory(
    octets,
    fit: BoxFit.contain,
    gaplessPlayback: true,
    errorBuilder: (_, _, _) =>
        const Center(child: _Illisible('Photo illisible')),
  );
}

class _Illisible extends StatelessWidget {
  const _Illisible(this.texte);

  final String texte;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Icon(
        Icons.image_not_supported_outlined,
        color: TripsColors.muted,
        size: 30,
      ),
      const SizedBox(height: 6),
      Text(
        texte,
        style: const TextStyle(color: TripsColors.muted, fontSize: 15),
      ),
    ],
  );
}

class _SansDocument extends StatelessWidget {
  const _SansDocument(this.texte);

  final String texte;

  @override
  Widget build(BuildContext context) => PaperSheet(
    seed: 13,
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 44),
    child: Center(child: _Illisible(texte)),
  );
}

/// La photo en grand : pincer ou faire rouler la molette pour s'approcher,
/// tourner une photo prise de travers, passer à la suivante.
class _Loupe extends StatefulWidget {
  const _Loupe({
    required this.photos,
    required this.uid,
    required this.partie,
    required this.depart,
  });

  final _Photos photos;
  final String uid;
  final PartieDossier partie;
  final String depart;

  @override
  State<_Loupe> createState() => _LoupeState();
}

class _LoupeState extends State<_Loupe> {
  late String _document = widget.depart;
  final _view = TransformationController();
  var _turns = 0;

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  void _show(String document) => setState(() {
    _document = document;
    _turns = 0;
    _view.value = Matrix4.identity();
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.photos, EspaceAdmin.instance]),
    builder: (context, _) {
      final keys = [
        for (final key in widget.partie.documents(
          EspaceAdmin.instance.dossierDe(widget.uid),
        ))
          if (widget.photos[key] != null) key,
      ];
      final image = widget.photos[_document];
      final index = keys.indexOf(_document);
      return SafeArea(
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        VerificationService.libellesDocuments[_document] ??
                            _document,
                        style: TripsType.display(
                          24,
                          color: TripsColors.paper,
                          height: 1.05,
                        ),
                      ),
                    ),
                    PaperIconButton(
                      icon: Icons.rotate_right_rounded,
                      tooltip: 'Tourner la photo',
                      onPressed: () => setState(() => _turns++),
                    ),
                    const SizedBox(width: 8),
                    PaperIconButton(
                      icon: Icons.close_rounded,
                      tooltip: 'Fermer la photo',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: image == null
                    ? const Center(child: _Illisible('Photo non reçue'))
                    : InteractiveViewer(
                        transformationController: _view,
                        maxScale: 8,
                        child: SizedBox.expand(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: RotatedBox(
                              quarterTurns: _turns,
                              child: _Image(image),
                            ),
                          ),
                        ),
                      ),
              ),
              if (keys.length > 1 && index >= 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      PaperIconButton(
                        icon: Icons.chevron_left_rounded,
                        tooltip: 'Photo précédente',
                        onPressed: () => _show(keys[(index - 1) % keys.length]),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: Text(
                          '${index + 1} sur ${keys.length}',
                          style: TripsType.data(17, color: TripsColors.paper),
                        ),
                      ),
                      PaperIconButton(
                        icon: Icons.chevron_right_rounded,
                        tooltip: 'Photo suivante',
                        onPressed: () => _show(keys[(index + 1) % keys.length]),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

/// Les comptes créés avant les dossiers ne donnaient qu'un lien vers leur
/// pièce.
class _PieceAncienne extends StatelessWidget {
  const _PieceAncienne(this.compte);

  final Compte compte;

  static Uri? lien(Compte account) {
    for (final field in const [
      'pieceIdentiteUrl',
      'documentUrl',
      'identityDocumentUrl',
      'documentIdentiteUrl',
      'urlPieceIdentite',
      'pieceIdentite',
      'identityDocument',
      'documentIdentite',
    ]) {
      final uri = Uri.tryParse(texteDe(account.data[field]));
      if (uri != null && uri.isScheme('https') && uri.host.isNotEmpty) {
        return uri;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final uri = lien(compte);
    if (uri == null) return const _SansDocument('Aucun document fourni.');
    final image = RegExp(
      r'\.(png|jpe?g|webp|gif)$',
      caseSensitive: false,
    ).hasMatch(uri.path);
    return PaperSheet(
      pin: true,
      seed: 14,
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (image) ...[
            SizedBox(
              height: 300,
              width: double.infinity,
              child: InteractiveViewer(
                maxScale: 8,
                child: Image.network(
                  uri.toString(),
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) =>
                      const Center(child: _Illisible('Photo illisible')),
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],
          Text(
            typePieceDe(compte, null),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          PaperButton(
            label: 'Ouvrir le document',
            icon: Icons.open_in_new_rounded,
            tone: PaperTone.paper,
            onPressed: () async {
              final opened = await launchUrl(
                uri,
                mode: LaunchMode.externalApplication,
              );
              if (!opened && context.mounted) {
                annoncer(
                  context,
                  'Le document n’a pas pu être ouvert.',
                  erreur: true,
                );
              }
            },
          ),
        ],
      ),
    );
  }
}

/// Le type de pièce annoncé par le membre.
String typePieceDe(Compte account, Map<String, dynamic>? file) {
  if (texteDe(file?['type_piece']) case final type when type.isNotEmpty) {
    return type;
  }
  for (final field in const [
    'typePiece',
    'typePieceIdentite',
    'identityDocumentType',
    'documentType',
    'pieceIdentite',
  ]) {
    final value = texteDe(account.data[field]);
    if (value.isNotEmpty && !value.contains('://')) return value;
  }
  return 'Pièce non précisée';
}

// -----------------------------------------------------------------------------
// Comparaison et contrôles
// -----------------------------------------------------------------------------

List<ControleVerification> _controles(
  PartieDossier part,
  Compte account,
  Map<String, dynamic>? file,
) {
  if (part == PartieDossier.permis) {
    return VerificationService.controlesPermis(
      user: account.data,
      dossier: file,
      now: DateTime.now(),
    );
  }
  final number = texteDe(file?['numero_piece']);
  final space = EspaceAdmin.instance;
  return VerificationService.controlesIdentite(
    user: account.data,
    dossier: file,
    numeroDejaUtilise:
        number.isNotEmpty &&
        space.comptes.any(
          (other) =>
              other.id != account.id &&
              texteDe(space.dossierDe(other.id)?['numero_piece']) == number,
        ),
    now: DateTime.now(),
  );
}

/// La feuille à lire à côté des photos.
class _Comparaison extends StatelessWidget {
  const _Comparaison({
    required this.partie,
    required this.compte,
    required this.dossier,
  });

  final PartieDossier partie;
  final Compte compte;
  final Map<String, dynamic>? dossier;

  static String _expiry(dynamic value) {
    final date = dateDe(value);
    if (date == null) return 'Non renseignée';
    return '${dateLongue(date)}${date.isBefore(DateTime.now()) ? ' (expirée)' : ''}';
  }

  static String _birth(dynamic value) {
    final date = dateDe(value);
    if (date == null) return 'Non renseignée';
    final now = DateTime.now();
    final passed =
        now.month > date.month ||
        (now.month == date.month && now.day >= date.day);
    return '${dateLongue(date)} (${now.year - date.year - (passed ? 0 : 1)} ans)';
  }

  @override
  Widget build(BuildContext context) {
    final file = dossier ?? const <String, dynamic>{};
    final checks = _controles(partie, compte, dossier);
    final licence = partie == PartieDossier.permis;
    final fullName = '${texteDe(file['prenom'])} ${texteDe(file['nom'])}'
        .trim();
    return PaperSheet(
      seed: 17,
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('À comparer avec les photos', style: TripsType.display(22)),
          const SizedBox(height: 6),
          _Paires([
            ('Nom écrit dans le dossier', texteOu(fullName, 'Non renseigné')),
            ('Nom du profil', compte.nomOu('Non renseigné')),
            if (licence) ...[
              (
                'Numéro du permis',
                texteOu(file['numero_permis'], 'Non renseigné'),
              ),
              ('Expiration', _expiry(file['expiration_permis'])),
            ] else ...[
              ('Naissance', _birth(file['date_naissance'])),
              ('Type de pièce', typePieceDe(compte, dossier)),
              (
                'Numéro de la pièce',
                texteOu(
                  file['numero_piece'],
                  texteOu(compte.data['numeroPiece'], 'Non renseigné'),
                ),
              ),
              ('Expiration', _expiry(file['expiration_piece'])),
            ],
          ]),
          const CutDivider(height: 30),
          Text('Contrôles automatiques', style: TripsType.display(22)),
          const SizedBox(height: 8),
          for (final check in checks) _LigneControle(check),
        ],
      ),
    );
  }
}

/// Ce que l'on sait déjà du membre.
class _LeCompte extends StatelessWidget {
  const _LeCompte({
    required this.partie,
    required this.compte,
    required this.dossier,
  });

  final PartieDossier partie;
  final Compte compte;
  final Map<String, dynamic>? dossier;

  @override
  Widget build(BuildContext context) {
    final file = dossier ?? const <String, dynamic>{};
    final licence = partie == PartieDossier.permis;
    final trust =
        (compte.telephoneVerifie ? 20 : 0) +
        (compte.emailVerifie ? 20 : 0) +
        (compte.verifie ? 40 : 0) +
        (compte.permisVerifie ? 20 : 0);
    return PaperSheet(
      seed: 19,
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Le compte', style: TripsType.display(22)),
          const SizedBox(height: 6),
          _Paires([
            ('Téléphone', texteOu(compte.telephone, 'Non renseigné')),
            ('E-mail', texteOu(compte.email, 'Non renseigné')),
            (
              'Inscription',
              compte.depuis == null ? 'Non datée' : dateLongue(compte.depuis),
            ),
            (
              'Demande reçue',
              horodate(
                dateDe(file[licence ? 'permis_soumis_le' : 'soumis_le']) ??
                    compte.demandeLe,
              ),
            ),
            ('Indice de confiance', '$trust sur 100'),
            ('Identifiant', compte.id),
          ]),
        ],
      ),
    );
  }
}

/// Des informations deux par deux, une par ligne sur téléphone.
class _Paires extends StatelessWidget {
  const _Paires(this.donnees);

  final List<(String, String)> donnees;

  @override
  Widget build(BuildContext context) => Grille(
    min: 160,
    max: 2,
    gap: 2,
    children: [
      for (final (label, value) in donnees) Donnee(label: label, valeur: value),
    ],
  );
}

class _LigneControle extends StatelessWidget {
  const _LigneControle(this.controle);

  final ControleVerification controle;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = controle.ok
        ? (Icons.check_circle_rounded, TripsColors.moss)
        : controle.bloquant
        ? (Icons.cancel_rounded, TripsColors.tomato)
        : (Icons.error_rounded, TripsColors.kraftDark);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 21),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              controle.ok
                  ? controle.libelle
                  : '${majuscule(controle.manque)}'
                        '${controle.bloquant ? '' : ' (à vérifier à l’œil)'}',
              style: TextStyle(
                fontSize: 16,
                height: 1.35,
                fontWeight: controle.ok ? FontWeight.w500 : FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Décisions prises
// -----------------------------------------------------------------------------

/// Une décision de l'historique.
class LigneDecision extends StatelessWidget {
  const LigneDecision(
    this.decision, {
    super.key,
    this.avecNom = true,
    this.onTap,
  });

  final DecisionPrise decision;

  /// Écrit le nom du membre, pour une liste qui en mélange plusieurs.
  final bool avecNom;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final good = decision.titre.contains('valid');
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          avecNom
              ? '${decision.compte.nomOu(decision.compte.email)} : '
                    '${decision.titre.toLowerCase()}'
              : decision.titre,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        if (decision.motif.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            decision.motif,
            style: const TextStyle(fontSize: 16, height: 1.45),
          ),
        ],
        const SizedBox(height: 2),
        Text(
          '${horodate(decision.le)}, par ${decision.par}',
          style: const TextStyle(color: TripsColors.muted, fontSize: 14.5),
        ),
      ],
    );
    final line = Padding(
      padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Transform.rotate(
            angle: math.pi * .02,
            child: Icon(
              good ? Icons.check_rounded : Icons.close_rounded,
              color: good ? TripsColors.moss : TripsColors.tomato,
              size: 24,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(child: text),
        ],
      ),
    );
    return onTap == null
        ? line
        : Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(TripsRadii.md),
              hoverColor: TripsColors.greenTint,
              onTap: onTap,
              child: line,
            ),
          );
  }
}
