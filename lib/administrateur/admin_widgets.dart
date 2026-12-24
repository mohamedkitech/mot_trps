import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/espace_admin.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/page.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/papier/scenes.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/trips_motion.dart';

/// Le socle des pages de l'administration : gabarit, recherche et filtres,
/// registre, fiches et décisions motivées.

/// Les pages du bureau.
enum OngletAdmin {
  bureau,
  comptes,
  dossiers,
  trajets,
  reservations,
  reclamations,
  problemes,
  remboursements,
  voitures,
  avis,
  villes,
  plafonds,
}

/// La page ouverte. La changer suffit pour naviguer d'un registre à l'autre.
final ongletAdmin = ValueNotifier(OngletAdmin.bureau);

/// « 14 décembre 2026 à 07:30 »
String horodate(DateTime? date) =>
    date == null ? 'Non daté' : '${dateLongue(date)} à ${heureMinute(date)}';

// -----------------------------------------------------------------------------
// Gabarit
// -----------------------------------------------------------------------------

/// Une page de l'administration : décor, titre, puis les blocs. Tant que les
/// [flux] dont elle a besoin ne sont pas lus, des feuilles vierges patientent.
class PageAdmin extends StatelessWidget {
  const PageAdmin({
    super.key,
    required this.titre,
    required this.decor,
    required this.flux,
    required this.builder,
    this.texte,
    this.action,
    this.espace = 26,
  });

  final String titre;
  final Decor decor;
  final List<FluxAdmin> flux;
  final List<Widget> Function(BuildContext context, EspaceAdmin espace) builder;

  /// La phrase sous le titre, d'après les données.
  final String Function(EspaceAdmin espace)? texte;
  final Widget? action;
  final double espace;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: EspaceAdmin.instance,
    builder: (context, _) => LayoutBuilder(
      builder: (context, constraints) {
        final admin = EspaceAdmin.instance;
        final width = constraints.maxWidth;
        final margin = width < 600
            ? 16.0
            : width < 1000
            ? 28.0
            : 44.0;
        final ready = flux.every(admin.charge);
        final failed = flux.any((item) => admin.erreur(item) != null);
        final children = failed
            ? [
                EtatErreur(
                  'Cette page n’a pas pu lire toutes ses données. Vérifiez la '
                  'connexion, puis réessayez.',
                  reessayer: admin.reessayer,
                ),
              ]
            : !ready
            ? const [Chargement(label: 'Lecture du registre')]
            : builder(context, admin);
        return PaperScroll(
          footer: false,
          slivers: [
            SliverToBoxAdapter(
              child: EnTetePage(
                titre: titre,
                decor: decor,
                texte: ready ? texte?.call(admin) : null,
                action: action,
                marge: margin,
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(margin, 34, margin, 80),
              sliver: SliverToBoxAdapter(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: pageMaxWidth),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, child) in children.indexed) ...[
                          if (i > 0) SizedBox(height: espace),
                          RepaintBoundary(child: child),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

// -----------------------------------------------------------------------------
// Recherche et filtres
// -----------------------------------------------------------------------------

/// Un champ de recherche et des étiquettes à choisir, avec leur compte.
class OutilsAdmin<F> extends StatefulWidget {
  const OutilsAdmin({
    super.key,
    required this.indice,
    required this.onRecherche,
    this.filtres = const [],
    this.filtre,
    this.onFiltre,
  });

  /// Ce qu'on peut chercher : « Nom, e-mail ou téléphone ».
  final String indice;

  /// Reçoit le texte sans accents ni majuscules, prêt à comparer.
  final ValueChanged<String> onRecherche;
  final List<(F, String, int)> filtres;
  final F? filtre;
  final ValueChanged<F>? onFiltre;

  @override
  State<OutilsAdmin<F>> createState() => _OutilsAdminState<F>();
}

class _OutilsAdminState<F> extends State<OutilsAdmin<F>> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _search(String value) {
    widget.onRecherche(value.trim().toLowerCase());
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: TextField(
          controller: _text,
          onChanged: _search,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            labelText: 'Rechercher',
            hintText: widget.indice,
            prefixIcon: const Icon(Icons.search_rounded, size: 22),
            suffixIcon: _text.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Effacer la recherche',
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () {
                      _text.clear();
                      _search('');
                    },
                  ),
          ),
        ),
      ),
      if (widget.filtres.isNotEmpty) ...[
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (value, label, count) in widget.filtres)
              PaperChoice(
                label: label,
                compte: count,
                selected: value == widget.filtre,
                onTap: () => widget.onFiltre?.call(value),
              ),
          ],
        ),
      ],
    ],
  );
}

