import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';


//////////////////////////////////////////////////////
//        QUELLES FOIS D'UN ÉVÈNEMENT CHANGER ?     //
//////////////////////////////////////////////////////

/// Quelles fois d'un évènement on modifie ou supprime. ([whole] : une
/// naissance, qui n'a pas de fois à choisir.)
enum EventScope {
  one('Celle-ci'),
  next('Celle-ci et les suivantes'),
  all('Toutes'),
  whole('Supprimer');

  final String label;
  const EventScope(this.label);
}

/// Demande quelles fois changer, parmi [choices]. Retourne null si on
/// annule.
Future<EventScope?> showEventScopeDialog(
  BuildContext context, {
  required String title,
  required String message,
  required List<EventScope> choices,
}) {
  return showDialog<EventScope>(
    context: context,
    builder: (dialogContext) => FramedDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            for (final EventScope scope in choices)
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, scope),
                child: Text(scope.label),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Annuler'),
        ),
      ],
    ),
  );
}
