import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/dashboard/app_drawer.dart';
import 'package:trips/papier/page.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';

/// Une adresse qui ne mène à aucune page : on le dit, au lieu de renvoyer
/// sans un mot vers l'accueil.
class PageIntrouvable extends StatelessWidget {
  const PageIntrouvable({super.key, this.adresse});

  /// L'adresse demandée, telle qu'elle a été tapée.
  final String? adresse;

  @override
  Widget build(BuildContext context) {
    final session = TripsSession.instance;
    final shown = adresse?.trim() ?? '';
    return Scaffold(
      backgroundColor: TripsColors.sage,
      body: CustomPaint(
        painter: PaperPainter(paintMat, signature: 'tapis'),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: PaperSheet(
                tape: true,
                padding: const EdgeInsets.fromLTRB(28, 34, 28, 30),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const TripsLogo(size: 40),
                    const SizedBox(height: 18),
                    ExcludeSemantics(
                      child: Text(
                        '404',
                        style: TripsType.display(
                          72,
                          color: TripsColors.tomato,
                          height: 1,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Semantics(
                      header: true,
                      child: Text(
                        'Cette page n’existe pas',
                        textAlign: TextAlign.center,
                        style: TripsType.display(30, height: 1.05),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      shown.isEmpty || shown == '/'
                          ? 'Le lien suivi ne mène à aucune page de YaPlace.'
                          : 'L’adresse « $shown » ne mène à aucune page de '
                                'YaPlace. Le lien a peut-être changé, ou une '
                                'lettre s’est glissée dedans.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 16.5, height: 1.5),
                    ),
                    const SizedBox(height: 24),
                    PaperButton(
                      label: 'Revenir à l’accueil',
                      icon: Icons.home_outlined,
                      large: true,
                      onPressed: () =>
                          Navigator.of(context)
                              .pushNamedAndRemoveUntil('/', (_) => false),
                    ),
                    if (session.signedIn) ...[
                      const SizedBox(height: 14),
                      CutLink(
                        label: 'Aller dans mon espace',
                        onTap: () => Navigator.of(
                          context,
                        ).pushNamedAndRemoveUntil(dashboardRoute, (_) => false),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
