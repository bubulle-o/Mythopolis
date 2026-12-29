import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/services/database_backup.dart';
import 'package:mythopolis/utils/app_restart.dart';


//////////////////////////////////////////////////////
//              RESTAURER UNE COPIE                 //
//////////////////////////////////////////////////////

/// Paramètres → « Restaurer une copie » :
/// 1. la liste des copies de la base, par date ;
/// 2. une confirmation ;
/// 3. la copie remplace la base, et l'appli se relance.
/// La base actuelle est mise de côté, jamais supprimée : elle apparaît
/// ensuite dans la liste (« Avant une restauration »).
Future<void> showRestoreBackup(BuildContext context) async {
  final List<SavedDatabase> copies = await DatabaseBackup.listRestorable();
  if (!context.mounted) return;

  // ── 1. Choisir ──
  final SavedDatabase? chosen = await _chooseCopy(context, copies);
  if (chosen == null || !context.mounted) return; // annulé

  // ── 2. Confirmer ──
  final bool confirmed = await _confirm(context, chosen);
  if (!confirmed || !context.mounted) return;

  // ── 3. Restaurer (fenêtre d'attente, impossible à fermer) ──
  final NavigatorState navigator = Navigator.of(context);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(
      canPop: false,
      child: FramedDialog(
        title: Text('Restauration…'),
        content: Center(heightFactor: 1, child: CircularProgressIndicator()),
      ),
    ),
  );
  bool restored = false;
  try {
    restored = await DatabaseBackup.restore(chosen.file);
  } catch (_) {
    // restored reste à false : message ci-dessous
  }
  if (restored) return restartApp(); // tout l'écran est remplacé

  if (!navigator.mounted) return;
  navigator.pop(); // ferme la fenêtre d'attente
  if (context.mounted) await _showFailure(context);
}


//////////////////////////////////////////////////////
//                    FENÊTRES                      //
//////////////////////////////////////////////////////

/// La liste des copies ; un clic en choisit une. null = annulé.
Future<SavedDatabase?> _chooseCopy(BuildContext context, List<SavedDatabase> copies) {
  return showDialog<SavedDatabase>(
    context: context,
    builder: (dialogContext) => FramedDialog(
      title: const Text('Restaurer une copie'),
      content: SizedBox(
        width: 360,
        height: copies.isEmpty ? 60 : 320,
        child: copies.isEmpty
            ? const Text("Il n'y a pas encore de copie.")
            : ListView(
                children: [
                  for (final SavedDatabase copy in copies)
                    ListTile(
                      leading: Icon(copy.beforeRestore ? Icons.undo : Icons.history),
                      title: Text(_dateLabel(copy.date)),
                      subtitle: copy.beforeRestore
                          ? const Text('Avant une restauration')
                          : null,
                      onTap: () => Navigator.pop(dialogContext, copy),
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

/// Explique ce qui va se passer. true = restaurer.
Future<bool> _confirm(BuildContext context, SavedDatabase copy) async {
  final bool? confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => FramedDialog(
      title: const Text('Restaurer cette copie ?'),
      content: SizedBox(
        width: 400,
        child: Text(
          "Toute l'appli reviendra à son état du ${_dateLabel(copy.date)}. Ce que tu as "
          "fait depuis n'y sera plus, mais les données actuelles sont mises de côté : tu "
          'pourras y revenir depuis cette même liste.\n\n'
          "Les images déjà effacées de l'appli ne reviendront pas.",
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Annuler'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Restaurer'),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

/// La copie n'a pas pu être utilisée.
Future<void> _showFailure(BuildContext context) => showDialog<void>(
      context: context,
      builder: (dialogContext) => FramedDialog(
        title: const Text('Restauration impossible'),
        content: const SizedBox(
          width: 360,
          child: Text("Cette copie n'a pas pu être ouverte. Tes données actuelles "
              'sont gardées.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('OK'),
          ),
        ],
      ),
    );

/// « 29/12/2026 à 14:05 ».
String _dateLabel(DateTime date) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(date.day)}/${two(date.month)}/${date.year} '
      'à ${two(date.hour)}:${two(date.minute)}';
}
