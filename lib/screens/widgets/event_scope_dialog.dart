import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';


//////////////////////////////////////////////////////
//        ÉVÈNEMENT RÉPÉTÉ : LEQUEL CHANGER ?       //
//////////////////////////////////////////////////////

/// Quelles fois d'un évènement répété on modifie ou supprime.
enum EventScope {
  one('Celui-ci'),
  next('Celui-ci et les suivants'),
  all('Tous');

  final String label;
  const EventScope(this.label);
}

/// Demande quelles fois changer. [isFirst] : c'est la première fois, donc
/// « les suivants » voudrait dire « tous » et n'est pas proposé.
/// Retourne null si on annule.
Future<EventScope?> showEventScopeDialog(
  BuildContext context, {
  required String title,
  String? message,
  required bool isFirst,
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
            Text(message ?? 'Cet évènement se répète.', textAlign: TextAlign.center),
            const SizedBox(height: 8),
            for (final EventScope scope in EventScope.values)
              if (scope != EventScope.next || !isFirst)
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
