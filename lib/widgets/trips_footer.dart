import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/defilement.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/page.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/navigation.dart';
import 'package:url_launcher/url_launcher.dart';

final tripsNavigatorKey = GlobalKey<NavigatorState>();

/// Comptes officiels. Un réseau sans adresse n'est pas affiché : renseignez
/// l'adresse ici pour faire apparaître son lien.
const _socialUrls = <String, String>{
  'Facebook': '',
  'Instagram': '',
  'X (Twitter)': '',
  'LinkedIn': '',
  'TikTok': '',
  'YouTube': '',
};

const _helpLinks = [
  ('Questions fréquentes', '/contact'),
  ('Écrire à l’équipe', '/contact'),
  ('À propos de YaPlace', '/propos'),
];

const _legalLinks = [
  ('Conditions d’utilisation', '/condition'),
  ('Confidentialité', '/politique'),
];

const _memberLinks = [
  ('Tableau de bord', '/dashboard'),
  ('Chercher un trajet', '/rechercher'),
  ('Publier un trajet', '/annonce'),
  ('Mes réservations', '/reservation'),
  ('Mes trajets', '/trajets'),
  ('Mon profil', '/profil'),
];

const _visitorLinks = [
  ('Accueil', '/visiteur'),
  ('Chercher un trajet', '/rechercher'),
  ('Publier un trajet', '/annonce'),
  ('Se connecter', '/connexion'),
  ('Créer un compte', '/inscription'),
];

/// Pied de page : la feuille claire est déchirée, la nuit apparaît dessous et
/// la voiture rentre à mesure qu'on arrive en bas de la page.
Widget buildTripsFooter(BuildContext context) => const _Footer();

class _Footer extends StatefulWidget {
  const _Footer();

  @override
  State<_Footer> createState() => _FooterState();
}

class _FooterState extends State<_Footer> {
  final _car = CarSprites();

  @override
  void dispose() {
    _car.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 820;
    final margin = pageMargin(context);
    final slogan = Text(
      'Coupez les frais,\npas la route.',
      style: TripsType.display(
        (width * .062).clamp(38, 78),
        color: TripsColors.paper,
        height: .94,
      ),
    );
    return Semantics(
      container: true,
      label: 'Pied de page',
      child: CustomPaint(
        painter: PaperPainter((canvas, size) {
          // Le bord déchiré laisse voir la fibre du papier.
          final fibre = tornEdge(width: size.width, y: 17, seed: 4);
          final edge = tornEdge(
            width: size.width,
            y: 25,
            seed: 9,
            amplitude: 5,
          );
          Path under(List<Offset> points) => Path()
            ..addPolygon([
              ...points,
              Offset(size.width, size.height),
              Offset(0, size.height),
            ], true);
          paintPaper(
            canvas,
            under(fibre),
            TripsColors.sageLight,
            shadows: const [
              BoxShadow(
                color: Color(0x301C2216),
                blurRadius: 9,
                offset: Offset(0, -3),
              ),
            ],
          );
          paintPaper(canvas, under(edge), TripsColors.night, shadows: const []);
        }, signature: width),
        child: ListenableBuilder(
          listenable: TripsSession.instance,
          builder: (context, _) {
            final signedIn = TripsSession.instance.signedIn;
            final columns = [
              _LinkColumn(
                title: signedIn ? 'Mon espace' : 'Commencer',
                links: signedIn ? _memberLinks : _visitorLinks,
              ),
              const _LinkColumn(title: 'Aide', links: _helpLinks),
              const _LinkColumn(title: 'Règles', links: _legalLinks),
            ];
            final socials = [
              for (final MapEntry(:key, :value) in _socialUrls.entries)
                if (value.isNotEmpty)
                  CutLink(
                    label: key,
                    size: 14,
                    color: TripsColors.sageLight,
                    onTap: () => launchUrl(
                      Uri.parse(value),
                      mode: LaunchMode.externalApplication,
                    ),
                  ),
            ];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    margin,
                    compact ? 76 : 100,
                    margin,
                    compact ? 30 : 44,
                  ),
                  child: compact
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            slogan,
                            const SizedBox(height: 34),
                            Wrap(
                              spacing: 44,
                              runSpacing: 28,
                              children: columns,
                            ),
                          ],
                        )
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: slogan),
                            for (final column in columns) ...[
                              SizedBox(width: width < 1100 ? 34 : 56),
                              column,
                            ],
                          ],
                        ),
                ),
                SizedBox(
                  height: compact ? 130 : 170,
                  child: _NightRoad(car: _car),
                ),
                Container(
                  color: TripsColors.night,
                  padding: EdgeInsets.fromLTRB(margin, 16, margin, 20),
                  child: Wrap(
                    spacing: 28,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '© ${DateTime.now().year} YaPlace · Yamoussoukro, Côte d’Ivoire',
                        style: const TextStyle(
                          color: TripsColors.sageLight,
                          fontSize: 13.5,
                        ),
                      ),
                      ...socials,
                      CutLink(
                        label: 'contact@yaplace.ci',
                        size: 13.5,
                        color: TripsColors.sageLight,
                        onTap: () =>
                            launchUrl(Uri.parse('mailto:contact@yaplace.ci')),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _LinkColumn extends StatelessWidget {
  const _LinkColumn({required this.title, required this.links});

  final String title;
  final List<(String, String)> links;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(title, style: TripsType.display(19, color: TripsColors.sage)),
      const SizedBox(height: 8),
      for (final (label, route) in links)
        CutLink(
          label: label,
          size: 14.5,
          color: TripsColors.paper,
          onTap: () {
            if (ModalRoute.of(context)?.settings.name == route) return;
            allerA(context, route);
          },
        ),
    ],
  );
}

