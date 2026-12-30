import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/scene.dart';
import 'package:mythopolis/models/timeline.dart';
import 'package:mythopolis/providers/scene_provider.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/screens/widgets/scene_timelines_dialog.dart';
import 'package:mythopolis/screens/widgets/timeline_dialog.dart';
import 'package:mythopolis/services/timeline_rules.dart';
import 'package:mythopolis/services/timeline_service.dart';
import 'package:mythopolis/utils/error_message.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';
import 'package:provider/provider.dart';


//////////////////////////////////////////////////////
//             FENÊTRE « NOUVELLE SCÈNE »           //
//////////////////////////////////////////////////////

/// Crée une scène : son nom et, si on veut, ses frises. C'est le SEUL
/// endroit où l'on crée une frise.
class CreateSceneDialog extends StatefulWidget {
  /// Dossier où la scène sera rangée.
  final String parentFolder;

  /// Les frises créées depuis cette fenêtre (remplie par la fenêtre).
  final List<Timeline> newTimelines;

  const CreateSceneDialog({
    super.key,
    required this.parentFolder,
    required this.newTimelines,
  });

  /// Retourne la scène créée, ou null si annulé. Annulé : les frises qui
  /// venaient d'être créées dans la fenêtre sont supprimées.
  static Future<Scene?> show(BuildContext context, String parentFolder) async {
    final List<Timeline> newTimelines = [];
    final Scene? scene = await showDialog<Scene>(
      context: context,
      barrierDismissible: false, // un clic à côté ne perd pas la saisie
      builder: (context) =>
          CreateSceneDialog(parentFolder: parentFolder, newTimelines: newTimelines),
    );
    if (scene == null) {
      for (final Timeline timeline in newTimelines) {
        await TimelineService().deleteTimeline(timeline.id);
      }
    }
    return scene;
  }

  @override
  State<CreateSceneDialog> createState() => _CreateSceneDialogState();
}

class _CreateSceneDialogState extends State<CreateSceneDialog> {
  final TextEditingController _name = TextEditingController();

  /// Toutes les frises, de A à Z, et leur groupe (voir TimelineRules).
  List<Timeline> _timelines = [];
  Map<String, String> _groupOf = {};

  /// IDs des frises cochées (toujours du même groupe).
  final Set<String> _checked = {};

  /// true pendant la création (bouton grisé : pas de double clic).
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadTimelines();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// (Re)lit les frises et leurs groupes. (Sans celle du tutoriel s'il est
  /// masqué : voir isOffered.)
  Future<void> _loadTimelines() async {
    final List<Timeline> timelines = await TimelineService().getAllTimelines();
    final Map<String, String> groupOf = await TimelineRules.groups();
    if (!mounted) return;
    setState(() {
      _timelines = timelines.where((timeline) => isOffered(timeline.id)).toList();
      _groupOf = groupOf;
    });
  }

  /// « + Nouvelle frise » : la crée, puis la coche si c'est possible. Le
  /// calendrier proposé est celui de la première frise cochée.
  Future<void> _addTimeline() async {
    final Timeline? firstChecked =
        _timelines.where((t) => _checked.contains(t.id)).firstOrNull;
    final Timeline? created =
        await TimelineDialog.show(context, calendarId: firstChecked?.parentCalendar);
    if (created == null) return; // annulé
    widget.newTimelines.add(created);
    await _loadTimelines();
    if (mounted && TimelineChecklist.canCheck(created.id, _checked, _groupOf)) {
      setState(() => _checked.add(created.id));
    }
  }

  Future<void> _submit() async {
    if (_saving || _name.text.trim().isEmpty) return;
    setState(() => _saving = true);
    try {
      final Scene scene = await context
          .read<SceneProvider>()
          .createScene(_name.text, widget.parentFolder, _checked.toList());
      if (mounted) Navigator.pop(context, scene);
    } catch (e) {
      // Nom déjà pris : message, et la fenêtre reste ouverte
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errorMessage(e))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return FramedDialog(
      title: const Text('Nouvelle scène'),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'Nom de la scène'),
              onSubmitted: (_) => _submit(), // touche Entrée
            ),
            const SizedBox(height: 16),
            const Text('Frises (facultatif)'),
            TimelineChecklist(
              timelines: _timelines,
              groupOf: _groupOf,
              checked: _checked,
              onChanged: (id, checked) =>
                  setState(() => checked ? _checked.add(id) : _checked.remove(id)),
            ),
            TextButton.icon(
              onPressed: _addTimeline,
              icon: const Icon(Icons.add),
              label: const Text('Nouvelle frise'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        TextButton(
          onPressed: _saving ? null : _submit,
          child: const Text('Créer'),
        ),
      ],
    );
  }
}
