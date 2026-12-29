import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';


//////////////////////////////////////////////////////
//         ENREGISTRER AVANT DE QUITTER             //
//////////////////////////////////////////////////////

/// Les trois réponses quand l'enregistrement a échoué.
enum _FailedSaveChoice { retry, stay, leave }

/// Enregistre avec [save] (qui répond true si tout est enregistré) avant de
/// quitter une note ou une scène, de passer en lecture ou de fermer l'appli.
///
/// Retourne true si on peut quitter. Si l'enregistrement échoue, l'appli
/// demande quoi faire :
/// - « Réessayer » : on recommence ;
/// - « Rester » : false, l'écran reste ouvert avec le texte ;
/// - « Quitter sans enregistrer » : true, le texte non enregistré est perdu.
Future<bool> saveBeforeLeaving(BuildContext context, Future<bool> Function() save) async {
  while (!await save()) {
    if (!context.mounted) return true; // écran déjà fermé
    final _FailedSaveChoice? choice = await _askWhatToDo(context);
    if (choice == _FailedSaveChoice.leave) return true;
    if (choice != _FailedSaveChoice.retry) return false;
    // « Réessayer » : la boucle relance save()
  }
  return true;
}

Future<_FailedSaveChoice?> _askWhatToDo(BuildContext context) {
  return showDialog<_FailedSaveChoice>(
    context: context,
    barrierDismissible: false, // il faut choisir
    builder: (dialogContext) {
      Widget button(String label, _FailedSaveChoice choice) => TextButton(
            onPressed: () => Navigator.pop(dialogContext, choice),
            child: Text(label),
          );

      return FramedDialog(
        title: const Text('Enregistrement impossible'),
        content: const SizedBox(
          width: 420,
          child: Text("Tes dernières modifications n'ont pas pu être enregistrées. "
              'Si tu restes, tu peux copier ton texte pour ne pas le perdre.'),
        ),
        actions: [
          button('Quitter sans enregistrer', _FailedSaveChoice.leave),
          button('Rester', _FailedSaveChoice.stay),
          button('Réessayer', _FailedSaveChoice.retry),
        ],
      );
    },
  );
}
