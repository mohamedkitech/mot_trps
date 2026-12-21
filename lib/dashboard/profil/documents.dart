import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';

/// Demande une photo pour le document [cle]. `null` si la personne renonce.
typedef ChoisirPhoto = Future<Uint8List?> Function(
  BuildContext context,
  String cle,
);

/// Appareil photo ou galerie, selon ce que l'appareil permet.
Future<Uint8List?> choisirPhoto(BuildContext context, String cle) async {
  final picker = ImagePicker();
  var source = ImageSource.gallery;
  if (picker.supportsImageSource(ImageSource.camera)) {
    final choice = await montrerFeuille<ImageSource>(
      context,
      label: 'le choix de la photo',
      largeur: 420,
      builder: (context) => CorpsFeuille(
        titre: 'Ajouter la photo',
        children: [
          PaperButton(
            label: 'Prendre une photo',
            icon: Icons.photo_camera_outlined,
            expanded: true,
            onPressed: () => Navigator.of(context).pop(ImageSource.camera),
          ),
          const SizedBox(height: 12),
          PaperButton(
            label: 'Choisir dans la galerie',
            icon: Icons.photo_library_outlined,
            tone: PaperTone.paper,
            expanded: true,
            onPressed: () => Navigator.of(context).pop(ImageSource.gallery),
          ),
        ],
      ),
    );
    if (choice == null) return null;
    source = choice;
  }
  // Réduite dès le choix : l'envoi est plus rapide et la pièce reste lisible.
  final file = await picker.pickImage(
    source: source,
    maxWidth: 1600,
    maxHeight: 1600,
    imageQuality: 75,
  );
  return file?.readAsBytes();
}

/// Ce qu'il faut voir sur chaque photo.
const _conseils = {
  'piece_recto': 'Le côté avec votre photo, les quatre coins visibles.',
  'piece_verso': 'L’autre côté, bien à plat et sans reflet.',
  'selfie': 'Votre visage et la pièce, nets tous les deux.',
  'permis_recto': 'Le côté avec votre photo, les quatre coins visibles.',
  'permis_verso': 'Le côté avec les catégories, bien à plat.',
};

/// L'emplacement d'un document : un cadre à découper, puis la photo collée
/// dedans.
class CadreDocument extends StatelessWidget {
  const CadreDocument({
    super.key,
    required this.cle,
    required this.titre,
    required this.image,
    required this.onPick,
    required this.onRemove,
    this.erreur,
    this.occupe = false,
  });

