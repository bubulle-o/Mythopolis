import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/scene.dart';
import 'package:mythopolis/screens/widgets/object_icons.dart';
import 'package:mythopolis/utils/timeline_order.dart';

/// « À placer », sous une frise : ses scènes sans date ni position. Un clic
/// en ouvre une.
class TimelineToPlace extends StatelessWidget {
  final List<TimelineScene> scenes;
  final ValueChanged<Scene> onOpen;

  /// La scène déjà ouverte : entourée de doré, sans clic (null : aucune).
  final String? currentId;

  const TimelineToPlace({
    super.key,
    required this.scenes,
    required this.onOpen,
    this.currentId,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxHeight: 120), // puis on défile
      color: Colors.black38,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
      child: SingleChildScrollView(
        child: Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('À placer :', style: TextStyle(fontWeight: FontWeight.bold)),
            for (final TimelineScene s in scenes)
              if (s.scene.id == currentId)
                Chip(
                  avatar: objectIconOf(s.scene, size: 18),
                  label: Text(s.scene.name),
                  side: const BorderSide(color: Colors.amber, width: 2),
                )
              else
                ActionChip(
                  avatar: objectIconOf(s.scene, size: 18),
                  label: Text(s.scene.name),
                  onPressed: () => onOpen(s.scene),
                ),
          ],
        ),
      ),
    );
  }
}
