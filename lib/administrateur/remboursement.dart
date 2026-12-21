import 'package:material_ui/material_ui.dart';
import 'package:trips/administrateur/demandes.dart';
import 'package:trips/controller/admin_service.dart';

/// Les demandes de remboursement, chacune avec son suivi.
class RemboursementAdm extends StatelessWidget {
  const RemboursementAdm({super.key});

  @override
  Widget build(BuildContext context) =>
      const PageDemandes(TypeDemande.remboursement);
}
