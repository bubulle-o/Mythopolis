import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/crop_area.dart';
import 'package:mythopolis/screens/widgets/background_crop_dialog.dart';
import 'package:mythopolis/screens/widgets/image_crop_dialog.dart';
import 'package:mythopolis/services/note_service.dart';
import 'package:mythopolis/services/scene_service.dart';
import 'package:mythopolis/utils/shape_catalog.dart';
import 'package:mythopolis/utils/error_message.dart';


//////////////////////////////////////////////////////
//           CHOISIR ET RECADRER UNE IMAGE          //
//////////////////////////////////////////////////////

/// Image d'une scène : choix du fichier, puis recadrage en CARRÉ. Dans le
/// carré, un rond montre ce qu'on verra sur la frise ; les coins, gardés
/// aussi (l'icône montre tout le carré), sont juste un peu plus foncés.
/// Rien n'est enregistré ici. null = annulé.
Future<({String path, CropArea crop})?> pickSceneImage(BuildContext context) async {
  final XFile? file = await ImagePicker().pickImage(source: ImageSource.gallery);
  if (file == null) return null;
  final ShapeInfo circle = await ShapeCatalog.load('lib/graphism/photo_zone/circle.png');
  if (!context.mounted) return null;
  final CropArea? crop = await BackgroundCropDialog.show(
    context,
    imagePath: file.path,
    targetWidth: SceneService.timelineImagePixels,
    targetHeight: SceneService.timelineImagePixels,
    title: "Recadrer l'image",
    shapeMask: circle.bytes,
    shapeMaskOpacity: 0.35,
  );
  return crop == null ? null : (path: file.path, crop: crop);
}

/// Image pour une note ou un évènement :
/// 1. choix du fichier ;
/// 2. recadrage libre (le cadre couvre d'abord toute l'image) ;
/// 3. copie réduite (1600 px max) dans le dossier de l'appli.
/// Retourne le chemin de la copie, ou null (annulé, ou image illisible :
/// un message le dit).
Future<String?> pickAndCropImage(BuildContext context) async {
  final XFile? file = await ImagePicker().pickImage(source: ImageSource.gallery);
  if (file == null || !context.mounted) return null;

  final CropArea? crop = await ImageCropDialog.show(context, imagePath: file.path);
  if (crop == null || !context.mounted) return null;

  try {
    return await NoteService().importNoteImage(file.path, crop);
  } catch (e) {
    if (context.mounted) {
      showErrorMessage(context, e);
    }
    return null;
  }
}
