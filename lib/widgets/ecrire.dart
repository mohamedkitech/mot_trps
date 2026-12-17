import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/espace_membre.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/message_notifier.dart';
import 'package:trips/controller/message_service.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/dashboard/messagerie.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/membre.dart';

/// Ouvrir une discussion depuis un billet ou une feuille de route.

/// Écrit à l'autre personne de la réservation : au conducteur si je suis le
/// passager, au passager si je conduis.
Future<void> ecrire(BuildContext context, Resa resa) async {
  final me = EspaceMembre.instance.uid;
  final drives = resa.conducteurId == me;
  final contact = drives ? resa.passagerId : resa.conducteurId;
  if (contact.isEmpty || resa.trajetId.isEmpty) {
    annoncer(
      context,
      'Cette réservation ne dit pas à qui écrire.',
      erreur: true,
    );
    return;
  }
  final known = EspaceMembre.instance.membre(contact);
  final email = drives ? resa.passagerEmail : resa.conducteurEmail;
  final name = known.charge
      ? known.nomOu(
          email.isEmpty
              ? (drives ? 'Passager' : 'Conducteur')
              : email.split('@').first,
        )
      : await MessageNotifier.instance.contactName(contact);
  if (!context.mounted) return;
  await Messagerie.ouvrir(
    context,
    conversation: TripConversation(
      tripId: resa.trajetId,
      reservationId: resa.id,
      driverId: resa.conducteurId,
      passengerId: resa.passagerId,
      route: '${resa.route}, ${dateCourte(resa.departLe)}',
    ),
    userId: me,
    contactName: name,
  );
}

/// Écrit à un passager du trajet. S'ils sont plusieurs, on choisit.
Future<void> ecrireAuxPassagers(BuildContext context, Trajet trajet) async {
  final riders = <String, Resa>{
    for (final resa in EspaceMembre.instance.passagersDe(trajet.id))
      if (resa.passagerId.isNotEmpty) resa.passagerId: resa,
  }.values.toList();
  if (riders.isEmpty) {
    annoncer(context, 'Personne n’a encore réservé sur ce trajet.');
    return;
  }
  if (riders.length == 1) return ecrire(context, riders.single);
  final chosen = await montrerFeuille<Resa>(
    context,
    label: 'le choix du passager',
    builder: (context) => CorpsFeuille(
      titre: 'À qui écrire ?',
      children: [
        ListenableBuilder(
          listenable: MessageNotifier.instance,
          builder: (context, _) => Column(
            children: [
              for (final resa in riders)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _Passager(
                    resa,
                    onTap: () => Navigator.of(context).pop(resa),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
  if (chosen != null && context.mounted) await ecrire(context, chosen);
}

class _Passager extends StatelessWidget {
  const _Passager(this.resa, {required this.onTap});

  final Resa resa;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final unread = MessageNotifier.instance.conversations
        .where(
          (item) =>
              item.conversation.tripId == resa.trajetId &&
              item.conversation.passengerId == resa.passagerId,
        )
        .fold(0, (total, item) => total + item.unread);
    return PaperSheet(
      color: TripsColors.paper,
      shadows: TripsShadows.soft,
      seed: resa.id.length,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      onTap: onTap,
      child: SuiviEspace(
        builder: (context, espace) {
          final member = espace.membre(resa.passagerId);
          final name = member.nomOu(
            resa.passagerEmail.isEmpty
                ? 'Passager'
                : resa.passagerEmail.split('@').first,
          );
          return Row(
            children: [
              PaperAvatar(name, size: 44, verified: member.verifie),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: TripsColors.ink,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      pluriel(resa.places, 'place'),
                      style: const TextStyle(
                        color: TripsColors.muted,
                        fontSize: 14.5,
                      ),
                    ),
                  ],
                ),
              ),
              if (unread > 0) ...[
                PaperCount(unread),
                const SizedBox(width: 10),
              ],
              const Icon(Icons.arrow_forward_rounded, size: 21),
            ],
          );
        },
      ),
    );
  }
}
