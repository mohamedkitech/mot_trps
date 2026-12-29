import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/espace_membre.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/avis.dart';

/// Les autres membres : leur nom dans une liste, leur profil dans une feuille.

/// Reconstruit [builder] quand les données du compte changent.
class SuiviEspace extends StatelessWidget {
  const SuiviEspace({super.key, required this.builder});

  final Widget Function(BuildContext context, EspaceMembre espace) builder;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: EspaceMembre.instance,
    builder: (context, _) => builder(context, EspaceMembre.instance),
  );
}

/// Sous le conducteur, pour un visiteur : son nom et ses avis sont réservés
/// aux membres.
const profilApresConnexion = 'Profil visible une fois connecté';

/// Un membre sur une ligne : portrait, nom, note. Ouvre son profil.
class LigneMembre extends StatelessWidget {
  const LigneMembre({
    super.key,
    required this.id,
    required this.role,
    this.secours = '',
    this.detail,
    this.taille = 46,
    this.action,
    this.encre = TripsColors.ink,
  });

  final String id;

  /// « Conducteur » ou « Passager » : sert de nom tant que le profil manque.
  final String role;

  /// Une adresse e-mail connue par ailleurs, si le profil n'a pas de nom.
  final String secours;

  /// Remplace la note sous le nom.
  final String? detail;
  final double taille;
  final Widget? action;
  final Color encre;

  @override
  Widget build(BuildContext context) => SuiviEspace(
    builder: (context, espace) {
      final member = espace.membre(id);
      final name = member.nomOu(
        secours.isEmpty ? role : secours.split('@').first,
      );
      return Row(
        children: [
          Expanded(
            child: Semantics(
              button: true,
              label: 'Voir le profil de $name',
              child: InkWell(
                onTap: id.isEmpty
                    ? null
                    : () => unawaited(voirMembre(context, id, role: role)),
                borderRadius: BorderRadius.circular(TripsRadii.sm),
                child: Row(
                  children: [
                    PaperAvatar(name, size: taille, verified: member.verifie),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: encre,
                              fontSize: 16,
                              height: 1.25,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          if (detail case final detail?)
                            Text(
                              detail,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: encre == TripsColors.ink
                                    ? TripsColors.muted
                                    : encre,
                                fontSize: 14,
                                height: 1.3,
                              ),
                            )
                          else
                            NoteMembre(id: id, encre: encre),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (action != null) ...[const SizedBox(width: 10), action!],
        ],
      );
    },
  );
}

/// La note moyenne d'un membre, calculée sur ses avis.
class NoteMembre extends StatefulWidget {
  const NoteMembre({super.key, required this.id, this.encre = TripsColors.ink});

  final String id;
  final Color encre;

  @override
  State<NoteMembre> createState() => _NoteMembreState();
}

class _NoteMembreState extends State<NoteMembre> {
  late Future<List<Avis>> _reviews = EspaceMembre.instance.avisSur(widget.id);

  @override
  void didUpdateWidget(NoteMembre oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id) {
      _reviews = EspaceMembre.instance.avisSur(widget.id);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Avis>>(
    future: _reviews,
    builder: (context, snapshot) {
      final style = TextStyle(
        color: widget.encre == TripsColors.ink
            ? TripsColors.muted
            : widget.encre,
        fontSize: 14,
        height: 1.3,
      );
      final reviews = snapshot.data;
      if (reviews == null) return Text(' ', style: style);
      if (reviews.isEmpty) return Text('Pas encore d’avis', style: style);
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.star_rounded, color: TripsColors.tomato, size: 17),
          const SizedBox(width: 4),
          Text(
            noteSur5(moyenneDe(reviews)),
            style: style.copyWith(
              color: widget.encre,
              fontWeight: FontWeight.w700,
            ),
          ),
          Flexible(
            child: Text(
              ' · ${pluriel(reviews.length, 'avis', plusieurs: 'avis')}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
        ],
      );
    },
  );
}

/// Ouvre le profil public d'un membre : qui il est, et ce qu'on dit de lui.
Future<void> voirMembre(
  BuildContext context,
  String id, {
  required String role,
}) => montrerFeuille<void>(
  context,
  label: 'le profil',
  largeur: 580,
  builder: (context) => SuiviEspace(
    builder: (context, espace) => _ProfilMembre(
      member: espace.membre(id),
      role: role,
      reviews: espace.avisSur(id),
    ),
  ),
);

class _ProfilMembre extends StatelessWidget {
  const _ProfilMembre({
    required this.member,
    required this.role,
    required this.reviews,
  });

  final Membre member;
  final String role;
  final Future<List<Avis>> reviews;

  @override
  Widget build(BuildContext context) {
    final since = moisAnnee(member.depuis);
    final name = member.nomOu(role);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PaperAvatar(name, size: 76, verified: member.verifie),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: TripsType.display(30, height: 1.02)),
                  const SizedBox(height: 6),
                  Text(
                    [
                      if (member.ville.isNotEmpty) member.ville,
                      if (since.isNotEmpty) 'membre depuis $since',
                      if (member.ville.isEmpty && since.isEmpty) role,
                    ].join(', '),
                    style: const TextStyle(
                      color: TripsColors.muted,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (member.verifie)
                        const PaperTag(
                          'Compte vérifié',
                          icon: Icons.verified_user_outlined,
                          hole: false,
                        )
                      else if (member.charge)
                        const PaperTag(
                          'Identité non vérifiée',
                          tone: TagTone.kraft,
                          hole: false,
                        ),
                      if (member.permisVerifie)
                        const PaperTag(
                          'Permis vérifié',
                          icon: Icons.badge_outlined,
                          hole: false,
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
        ),
        if (member.bio.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(
            member.bio,
            style: const TextStyle(
              color: TripsColors.inkSoft,
              fontSize: 16.5,
              height: 1.5,
            ),
          ),
        ],
        const CutDivider(height: 46),
        FutureBuilder<List<Avis>>(
          future: reviews,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const EtatErreur(
                'Les avis n’ont pas pu être lus. Fermez cette feuille et '
                'rouvrez-la pour réessayer.',
              );
            }
            final reviews = snapshot.data;
            if (reviews == null) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 18),
                child: Center(child: PaperLoader(label: 'Lecture des avis')),
              );
            }
            if (reviews.isEmpty) {
              return Text(
                'Personne n’a encore laissé d’avis sur $name.',
                style: const TextStyle(color: TripsColors.muted, fontSize: 16),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BilanAvis(reviews, compact: true),
                const SizedBox(height: 22),
                for (final avis in reviews.take(4)) ...[
                  CarteAvis(avis, plat: true),
                  const SizedBox(height: 12),
                ],
                if (reviews.length > 4)
                  Text(
                    'et ${pluriel(reviews.length - 4, 'autre avis', plusieurs: 'autres avis')}',
                    style: const TextStyle(
                      color: TripsColors.muted,
                      fontSize: 15,
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
