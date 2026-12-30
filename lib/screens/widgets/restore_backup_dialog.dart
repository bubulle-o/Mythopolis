import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/screens/widgets/confirm_delete_dialog.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/services/database_backup.dart';
import 'package:mythopolis/services/storage_maintenance.dart';
import 'package:mythopolis/utils/app_restart.dart';
import 'package:mythopolis/utils/error_message.dart';


//////////////////////////////////////////////////////
//              RESTAURER UNE COPIE                 //
//////////////////////////////////////////////////////

/// Paramètres → « Restaurer une copie » :
/// 1. la liste des copies de la base, par date ;
/// 2. une confirmation ;
/// 3. la copie remplace la base, et l'appli se relance.
/// La base actuelle est mise de côté, pas supprimée : elle apparaît ensuite
/// dans la liste (« Avant une restauration »).
/// Chaque ligne a aussi une poubelle, pour alléger l'appli.
Future<void> showRestoreBackup(BuildContext context) async {
  final List<SavedDatabase> copies = await DatabaseBackup.listSaved();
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

/// La liste des copies ; un clic en choisit une, la poubelle en supprime une.
/// null = annulé.
Future<SavedDatabase?> _chooseCopy(BuildContext context, List<SavedDatabase> copies) {
  return showDialog<SavedDatabase>(
    context: context,
    // StatefulBuilder : la liste se redessine après une suppression
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) {
        Future<void> delete(SavedDatabase copy) async {
          if (!await _deleteCopy(dialogContext, copy)) return; // annulé
          final List<SavedDatabase> left = await DatabaseBackup.listSaved();
          if (dialogContext.mounted) setState(() => copies = left);
        }

        return FramedDialog(
          title: const Text('Restaurer une copie'),
          content: SizedBox(
            width: 360,
            height: copies.isEmpty ? 60 : 320,
            child: copies.isEmpty
                ? const Text("Il n'y a pas de copie.")
                : ListView(
                    children: [
                      for (final SavedDatabase copy in copies)
                        ListTile(
                          leading: Icon(switch (copy.kind) {
                            SavedKind.backup => Icons.history,
                            SavedKind.beforeRestore => Icons.undo,
                            SavedKind.damaged => Icons.broken_image_outlined,
                          }),
                          title: Text(_dateLabel(copy.date)),
                          subtitle: switch (copy.kind) {
                            SavedKind.backup => null,
                            SavedKind.beforeRestore => const Text('Avant une restauration'),
                            SavedKind.damaged => const Text('Base abîmée, impossible à restaurer'),
                          },
                          trailing: IconButton(
                            icon: const Icon(Icons.delete),
                            tooltip: 'Supprimer cette copie',
                            onPressed: () => delete(copy),
                          ),
                          // (Base abîmée : seulement la poubelle)
                          onTap: copy.kind == SavedKind.damaged
                              ? null
                              : () => Navigator.pop(dialogContext, copy),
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
        );
      },
    ),
  );
}

/// Poubelle : demande confirmation, supprime [copy], puis les images qui ne
/// servaient plus qu'à elle. false = annulé, ou suppression ratée.
Future<bool> _deleteCopy(BuildContext context, SavedDatabase copy) async {
  final bool confirmed = await confirmDelete(
    context,
    title: 'Supprimer cette copie ?',
    message: 'Tu ne pourras plus revenir au ${_dateLabel(copy.date)}. Tes données '
        'actuelles ne changent pas. Cette action est irréversible.',
  );
  if (!confirmed) return false;
  try {
    await DatabaseBackup.delete(copy);
  } catch (e) {
    if (context.mounted) showErrorMessage(context, e);
    return false;
  }
  // En arrière-plan : la liste n'attend pas la fin du ménage
  StorageMaintenance.deleteUnusedImages();
  return true;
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
          // (Leurs fichiers sont effacés tout de suite, contrairement aux images)
          'Les designs que tu as supprimés depuis ne reviendront pas.',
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
