import 'package:material_ui/material_ui.dart';
import 'package:trips/administrateur/admin_widgets.dart';
import 'package:trips/administrateur/avis.dart';
import 'package:trips/administrateur/bureau.dart';
import 'package:trips/administrateur/coquille.dart';
import 'package:trips/administrateur/plafonds.dart';
import 'package:trips/administrateur/probleme.dart';
import 'package:trips/administrateur/reclamation.dart';
import 'package:trips/administrateur/remboursement.dart';
import 'package:trips/administrateur/reservation.dart';
import 'package:trips/administrateur/trajets.dart';
import 'package:trips/administrateur/utilisateurs.dart';
import 'package:trips/administrateur/verification.dart';
import 'package:trips/administrateur/villes.dart';
import 'package:trips/administrateur/voiture.dart';

/// L'espace d'administration.
class HomeAdmin extends StatelessWidget {
  const HomeAdmin({super.key});

  @override
  Widget build(BuildContext context) => const CoquilleAdmin(
    pages: {
      OngletAdmin.bureau: BureauAdmin(),
      OngletAdmin.dossiers: VerificationAdm(),
      OngletAdmin.comptes: UtilisateursAdm(),
      OngletAdmin.trajets: TrajetsAdmin(),
      OngletAdmin.reservations: ReservationAdm(),
      OngletAdmin.reclamations: ReclamationAdm(),
      OngletAdmin.problemes: ProblemeAdm(),
      OngletAdmin.remboursements: RemboursementAdm(),
      OngletAdmin.voitures: VoitureAdm(),
      OngletAdmin.avis: AvisAdm(),
      OngletAdmin.villes: VillesAdn(),
      OngletAdmin.plafonds: PlafondsAdmin(),
    },
  );
}