  final String cle;
  final String titre;
  final Uint8List? image;
  final String? erreur;
  final bool occupe;
  final VoidCallback? onPick;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        titre,
        style: const TextStyle(
          color: TripsColors.ink,
          fontSize: 16.5,
          height: 1.3,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 3),
      Text(
        _conseils[cle] ?? '',
        style: const TextStyle(
          color: TripsColors.muted,
          fontSize: 14.5,
          height: 1.4,
        ),
      ),
      const SizedBox(height: 12),
      AspectRatio(
        aspectRatio: 1.5,
        child: AnimatedSwitcher(
          duration: reduceMotion(context)
              ? Duration.zero
              : const Duration(milliseconds: 480),
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation.drive(
              Tween<double>(
                begin: 0,
                end: 1,
              ).chain(CurveTween(curve: const Interval(0, .5))),
            ),
            child: ScaleTransition(
              scale: animation.drive(
                Tween<double>(
                  begin: 1.12,
                  end: 1,
                ).chain(CurveTween(curve: Curves.easeOutBack)),
              ),
              child: child,
            ),
          ),
          child: image == null ? _empty() : _filled(context, image!),
        ),
      ),
      if (image case final image? when !occupe)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Wrap(
            spacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton.icon(
                onPressed: onPick,
                icon: const Icon(Icons.cached_rounded, size: 18),
                label: const Text('Remplacer'),
              ),
              TextButton(
                onPressed: onRemove,
                style: TextButton.styleFrom(
                  foregroundColor: TripsColors.danger,
                ),
                child: const Text('Retirer'),
              ),
              Text(
                '${(image.length / 1024).ceil()} Ko',
                style: const TextStyle(color: TripsColors.muted, fontSize: 14),
              ),
            ],
          ),
        ),
      if (erreur case final erreur?)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Semantics(
            liveRegion: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 19,
                  color: TripsColors.danger,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    erreur,
                    style: const TextStyle(
                      color: TripsColors.danger,
                      fontSize: 15,
                      height: 1.4,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
    ],
  );

  Widget _empty() => Semantics(
    key: const ValueKey('vide'),
    button: true,
    label: 'Ajouter la photo : $titre',
    excludeSemantics: true,
    child: InkWell(
      onTap: occupe ? null : onPick,
      child: CustomPaint(
        painter: PaperPainter(
          (canvas, size) => _guide(canvas, size, cle),
          signature: cle,
        ),
        child: Align(
          alignment: const Alignment(0, .78),
          child: IgnorePointer(
            child: occupe
                ? const SizedBox(width: 120, child: PaperLoader())
                : PaperTag(
                    'Ajouter la photo',
                    icon: Icons.add_a_photo_outlined,
                    tone: TagTone.solidTomato,
                    hole: false,
                  ),
          ),
        ),
      ),
    ),
  );

  Widget _filled(BuildContext context, Uint8List bytes) => Semantics(
    key: ValueKey(bytes),
    button: true,
    label: 'Agrandir la photo : $titre',
    child: Padding(
      padding: const EdgeInsets.all(6),
      child: PaperSheet(
        padding: const EdgeInsets.all(8),
        shadows: TripsShadows.card,
        tape: true,
        angle: -.008,
        seed: cle.length,
        onTap: () => _agrandir(context, bytes),
        child: PhotoDocument(bytes),
      ),
    ),
  );

  void _agrandir(BuildContext context, Uint8List bytes) => montrerFeuille<void>(
    context,
    label: 'la photo',
    largeur: 860,
    builder: (_) => CorpsFeuille(
      titre: titre,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .66,
          ),
          child: Image.memory(bytes, fit: BoxFit.contain),
        ),
      ],
    ),
  );

  /// Le patron : le trait à couper, et ce qu'on attend dessus.
  static void _guide(Canvas canvas, Size size, String key) {
    final area = (Offset.zero & size).deflate(6);
    canvas.drawRect(area, Paint()..color = TripsColors.greenTint);
    paintCutLine(canvas, [
      area.topLeft,
      area.topRight,
      area.bottomRight,
      area.bottomLeft,
      area.topLeft,
    ], opacity: .55);
    final pen = PaperPen(canvas);
    final s = size.width / 300;
    pen
      ..at(
        Offset(area.right - 62 * s, area.top),
        () => paintScissors(canvas, open: .35),
        s: s * .44,
      )
      ..at(Offset(size.width / 2, size.height * .4), () {
        if (key == 'selfie') {
          pen
            ..circle(const Offset(-24, -20), 23, const Color(0xFF57432C))
            ..piece(
              Path()
                ..moveTo(-76, 52)
                ..quadraticBezierTo(-62, 6, -24, 4)
                ..quadraticBezierTo(14, 6, 28, 52)
                ..close(),
              TripsColors.tomato,
            )
            ..at(const Offset(50, 4), () => _card(pen, key), angle: .08, s: .5);
        } else {
          _card(pen, key);
        }
      }, s: s);
  }

  static void _card(PaperPen pen, String key) {
    final licence = key.startsWith('permis');
    pen.rect(
      const Rect.fromLTWH(-72, -44, 144, 90),
      licence ? TripsColors.kraftSoft : TripsColors.card,
      radius: 7,
      lift: 4,
      seed: 3,
    );
    if (key.endsWith('verso')) {
      pen.rect(
        const Rect.fromLTWH(-72, -32, 144, 15),
        TripsColors.sageMid,
        lift: .6,
      );
      for (var i = 0; i < 3; i++) {
        pen.strip(
          Offset(-58, 0.0 + i * 14),
          Offset(i == 1 ? 18 : 50, 0.0 + i * 14),
          TripsColors.sageLight,
          width: 5,
        );
      }
      return;
    }
    pen
      ..rect(
        const Rect.fromLTWH(-60, -28, 42, 54),
        TripsColors.sageLight,
        lift: 1,
      )
      ..circle(const Offset(-39, -9), 10, TripsColors.forest, lift: 1)
      ..piece(
        Path()
          ..moveTo(-57, 26)
          ..quadraticBezierTo(-39, -12, -21, 26)
          ..close(),
        TripsColors.forest,
        lift: 1,
      );
    for (var i = 0; i < 3; i++) {
      pen.strip(
        Offset(-4, -20.0 + i * 15),
        Offset(i == 2 ? 26 : 56, -20.0 + i * 15),
        TripsColors.sageLight,
        width: 5,
      );
    }
  }
}

/// La photo d'un document, recadrée pour remplir sa place.
class PhotoDocument extends StatelessWidget {
  const PhotoDocument(this.bytes, {super.key});

  final Uint8List bytes;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Image.memory(
      bytes,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => const Center(
        child: Padding(
          padding: EdgeInsets.all(14),
          child: Text(
            'Aperçu impossible. Choisissez une autre photo.',
            textAlign: TextAlign.center,
            style: TextStyle(color: TripsColors.danger, fontSize: 15),
          ),
        ),
      ),
    ),
  );
}
