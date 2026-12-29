import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_quill/flutter_quill.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/scene.dart';
import 'package:mythopolis/models/scene_participant.dart';
import 'package:mythopolis/screens/widgets/image_not_found.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/screens/widgets/object_picker.dart';
import 'package:mythopolis/services/scene_participant_service.dart';
import 'package:mythopolis/utils/internal_links.dart';
import 'package:mythopolis/utils/text_textures.dart';


//////////////////////////////////////////////////////
//           PARTICIPANT D'UNE SCÈNE, EN LECTURE    //
//////////////////////////////////////////////////////

/// Un participant (clic sur son nom dans l'encadré d'une scène) : son image,
/// son rôle, son âge, ce que la scène change pour lui et ses liens.
/// Seulement ce qui est rempli. Un clic sur un lien ouvre l'objet, un clic
/// sur l'image l'agrandit.
class ParticipantReadDialog extends StatefulWidget {
  final SceneParticipant participant;

  /// Son âge, écrit ou calculé (null : on ne le connaît pas).
  final String? age;

  const ParticipantReadDialog({super.key, required this.participant, required this.age});

  /// Ouvre la fenêtre de [participant], avec son âge dans [scene].
  static Future<void> show(
      BuildContext context, Scene scene, SceneParticipant participant) async {
    final ParticipantBirth? chosen = participant.birth;
    final birth =
        chosen == null ? null : await SceneParticipantService().loadBirth(scene, chosen);
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => ParticipantReadDialog(
        participant: participant,
        age: participant.typedAge ?? birth?.age, // l'âge écrit passe avant
      ),
    );
  }

  @override
  State<ParticipantReadDialog> createState() => _ParticipantReadDialogState();
}

class _ParticipantReadDialogState extends State<ParticipantReadDialog> {
  /// L'effet, en lecture seule (null : il n'y en a pas).
  QuillController? _effect;

  /// Les objets de l'appli, par ID (vide : pas encore lus).
  Map<String, ObjectNode> _objects = {};

  @override
  void initState() {
    super.initState();
    if (widget.participant.effect case final String effect) {
      _effect = QuillController(
        document: Document.fromJson(jsonDecode(effect)),
        selection: const TextSelection.collapsed(offset: 0),
        readOnly: true,
      );
    }
    loadObjectTree(context, withScenes: true).then((tree) {
      if (mounted) setState(() => _objects = {for (final node in tree) node.id: node});
    });
  }

  @override
  void dispose() {
    _effect?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final SceneParticipant participant = widget.participant;
    final Size screen = MediaQuery.sizeOf(context);
    final String? image = participant.imagePath;
    final String? role = participant.role;
    final String? age = widget.age;
    final QuillController? effect = _effect;
    final bool isEmpty = image == null &&
        role == null &&
        age == null &&
        effect == null &&
        participant.links.isEmpty;

    return FramedDialog(
      title: Text(participant.name),
      content: SizedBox(
        width: math.min(480, screen.width * 0.9),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: screen.height * 0.6),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                if (isEmpty)
                  const Text("Rien d'autre pour l'instant.", textAlign: TextAlign.center),
                // L'image à gauche, le rôle et l'âge à côté
                if (image != null || role != null || age != null)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (image != null) ...[
                        Flexible(child: _buildImage(image)),
                        const SizedBox(width: 16),
                      ],
                      Expanded(
                        child: Column(
                          spacing: 8,
                          children: [
                            if (role != null) _buildLine('Rôle', Text(role)),
                            if (age != null) _buildLine('Âge', Text(age)),
                          ],
                        ),
                      ),
                    ],
                  ),
                if (effect != null)
                  _buildLine(
                    'Effet',
                    QuillEditor.basic(
                      controller: effect,
                      config: QuillEditorConfig(
                        scrollable: false, // c'est la fenêtre qui défile
                        showCursor: false,
                        customStyleBuilder: textTextureStyle,
                        onLaunchUrl: (url) => openLink(context, url),
                      ),
                    ),
                  ),
                if (participant.links.isNotEmpty)
                  _buildLine(
                    'Liens',
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final String id in participant.links)
                          if (_objects[id] case final ObjectNode node)
                            ObjectPill(node: node, onTap: () => openObject(context, id)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fermer'),
        ),
      ],
    );
  }

  /// Une ligne : son nom, en or, puis [value] (comme dans l'encadré).
  Widget _buildLine(String name, Widget value) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 56,
            child: Text(name, style: TextStyle(color: MenuLook.accent(context))),
          ),
          Expanded(child: value),
        ],
      );

  /// L'image en petit ; un clic la montre en grand (on peut zoomer).
  Widget _buildImage(String path) {
    return InkWell(
      onTap: () => showDialog(
        context: context,
        builder: (dialogContext) => Dialog(
          child: InteractiveViewer(
            child: Image.file(File(path), errorBuilder: imageNotFoundBuilder),
          ),
        ),
      ),
      child: Image.file(
        File(path),
        height: 140,
        cacheHeight: 280, // décodée petite : moins de mémoire
        errorBuilder: (_, _, _) => const ImageNotFound(width: 120, height: 120),
      ),
    );
  }
}
