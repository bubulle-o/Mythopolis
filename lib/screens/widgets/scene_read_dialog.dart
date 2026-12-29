import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/scene.dart';
import 'package:mythopolis/models/scene_field.dart';
import 'package:mythopolis/models/scene_participant.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/screens/widgets/object_picker.dart';
import 'package:mythopolis/screens/widgets/participant_read_dialog.dart';
import 'package:mythopolis/screens/widgets/scene_box.dart';
import 'package:mythopolis/services/scene_field_service.dart';
import 'package:mythopolis/services/scene_participant_service.dart';
import 'package:mythopolis/services/scene_service.dart';
import 'package:mythopolis/services/scene_time_service.dart';
import 'package:mythopolis/utils/internal_links.dart';


//////////////////////////////////////////////////////
//         UNE SCÈNE, VUE D'UN CALENDRIER           //
//////////////////////////////////////////////////////

/// La petite fenêtre d'une scène (clic sur elle dans un calendrier) : son
/// résumé et les lignes de son encadré. « Ouvrir la scène » va sur sa page.
class SceneReadDialog extends StatelessWidget {
  final Scene scene;
  final ScenePlacement placement;
  final ObjectNode? placeNode;
  final List<SceneParticipant> participants;
  final List<SceneField> fields;

  const SceneReadDialog({
    super.key,
    required this.scene,
    required this.placement,
    required this.placeNode,
    required this.participants,
    required this.fields,
  });

  /// Lit la scène [id], puis ouvre sa fenêtre. « Ouvrir la scène » : la
  /// fenêtre se ferme, et sa page s'ouvre. Se termine quand on est revenu.
  static Future<void> open(BuildContext context, String id) async {
    final Scene scene = await SceneService().loadScene(id);
    final ScenePlacement placement = await SceneTimeService().loadPlacement(scene);
    final participants = await SceneParticipantService().getParticipants(id);
    final List<SceneField> fields = await SceneFieldService().getFields(id);
    if (!context.mounted) return;
    // L'objet relié au lieu, s'il y en a un
    final List<ObjectNode> tree =
        scene.placeTarget == null ? const [] : await loadObjectTree(context);
    if (!context.mounted) return;

    final bool? goToScene = await showDialog<bool>(
      context: context,
      builder: (_) => SceneReadDialog(
        scene: scene,
        placement: placement,
        placeNode: tree.where((node) => node.id == scene.placeTarget).firstOrNull,
        participants: participants,
        fields: fields,
      ),
    );
    if (goToScene == true && context.mounted) await openObject(context, id);
  }

  @override
  Widget build(BuildContext context) {
    final Size screen = MediaQuery.sizeOf(context);
    return FramedDialog(
      title: Text(scene.name),
      content: SizedBox(
        width: math.min(420, screen.width * 0.9),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: screen.height * 0.6),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (scene.summary case final String summary) ...[
                  Text(summary, style: const TextStyle(fontStyle: FontStyle.italic)),
                  const Divider(height: 24),
                ],
                SceneBox(
                  isFramed: false,
                  scene: scene,
                  placement: placement,
                  placeNode: placeNode,
                  participants: participants,
                  onOpenParticipant: (participant) =>
                      ParticipantReadDialog.show(context, scene, participant),
                  fields: fields,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () => Navigator.pop(context, true),
          icon: const Icon(Icons.open_in_new, size: 18),
          label: const Text('Ouvrir la scène'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fermer'),
        ),
      ],
    );
  }
}
