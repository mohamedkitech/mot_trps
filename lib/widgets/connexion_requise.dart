import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/apres_connexion.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/widgets/navigation.dart';

/// Demande à un visiteur de se connecter ou de créer un compte. [suite] est ce
/// qu'il retrouvera ensuite.
Future<void> demanderConnexion(
  BuildContext context, {
  required String titre,
  required String texte,
  ApresConnexion? suite,
}) async {
  final route = await montrerFeuille<String>(
    context,
    label: 'la connexion',
    builder: (sheet) => CorpsFeuille(
      titre: titre,
      texte: texte,
      children: [
        PaperButton(
          label: 'Se connecter',
          large: true,
          expanded: true,
          onPressed: () => Navigator.of(sheet).pop('/connexion'),
        ),
        const SizedBox(height: 12),
        PaperButton(
          label: 'Créer un compte',
          tone: PaperTone.sage,
          large: true,
          expanded: true,
          onPressed: () => Navigator.of(sheet).pop('/inscription'),
        ),
      ],
    ),
  );
  if (route == null || !context.mounted) return;
  ApresConnexion.garder(suite);
  allerA(context, route);
}
