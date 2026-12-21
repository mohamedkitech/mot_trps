import 'package:material_ui/material_ui.dart';
import 'package:trips/administrateur/demandes.dart';
import 'package:trips/controller/admin_service.dart';

/// Les problèmes signalés sur les voyages, chacun avec son suivi.
class ProblemeAdm extends StatelessWidget {
  const ProblemeAdm({super.key});

  @override
  Widget build(BuildContext context) =>
      const PageDemandes(TypeDemande.probleme);
}
