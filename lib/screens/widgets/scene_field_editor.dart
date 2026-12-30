import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/scene_field.dart';
import 'package:mythopolis/screens/widgets/image_not_found.dart';
import 'package:mythopolis/utils/enum.dart';


//////////////////////////////////////////////////////
//    LIGNE PERSONNALISÉE DE L'ENCADRÉ, EN ÉDITION  //
//////////////////////////////////////////////////////

/// La case à remplir d'une ligne personnalisée, selon son type, puis ses
/// trois petits boutons : ✎ (nom et réglages), × (enlever) et ≡ (à glisser
/// pour la déplacer).
class SceneFieldEditor extends StatelessWidget {
  final SceneField field;

  /// Sa place dans la liste de l'encadré (pour la poignée ≡).
  final int index;

  /// Nouvelle valeur (null = vide), à enregistrer tout de suite.
  final ValueChanged<String?> onValue;

  /// Un clic sur la photo ou sur la date : la choisir.
  final VoidCallback onPick;

  final VoidCallback onEdit;
  final VoidCallback onRemove;

  const SceneFieldEditor({
    super.key,
    required this.field,
    required this.index,
    required this.onValue,
    required this.onPick,
    required this.onEdit,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: _buildInput()),
        const SizedBox(width: 4),
        _buildButton('Modifier la ligne', Icons.edit, onEdit),
        _buildButton('Enlever la ligne', Icons.close, onRemove),
        ReorderableDragStartListener(
          index: index,
          child: const Tooltip(
            message: 'Glisser pour déplacer',
            child: MouseRegion(
              cursor: SystemMouseCursors.move,
              child: Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.drag_handle, size: 18),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Un bouton serré : l'encadré est étroit.
  Widget _buildButton(String tooltip, IconData icon, VoidCallback onTap) => Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Padding(padding: const EdgeInsets.all(4), child: Icon(icon, size: 18)),
        ),
      );

  Widget _buildInput() => switch (field.type) {
        RubricFieldType.photo => _buildPicked(switch (field.value) {
            final String path => Row(
                children: [
                  Image.file(
                    File(path),
                    height: 60,
                    cacheHeight: 120, // décodée petite : moins de mémoire
                    errorBuilder: (_, _, _) => const ImageNotFound(width: 60, height: 60),
                  ),
                  IconButton(
                    tooltip: 'Enlever la photo',
                    icon: const Icon(Icons.hide_image_outlined, size: 18),
                    onPressed: () => onValue(null),
                  ),
                ],
              ),
            null => const Text('Choisir une photo', style: TextStyle(color: Colors.grey)),
          }),
        RubricFieldType.date => _buildPicked(switch (field.dateLabel) {
            final String date => Text(date),
            null => const Text('Choisir une date', style: TextStyle(color: Colors.grey)),
          }),
        _ => _TypedInput(field: field, onValue: onValue),
      };

  /// Une case qui ouvre une fenêtre (photo, date), dessinée comme un champ.
  Widget _buildPicked(Widget content) => InkWell(
        onTap: onPick,
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: field.name,
            floatingLabelBehavior: FloatingLabelBehavior.always,
          ),
          child: content,
        ),
      );
}


//////////////////////////////////////////////////////
//          CASE OÙ L'ON ÉCRIT (TEXTE, NOMBRE)      //
//////////////////////////////////////////////////////

/// Un texte (qui s'agrandit), un nombre, ou le x d'une jauge « x / 10 ».
/// Chaque frappe correcte est donnée à [onValue].
class _TypedInput extends StatefulWidget {
  final SceneField field;
  final ValueChanged<String?> onValue;

  const _TypedInput({required this.field, required this.onValue});

  @override
  State<_TypedInput> createState() => _TypedInputState();
}

class _TypedInputState extends State<_TypedInput> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.field.value);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onTyped(String typed) {
    final String text = typed.trim();
    // « - » ou « 1. » : pas encore un nombre, on attend la suite
    if (widget.field.type != RubricFieldType.text &&
        text.isNotEmpty &&
        num.tryParse(text) == null) {
      return;
    }
    widget.onValue(text.isEmpty ? null : text);
  }

  @override
  Widget build(BuildContext context) {
    final SceneField field = widget.field;
    final bool isText = field.type == RubricFieldType.text;
    // Ce qu'on a le droit d'écrire, comme dans les rubriques : un entier
    // pour une jauge ; un nombre, avec un point pour les décimales, sinon
    final RegExp allowed =
        RegExp(field.type == RubricFieldType.gauge ? r'^-?\d*$' : r'^[-+]?\d*(\.\d*)?$');
    return TextField(
      controller: _controller,
      maxLines: isText ? null : 1, // un texte s'agrandit
      keyboardType: isText
          ? TextInputType.multiline
          : const TextInputType.numberWithOptions(signed: true, decimal: true),
      inputFormatters: [
        if (!isText)
          // Un caractère refusé n'est simplement pas écrit
          TextInputFormatter.withFunction(
              (before, after) => allowed.hasMatch(after.text) ? after : before),
      ],
      decoration: InputDecoration(
        labelText: field.name,
        suffixText:
            field.type == RubricFieldType.gauge ? '/ ${field.gaugeMax}' : field.unit,
      ),
      onChanged: _onTyped,
    );
  }
}
