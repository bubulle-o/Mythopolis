import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/crop_area.dart';
import 'package:mythopolis/screens/widgets/image_crop_dialog.dart';
import 'package:mythopolis/services/note_service.dart';


//////////////////////////////////////////////////////
//           CHOISIR ET RECADRER UNE IMAGE          //
//////////////////////////////////////////////////////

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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
    return null;
  }
}
