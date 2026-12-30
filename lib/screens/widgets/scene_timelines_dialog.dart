import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/scene.dart';
import 'package:mythopolis/models/timeline.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/services/scene_service.dart';
import 'package:mythopolis/services/timeline_rules.dart';
import 'package:mythopolis/services/timeline_service.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';


//////////////////////////////////////////////////////
//               FRISES À COCHER                    //
//////////////////////////////////////////////////////

/// La liste des frises à cocher (fenêtres « Nouvelle scène » et « Changer
/// de frises »). Une frise incompatible avec celles déjà cochées est grisée.
class TimelineChecklist extends StatelessWidget {
  final List<Timeline> timelines;

  /// Le groupe de chaque frise (voir TimelineRules.groups).
  final Map<String, String> groupOf;

  /// Les IDs des frises cochées.
  final Set<String> checked;
  final void Function(String id, bool checked) onChanged;

  const TimelineChecklist({
    super.key,
    required this.timelines,
    required this.groupOf,
    required this.checked,
    required this.onChanged,
  });

  /// Vrai si la frise [id] peut être cochée avec les frises [checked].
  static bool canCheck(String id, Set<String> checked, Map<String, String> groupOf) =>
      checked.isEmpty || groupOf[id] == groupOf[checked.first];

  @override
  Widget build(BuildContext context) {
    // Des frises sont grisées : on explique pourquoi
    final bool someBlocked = timelines.any((t) => !canCheck(t.id, checked, groupOf));
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Au plus 200 px de haut ; au-delà, la liste défile
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 200),
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final Timeline timeline in timelines)
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(timeline.name),
                  value: checked.contains(timeline.id),
                  // null = case grisée
                  onChanged: canCheck(timeline.id, checked, groupOf)
                      ? (value) => onChanged(timeline.id, value ?? false)
                      : null,
                ),
            ],
          ),
        ),
        if (someBlocked)
          const Text(
            'En gris : pas compatibles avec les frises cochées '
            '(calendriers non associés).',
            style: TextStyle(fontSize: 12),
          ),
      ],
    );
  }
}


//////////////////////////////////////////////////////
//           FENÊTRE « CHANGER DE FRISES »          //
//////////////////////////////////////////////////////

/// Coche ou décoche les frises de [scene]. Seulement les frises qui
/// existent : une frise se crée dans la fenêtre « Nouvelle scène ».
Future<void> showSceneTimelines(BuildContext context, Scene scene) async {
  final List<Timeline> timelines = await TimelineService().getAllTimelines();
  final Map<String, String> groupOf = await TimelineRules.groups();
  final Set<String> checked = {...await SceneService().getTimelineIds(scene.id)};
  // Tutoriel masqué : sa frise n'est proposée que si elle est déjà cochée
  timelines.removeWhere((t) => !isOffered(t.id) && !checked.contains(t.id));
  if (!context.mounted) return;

  final bool? confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => FramedDialog(
      title: const Text('Changer de frises'),
      content: SizedBox(
        width: 340,
        child: timelines.isEmpty
            ? const Text("Il n'y a pas encore de frise. Une frise se crée en même "
                "temps qu'une scène.")
            : StatefulBuilder(
                builder: (_, setDialogState) => TimelineChecklist(
                  timelines: timelines,
                  groupOf: groupOf,
                  checked: checked,
                  onChanged: (id, value) => setDialogState(
                      () => value ? checked.add(id) : checked.remove(id)),
                ),
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(timelines.isEmpty ? 'Fermer' : 'Annuler'),
        ),
        if (timelines.isNotEmpty)
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Enregistrer'),
          ),
      ],
    ),
  );
  if (confirmed == true) await SceneService().setTimelines(scene.id, checked.toList());
}
