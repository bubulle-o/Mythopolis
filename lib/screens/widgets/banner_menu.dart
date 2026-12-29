import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/crop_area.dart';
import 'package:mythopolis/screens/widgets/background_crop_dialog.dart';
import 'package:mythopolis/screens/widgets/image_not_found.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/utils/enum.dart';


//////////////////////////////////////////////////////
//          BANNIÈRE D'UNE NOTE OU D'UNE SCÈNE      //
//////////////////////////////////////////////////////

// Commun aux notes et aux scènes : l'image affichée, et le menu du bouton
// « bannière » de la barre d'outils.

/// La bannière [path], déjà recadrée en 8:1, sur toute la [width].
class BannerImage extends StatelessWidget {
  final String path;
  final double width;

  const BannerImage({super.key, required this.path, required this.width});

  /// Hauteur d'une bannière de [width] de large (proportions 8:1).
  static double heightFor(double width) => width / kNoteBannerRatio;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: heightFor(width),
      child: Image.file(
        File(path),
        fit: BoxFit.cover,
        // Bannière introuvable : image « introuvable »
        errorBuilder: imageNotFoundBuilder,
      ),
    );
  }
}

/// Le menu du bouton « bannière », ouvert juste sous le bouton
/// ([buttonContext] = le bouton cliqué), puis l'action choisie :
/// - « Ajouter un bandeau » : choix de l'image, recadrage, puis [onAdd] ;
/// - « Supprimer » : [onRemove] ;
/// - « Recadrer » : recadrage de l'image d'origine [source] (null = pas de
///   bannière : rien), puis [onRecrop].
Future<void> showBannerMenu(
  BuildContext context, {
  required BuildContext buttonContext,
  required String? source,
  required Future<void> Function(String imagePath, CropArea crop) onAdd,
  required Future<void> Function() onRemove,
  required Future<void> Function(CropArea crop) onRecrop,
}) async {
  final RenderBox button = buttonContext.findRenderObject() as RenderBox;
  final RenderBox screen = Overlay.of(context).context.findRenderObject() as RenderBox;
  // Rectangle du bouton dans l'écran
  final Rect buttonRect = Rect.fromPoints(
    button.localToGlobal(Offset.zero, ancestor: screen),
    button.localToGlobal(button.size.bottomRight(Offset.zero), ancestor: screen),
  );

  // Petit menu dans le cadre des menus (bord doré, fond sombre)
  final String? choice = await showFramedMenu<String>(
    context,
    anchor: buttonRect,
    items: const [
      (value: 'add', icon: Icons.add_photo_alternate_outlined, label: 'Ajouter un bandeau'),
      (value: 'remove', icon: Icons.delete_outline, label: 'Supprimer'),
      (value: 'crop', icon: Icons.crop, label: 'Recadrer'),
    ],
  );
  if (!context.mounted) return;

  switch (choice) {
    case 'add':
      final XFile? image = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (image == null || !context.mounted) return;
      final CropArea? crop = await _showBannerCrop(context, image.path);
      if (crop != null) await onAdd(image.path, crop);
    case 'remove':
      await onRemove();
    case 'crop':
      if (source == null) return; // pas de bannière
      final CropArea? crop = await _showBannerCrop(context, source);
      if (crop != null) await onRecrop(crop);
  }
}

/// Outil de recadrage (le même que pour les fonds), cadre en 8:1.
/// Retourne null si annulé.
Future<CropArea?> _showBannerCrop(BuildContext context, String imagePath) {
  return BackgroundCropDialog.show(
    context,
    imagePath: imagePath,
    targetWidth: kNoteBannerFileWidth,
    targetHeight: kNoteBannerFileHeight,
    title: 'Recadrer la bannière',
  );
}