// -----------------------------------------------------------------------------
// Registre
// -----------------------------------------------------------------------------

/// Une action proposée au bout d'une ligne.
class ActionLigne {
  const ActionLigne(this.icone, this.label, this.onTap, {this.danger = false});

  final IconData icone;
  final String label;
  final VoidCallback onTap;
  final bool danger;
}

/// Un registre : une grande feuille réglée sur ordinateur, une fiche par ligne
/// sur téléphone.
class Registre<T> extends StatefulWidget {
  const Registre({
    super.key,
    required this.elements,
    required this.colonnes,
    required this.cellules,
    required this.vide,
    required this.nom,
    this.noms,
    this.actions,
    this.onOuvrir,
    this.occupe,
    this.parPage = 12,
    this.sous = 800,
  });

  /// Déjà filtrés et triés.
  final List<T> elements;

  /// Le titre et la part de largeur de chaque colonne.
  final List<(String, int)> colonnes;

  /// Une cellule par colonne. La première identifie la ligne.
  final List<Widget> Function(T element) cellules;

  /// Affiché quand il n'y a aucun élément.
  final Widget vide;

  /// « trajet », et son pluriel s'il est irrégulier.
  final String nom;
  final String? noms;
  final List<ActionLigne> Function(T element)? actions;
  final ValueChanged<T>? onOuvrir;

  /// Une action est en cours sur cette ligne.
  final bool Function(T element)? occupe;
  final int parPage;

  /// Largeur sous laquelle chaque ligne devient une fiche.
  final double sous;

  @override
  State<Registre<T>> createState() => _RegistreState<T>();
}

class _RegistreState<T> extends State<Registre<T>> {
  late int _shown = widget.parPage;

