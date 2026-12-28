import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/choice_zone.dart';
import 'package:mythopolis/providers/choice_zone_provider.dart';
import 'package:mythopolis/screens/widgets/color_choice_dialog.dart';
import 'package:mythopolis/screens/widgets/image_not_found.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/screens/widgets/rubric_template_dialogs.dart' show showChoiceDialog;
import 'package:mythopolis/services/choice_zone_service.dart';
import 'package:provider/provider.dart';


//////////////////////////////////////////////////////
//        OPTIONS D'UN MENU DÉROULANT (TEMPLATE)    //
//////////////////////////////////////////////////////

/// Fenêtre d'options du menu déroulant [zoneId] :
/// - ses choix : ajouter, modifier (✎), supprimer (🗑), changer l'ordre ;
/// - la taille et la couleur du texte.
/// Tout est enregistré tout de suite (comme les choix des rubriques) : il
/// n'y a donc qu'un bouton « Fermer ».
class ChoiceZoneOptionsDialog extends StatefulWidget {
  final String zoneId;

  const ChoiceZoneOptionsDialog({super.key, required this.zoneId});

  static Future<void> show(BuildContext context, String zoneId) => showDialog<void>(
        context: context,
        builder: (_) => ChoiceZoneOptionsDialog(zoneId: zoneId),
      );

  @override
  State<ChoiceZoneOptionsDialog> createState() => _ChoiceZoneOptionsDialogState();
}

class _ChoiceZoneOptionsDialogState extends State<ChoiceZoneOptionsDialog> {
  // Taille du texte pendant qu'on fait glisser le curseur (null sinon) :
  // enregistrée seulement quand on le lâche
  double? _draggedSize;

  /// Exécute une action ; si elle échoue, affiche l'erreur en bas.
  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    // Relu à chaque changement
    final ChoiceZoneProvider provider = context.watch<ChoiceZoneProvider>();
    final ChoiceZone? zone = provider.findZone(widget.zoneId);
    if (zone == null) return const SizedBox.shrink(); // zone supprimée

    return FramedDialog(
      title: const Text('Options du menu déroulant'),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Choix'),
              _buildChoices(provider, zone),
              const Divider(),
              _buildTextSize(provider, zone),
              ColorChoiceRow(
                label: 'Couleur du texte',
                color: Color(zone.textColor),
                onChanged: (color) => _run(() =>
                    provider.updateChoiceZone(zone.copyWith(textColor: color.toARGB32()))),
              ),
            ],
          ),
        ),
      ),
      actions: [
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer')),
      ],
    );
  }


  //////////////////////////////////////////////////////
  //                 TAILLE DU TEXTE                  //
  //////////////////////////////////////////////////////

  /// « Taille du texte  40  ──●────── » (en pixels de la page).
  Widget _buildTextSize(ChoiceZoneProvider provider, ChoiceZone zone) {
    final double size = _draggedSize ?? zone.textSize;
    return Row(
      children: [
        Text('Taille du texte : ${size.round()}'),
        Expanded(
          child: Slider(
            min: ChoiceZone.minTextSize,
            max: ChoiceZone.maxTextSize,
            value: size.clamp(ChoiceZone.minTextSize, ChoiceZone.maxTextSize),
            onChanged: (value) => setState(() => _draggedSize = value),
            onChangeEnd: (value) async {
              await _run(() =>
                  provider.updateChoiceZone(zone.copyWith(textSize: value.roundToDouble())));
              if (mounted) setState(() => _draggedSize = null);
            },
          ),
        ),
      ],
    );
  }


  //////////////////////////////////////////////////////
  //                LISTE DES CHOIX                   //
  //////////////////////////////////////////////////////

  /// Chaque choix (image + texte) avec ✎ et 🗑, la poignée à droite pour
  /// changer l'ordre, et « + Choix » en bas.
  Widget _buildChoices(ChoiceZoneProvider provider, ChoiceZone zone) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (zone.choices.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 4),
            child: Text("Aucun choix pour l'instant.", style: TextStyle(fontSize: 12)),
          ),
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(), // la fenêtre défile
          // [to] : la place finale (Flutter tient déjà compte du retrait)
          onReorderItem: (from, to) {
            final List<String> ids = [for (final choice in zone.choices) choice.id];
            ids.insert(to, ids.removeAt(from));
            _run(() => provider.saveChoiceOrder(ids));
          },
          children: [
            for (final ZoneChoice choice in zone.choices)
              ListTile(
                key: ValueKey(choice.id),
                contentPadding: EdgeInsets.zero,
                leading: SizedBox(
                  width: 32,
                  height: 32,
                  child: choice.imagePath == null
                      ? null
                      : Image.file(File(choice.imagePath!), errorBuilder: imageNotFoundBuilder),
                ),
                title: Text(choice.label ?? '(image seule)'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Modifier',
                      icon: const Icon(Icons.edit, size: 18),
                      onPressed: () => _editChoice(provider, choice),
                    ),
                    // Pas de confirmation : les fiches ont leurs propres
                    // choix, aucune n'est changée
                    IconButton(
                      tooltip: 'Supprimer',
                      icon: const Icon(Icons.delete, size: 18),
                      onPressed: () => _run(() => provider.deleteChoice(choice)),
                    ),
                    const SizedBox(width: 24), // place de la poignée
                  ],
                ),
              ),
          ],
        ),
        TextButton.icon(
          onPressed: () => _addChoice(provider),
          icon: const Icon(Icons.add),
          label: const Text('Choix'),
        ),
      ],
    );
  }

  /// « + Choix » : la même fenêtre que pour les rubriques.
  Future<void> _addChoice(ChoiceZoneProvider provider) => showChoiceDialog(
        context,
        isNew: true,
        imagePixels: ChoiceZoneService.choiceImagePixels,
        onSubmit: (label, newImage, _) =>
            provider.addChoice(widget.zoneId, label: label, image: newImage),
      );

  /// ✎ : la même fenêtre, préremplie.
  Future<void> _editChoice(ChoiceZoneProvider provider, ZoneChoice choice) => showChoiceDialog(
        context,
        isNew: false,
        initialLabel: choice.label,
        initialImage: choice.imagePath,
        imagePixels: ChoiceZoneService.choiceImagePixels,
        onSubmit: (label, newImage, removeImage) => provider.updateChoice(choice,
            label: label, newImage: newImage, removeImage: removeImage),
      );
}