/// La route de nuit. La voiture avance avec le défilement.
class _NightRoad extends StatefulWidget {
  const _NightRoad({required this.car});

  final CarSprites car;

  @override
  State<_NightRoad> createState() => _NightRoadState();
}

class _NightRoadState extends State<_NightRoad> {
  PaperSprite? _hills;
  Size _hillsSize = Size.zero;

  @override
  void dispose() {
    _hills?.dispose();
    super.dispose();
  }

  PaperSprite _landscape(Size size) {
    if (_hills != null && _hillsSize == size) return _hills!;
    _hills?.dispose();
    _hillsSize = size;
    return _hills = PaperSprite(Offset.zero & size, (canvas) {
      final pen = PaperPen(canvas);
      final road = size.height - 22;
      Path hill(int seed, double top, double height, double wave) {
        final path = Path()..moveTo(-10, size.height);
        for (var x = -10.0; x <= size.width + 20; x += 18) {
          path.lineTo(x, top - hillHeight(x, seed, height, wave));
        }
        return path
          ..lineTo(size.width + 20, size.height)
          ..close();
      }

      pen
        ..circle(Offset(size.width * .8, 44), 26, TripsColors.paper, lift: 5)
        ..piece(hill(3, road - 30, 46, 420), TripsColors.greenDark, lift: 5);
      for (
        var x = 70.0;
        x < size.width;
        x += 210 + 90 * paperNoise(3, x ~/ 9)
      ) {
        pen.at(
          Offset(x, road - 8),
          () => paintTree(canvas, seed: x.round(), color: TripsColors.forest),
          s: .5 + .12 * paperNoise(8, x ~/ 7),
        );
      }
      pen.piece(hill(8, road - 8, 16, 300), TripsColors.forest, lift: 4);
      canvas.drawRect(
        Rect.fromLTRB(0, road - 2, size.width, size.height),
        Paint()..color = const Color(0xFF171D10),
      );
      paintCutLine(
        canvas,
        [Offset(0, road + 9), Offset(size.width, road + 9)],
        color: TripsColors.sage,
        width: 2,
        dash: 18,
        gap: 14,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final position = Scrollable.maybeOf(context)?.position;
    final ratio = spriteRatio(context);
    return RepaintBoundary(
      child: CustomPaint(
        painter: PaperPainter(repaint: position, (canvas, size) {
          _landscape(size).paint(canvas, scale: math.min(ratio, 1.5));
          var t = .5;
          if (position != null &&
              position.hasPixels &&
              position.hasContentDimensions) {
            // De l'apparition du pied de page jusqu'au bas de la page.
            final left = position.maxScrollExtent - position.pixels;
            t = 1 - (left / (position.viewportDimension * .7)).clamp(0.0, 1.0);
          }
          final scale = size.height / 250;
          final x = -120 * scale + (size.width * .62 + 120 * scale) * t;
          canvas
            ..save()
            ..translate(x, size.height - 8)
            ..scale(scale);
          // Les phares.
          canvas.drawPath(
            Path()..addPolygon(const [
              Offset(112, -52),
              Offset(390, -78),
              Offset(390, 6),
              Offset(112, -40),
            ], true),
            Paint()
              ..shader = const LinearGradient(
                colors: [Color(0x66F7F5EF), Color(0x00F7F5EF)],
              ).createShader(const Rect.fromLTRB(112, -78, 390, 6)),
          );
          widget.car.paint(
            canvas,
            scale: scale * ratio,
            roll: x / scale,
            bounce: math.sin(x / 34) * 1.2,
          );
          canvas.restore();
        }),
      ),
    );
  }
}
