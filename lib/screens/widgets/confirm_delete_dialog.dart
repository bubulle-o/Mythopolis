import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';


//////////////////////////////////////////////////////
//          CONFIRMER UNE SUPPRESSION               //
//////////////////////////////////////////////////////

/// Demande de confirmer une suppression : [title] pose la question
/// (« Supprimer la page 2 ? »), [message] dit ce qui sera perdu.
/// Retourne true pour « Supprimer », false pour « Annuler » (ou un clic à
/// côté).
Future<bool> confirmDelete(
  BuildContext context, {
  required String title,
  required String message,
}) async {
  final bool? confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => FramedDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Annuler'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Supprimer'),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
