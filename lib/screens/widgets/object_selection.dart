import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/screens/widgets/object_actions.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/sorting.dart';
import 'package:mythopolis/utils/theme_assets.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';


//////////////////////////////////////////////////////
//           SÉLECTION DE PLUSIEURS OBJETS          //
//////////////////////////////////////////////////////

/// Les objets sélectionnés dans une page (Ctrl + clic), pour les déplacer ou
/// les supprimer ensemble. Prévient les tuiles et la barre du bas à chaque
/// changement.
class ObjectSelection extends ChangeNotifier {
  /// Appelé après « Déplacer » ou « Supprimer », pour un écran qui doit
  /// relire son contenu lui-même (les favoris).
  final VoidCallback? onActionDone;

  ObjectSelection({this.onActionDone});

  /// ID de l'objet → l'objet.
  final Map<String, Object> _items = {};

  List<Object> get items => _items.values.toList();
  int get count => _items.length;
  /// Une sélection est commencée : un simple clic ajoute ou retire.
  bool get isActive => _items.isNotEmpty;

  bool contains(Object item) => _items.containsKey(idOf(item));

  /// Ajoute [item], ou le retire s'il est déjà sélectionné. (Pas un objet du
  /// tutoriel : il ne se déplace pas et ne se supprime pas.)
  void toggle(Object item) {
    if (isTutorialId(idOf(item))) return;
    if (_items.remove(idOf(item)) == null) _items[idOf(item)] = item;
    notifyListeners();
  }

  /// Retire [item] (il vient d'être déplacé ou supprimé).
  void remove(Object item) {
    if (_items.remove(idOf(item)) != null) notifyListeners();
  }

  /// Annule la sélection.
  void clear() {
    if (_items.isEmpty) return;
    _items.clear();
    notifyListeners();
  }
}

/// La barre du bas : « 3 sélectionnés · Déplacer · Supprimer · Annuler ».
/// Invisible tant que rien n'est sélectionné.
class SelectionBar extends StatelessWidget {
  final ObjectSelection selection;
  final AppTheme theme;

  const SelectionBar({super.key, required this.selection, required this.theme});

  @override
  Widget build(BuildContext context) {
    final Color accent = AppColors.accent(theme);

    Widget button(IconData icon, String label, VoidCallback onPressed) => TextButton.icon(
          onPressed: onPressed,
          style: TextButton.styleFrom(foregroundColor: accent),
          icon: Icon(icon, size: 18),
          label: Text(label),
        );

    return ListenableBuilder(
      listenable: selection,
      builder: (context, _) {
        if (!selection.isActive) return const SizedBox.shrink(); // widget vide invisible
        final int count = selection.count;
        return Material(
          color: AppColors.toolbarFill,
          elevation: 4,
          shape: StadiumBorder(side: BorderSide(color: accent)), // bouts arrondis
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  count == 1 ? '1 sélectionné' : '$count sélectionnés',
                  style: const TextStyle(color: Colors.white),
                ),
                const SizedBox(width: 12),
                button(Icons.drive_file_move, 'Déplacer', () => moveSelection(context, selection)),
                button(Icons.delete, 'Supprimer', () => deleteSelection(context, selection)),
                Tooltip(
                  message: 'Annuler la sélection (Échap)',
                  child: button(Icons.close, 'Annuler', selection.clear),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