  @override
  Widget build(BuildContext context) {
    final items = widget.elements;
    if (items.isEmpty) return widget.vide;
    final shown = math.min(_shown, items.length);
    final left = items.length - shown;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < widget.sous;
        return PaperSheet(
          seed: 9,
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 6 : 14,
            vertical: compact ? 6 : 12,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!compact)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                  child: Row(
                    children: [
                      for (final (label, flex) in widget.colonnes)
                        Expanded(
                          flex: flex,
                          child: Text(
                            label,
                            style: const TextStyle(
                              color: TripsColors.muted,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      if (widget.actions != null) const SizedBox(width: 44),
                    ],
                  ),
                ),
              for (final (i, item) in items.take(shown).indexed) ...[
                if (i > 0 || !compact) const _Reglure(),
                FadeSlideIn(
                  delay: FadeSlideIn.stagger(
                    i % widget.parPage,
                    stepMs: 35,
                    baseMs: 0,
                  ),
                  offset: const Offset(0, 12),
                  duration: const Duration(milliseconds: 420),
                  child: _Ligne<T>(
                    registre: widget,
                    item: item,
                    seule: compact,
                  ),
                ),
              ],
              const _Reglure(),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 18,
                  runSpacing: 12,
                  children: [
                    Text(
                      left == 0
                          ? pluriel(
                              items.length,
                              widget.nom,
                              plusieurs: widget.noms,
                            )
                          : '$shown sur ${pluriel(items.length, widget.nom, plusieurs: widget.noms)}',
                      style: const TextStyle(
                        color: TripsColors.muted,
                        fontSize: 14.5,
                      ),
                    ),
                    if (left > 0)
                      PaperButton(
                        label: 'Afficher la suite',
                        icon: Icons.expand_more_rounded,
                        tone: PaperTone.paper,
                        onPressed: () =>
                            setState(() => _shown += widget.parPage * 2),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Reglure extends StatelessWidget {
  const _Reglure();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(horizontal: 14),
    child: SizedBox(
      height: 2,
      width: double.infinity,
      child: CustomPaint(painter: _ReglurePainter()),
    ),
  );
}

class _ReglurePainter extends CustomPainter {
  const _ReglurePainter();

  @override
  void paint(Canvas canvas, Size size) => paintCutLine(canvas, [
    Offset(0, size.height / 2),
    Offset(size.width, size.height / 2),
  ], opacity: .24);

  @override
  bool shouldRepaint(_ReglurePainter oldDelegate) => false;
}

class _Ligne<T> extends StatelessWidget {
  const _Ligne({
    required this.registre,
    required this.item,
    required this.seule,
  });

  final Registre<T> registre;
  final T item;

  /// Une fiche, au lieu d'une ligne de tableau.
  final bool seule;

  @override
  Widget build(BuildContext context) {
    final cells = registre.cellules(item);
    final actions = registre.actions?.call(item) ?? const <ActionLigne>[];
    final busy = registre.occupe?.call(item) ?? false;
    final Widget? menu = registre.actions == null
        ? null
        : SizedBox(
            width: 44,
            child: busy
                ? const Center(
                    child: SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.6,
                        color: TripsColors.tomato,
                      ),
                    ),
                  )
                : actions.isEmpty
                ? null
                : MenuLigne(actions),
          );
    final content = seule
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: cells.first),
                  ?menu,
                ],
              ),
              if (cells.length > 1) ...[
                const SizedBox(height: 14),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final half = (constraints.maxWidth - 16) / 2;
                    return Wrap(
                      spacing: 16,
                      runSpacing: 14,
                      children: [
                        for (var i = 1; i < cells.length; i++)
                          SizedBox(
                            width: half < 138 ? constraints.maxWidth : half,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  registre.colonnes[i].$1,
                                  style: const TextStyle(
                                    color: TripsColors.muted,
                                    fontSize: 13.5,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                cells[i],
                              ],
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ],
          )
        : Row(
            children: [
              for (final (i, cell) in cells.indexed)
                Expanded(
                  flex: registre.colonnes[i].$2,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 18),
                    child: Align(alignment: Alignment.centerLeft, child: cell),
                  ),
                ),
              ?menu,
            ],
          );
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(TripsRadii.md),
        hoverColor: TripsColors.greenTint,
        onTap: registre.onOuvrir == null
            ? null
            : () => registre.onOuvrir!(item),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 14,
            vertical: seule ? 16 : 13,
          ),
          child: content,
        ),
      ),
    );
  }
}

/// Les trois points au bout d'une ligne.
class MenuLigne extends StatelessWidget {
  const MenuLigne(this.actions, {super.key});

  final List<ActionLigne> actions;

