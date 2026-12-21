import 'package:material_ui/material_ui.dart';
import 'package:trips/administrateur/demandes.dart';
import 'package:trips/controller/admin_service.dart';

/// Les réclamations des voyageurs, chacune avec son suivi.
class ReclamationAdm extends StatelessWidget {
  const ReclamationAdm({super.key});

  @override
  Widget build(BuildContext context) =>
      const PageDemandes(TypeDemande.reclamation);
}