  @override
  Widget build(BuildContext context) => PopupMenuButton<ActionLigne>(
    tooltip: 'Actions',
    icon: const Icon(Icons.more_horiz_rounded, size: 23),
    onSelected: (action) => action.onTap(),
    itemBuilder: (_) => [
      for (final action in actions)
        PopupMenuItem(
          value: action,
          child: Row(
            children: [
              Icon(
                action.icone,
                size: 21,
                color: action.danger ? TripsColors.danger : TripsColors.ink,
              ),
              const SizedBox(width: 13),
              Flexible(
                child: Text(
                  action.label,
                  style: TextStyle(
                    color: action.danger ? TripsColors.danger : TripsColors.ink,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

// -----------------------------------------------------------------------------
// Cellules
// -----------------------------------------------------------------------------

/// Un membre : portrait, nom, et une précision dessous.
class CelluleCompte extends StatelessWidget {
  const CelluleCompte(
    this.id, {
    super.key,
    this.secours = 'Compte inconnu',
    this.detail,
    this.taille = 42,
  });

  final String id;

  /// Une adresse e-mail ou un rôle, si le compte n'existe plus.
  final String secours;
  final String? detail;
  final double taille;

  @override
  Widget build(BuildContext context) {
    final admin = EspaceAdmin.instance;
    final name = admin.nomDe(id, secours: secours);
    return Row(
      children: [
        PaperAvatar(
          name,
          size: taille,
          verified: admin.compte(id)?.verifie ?? false,
        ),
        const SizedBox(width: 12),
        Expanded(child: CelluleTexte(name, detail: detail)),
      ],
    );
  }
}

/// Un texte en gras et une précision dessous.
class CelluleTexte extends StatelessWidget {
  const CelluleTexte(this.texte, {super.key, this.detail});

  final String texte;
  final String? detail;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        texte,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: TripsColors.ink,
          fontSize: 15.5,
          height: 1.3,
          fontWeight: FontWeight.w700,
        ),
      ),
      if (detail case final detail? when detail.isNotEmpty) ...[
        const SizedBox(height: 2),
        Text(
          detail,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: TripsColors.muted,
            fontSize: 14,
            height: 1.35,
          ),
        ),
      ],
    ],
  );
}

// -----------------------------------------------------------------------------
// Fiches et décisions
// -----------------------------------------------------------------------------

/// Une partie d'une fiche : un titre, puis des informations sur deux colonnes.
class SectionFiche extends StatelessWidget {
  const SectionFiche(
    this.titre, {
    super.key,
    required this.children,
    this.min = 220,
  });

  final String titre;
  final List<Widget> children;

  /// Largeur minimale d'une colonne.
  final double min;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      const CutDivider(height: 34),
      Semantics(header: true, child: Text(titre, style: TripsType.display(22))),
      const SizedBox(height: 6),
      Grille(min: min, gap: 4, max: 2, children: children),
    ],
  );
}

/// Demande pourquoi, avant une décision qui sera lue par quelqu'un. Renvoie
/// `null` si la personne renonce.
Future<String?> demanderMotif(
  BuildContext context, {
  required String titre,
  required String texte,
  required String action,
  String label = 'Motif',
  List<String> suggestions = const [],
  bool facultatif = false,
  bool danger = true,
}) => montrerFeuille<String>(
  context,
  label: 'la décision',
  largeur: 540,
  builder: (context) => _FeuilleMotif(
    titre: titre,
    texte: texte,
    action: action,
    label: label,
    suggestions: suggestions,
    facultatif: facultatif,
    danger: danger,
  ),
);

class _FeuilleMotif extends StatefulWidget {
  const _FeuilleMotif({
    required this.titre,
    required this.texte,
    required this.action,
    required this.label,
    required this.suggestions,
    required this.facultatif,
    required this.danger,
  });

  final String titre;
  final String texte;
  final String action;
  final String label;
  final List<String> suggestions;
  final bool facultatif;
  final bool danger;

  @override
  State<_FeuilleMotif> createState() => _FeuilleMotifState();
}

class _FeuilleMotifState extends State<_FeuilleMotif> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _reason,
    builder: (context, _) {
      final text = _reason.text.trim();
      return CorpsFeuille(
        titre: widget.titre,
        texte: widget.texte,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Retour'),
          ),
          PaperButton(
            label: widget.action,
            tone: widget.danger ? PaperTone.tomato : PaperTone.forest,
            onPressed: text.isEmpty && !widget.facultatif
                ? null
                : () => Navigator.of(context).pop(text),
          ),
        ],
        children: [
          if (widget.suggestions.isNotEmpty) ...[
            Wrap(
              spacing: 9,
              runSpacing: 9,
              children: [
                for (final suggestion in widget.suggestions)
                  PaperChoice(
                    label: suggestion,
                    selected: text == suggestion,
                    onTap: () => _reason.text = suggestion,
                  ),
              ],
            ),
            const SizedBox(height: 18),
          ],
          TextField(
            controller: _reason,
            minLines: 2,
            maxLines: 5,
            maxLength: 400,
            decoration: InputDecoration(
              labelText: widget.facultatif
                  ? '${widget.label} (facultatif)'
                  : widget.label,
              alignLabelWithHint: true,
            ),
          ),
        ],
      );
    },
  );
}

/// Exécute une action d'administration et dit ce qui s'est passé. Renvoie
/// `true` si elle a réussi.
Future<bool> executer(
  BuildContext context,
  Future<void> Function() operation, {
  required String succes,
}) async {
  var message = succes;
  var done = false;
  try {
    await operation();
    done = true;
  } on StateError catch (error) {
    message = error.message;
  } on FirebaseException catch (error) {
    message = error.code == 'permission-denied'
        ? 'Votre compte n’a pas le droit de faire cela.'
        : 'L’action a échoué (${error.message ?? error.code}). Réessayez dans '
              'un instant.';
  } on TimeoutException {
    message = 'Le serveur ne répond pas. Réessayez dans un instant.';
  }
  if (context.mounted) annoncer(context, message, erreur: !done);
  return done;
}
