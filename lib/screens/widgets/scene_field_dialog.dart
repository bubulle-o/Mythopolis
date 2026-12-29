import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/scene_field.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/services/calendar_link_service.dart';
import 'package:mythopolis/services/scene_field_service.dart';
import 'package:mythopolis/utils/enum.dart';


//////////////////////////////////////////////////////
//      AJOUTER / MODIFIER UNE LIGNE DE L'ENCADRÉ   //
//////////////////////////////////////////////////////

/// Fenêtre d'une ligne personnalisée : son nom, son type (à la création
/// seulement), et le réglage de ce type s'il en a un (unité, maximum,
/// calendrier). Sa valeur, elle, se remplit dans l'encadré.
/// Retourne la ligne, ou null si on annule.
class SceneFieldDialog extends StatefulWidget {
  /// La ligne à modifier (null = une nouvelle).
  final SceneField? initial;

  /// Les calendriers possibles pour une date. Vide : le type Date n'est pas
  /// proposé.
  final List<CalendarWithMath> calendars;

  const SceneFieldDialog({super.key, this.initial, required this.calendars});

  @override
  State<SceneFieldDialog> createState() => _SceneFieldDialogState();
}

class _SceneFieldDialogState extends State<SceneFieldDialog> {
  late final SceneField? _initial = widget.initial;

  late final TextEditingController _name = TextEditingController(text: _initial?.name);
  late RubricFieldType _type = _initial?.type ?? RubricFieldType.text;
  late final TextEditingController _unit = TextEditingController(text: _initial?.unit);
  late final TextEditingController _max =
      TextEditingController(text: '${_initial?.gaugeMax ?? SceneField.defaultGaugeMax}');

  late String? _calendarId =
      _initial?.calendarId ?? widget.calendars.firstOrNull?.calendar.id;

  @override
  void dispose() {
    for (final controller in [_name, _unit, _max]) {
      controller.dispose();
    }
    super.dispose();
  }

  /// Le maximum écrit (null : pas correct).
  int? get _maxValue {
    final int? max = int.tryParse(_max.text);
    return max == null || max < 1 || max > SceneField.maxGaugeMax ? null : max;
  }

  bool get _canSubmit =>
      _name.text.trim().isNotEmpty &&
      (_type != RubricFieldType.gauge || _maxValue != null);

  void _submit() {
    final String unit = _unit.text.trim();
    Navigator.pop(
      context,
      SceneField(
        id: _initial?.id,
        name: _name.text.trim(),
        type: _type,
        unit: _type == RubricFieldType.number && unit.isNotEmpty ? unit : null,
        gaugeMax: _maxValue ?? SceneField.defaultGaugeMax,
        calendarId: _type == RubricFieldType.date ? _calendarId : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FramedDialog(
      title: Text(_initial == null ? 'Ajouter une ligne' : 'Modifier la ligne'),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              TextField(
                controller: _name,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Nom *', hintText: 'Ex. Météo'),
                onChanged: (_) => setState(() {}), // (dés)active « Valider »
              ),
              if (_initial == null)
                DropdownButtonFormField<RubricFieldType>(
                  initialValue: _type,
                  decoration: const InputDecoration(labelText: 'Type'),
                  items: [
                    for (final RubricFieldType type in SceneField.types)
                      if (type != RubricFieldType.date || widget.calendars.isNotEmpty)
                        DropdownMenuItem(value: type, child: Text(type.label)),
                  ],
                  onChanged: (type) => setState(() => _type = type!),
                ),
              ..._buildSettings(),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
        TextButton(
          onPressed: _canSubmit ? _submit : null,
          child: Text(_initial == null ? 'Ajouter' : 'Valider'),
        ),
      ],
    );
  }

  /// Le réglage du type choisi (rien pour un texte ou une photo).
  List<Widget> _buildSettings() => switch (_type) {
        RubricFieldType.number => [
            TextField(
              controller: _unit,
              decoration: const InputDecoration(
                  labelText: 'Unité (facultatif)', hintText: 'Ex. km'),
            ),
          ],
        RubricFieldType.gauge => [
            TextField(
              controller: _max,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Maximum',
                helperText: 'De 1 à ${SceneField.maxGaugeMax}',
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
        // Un seul calendrier possible : rien à choisir
        RubricFieldType.date when widget.calendars.length > 1 => [
            DropdownButtonFormField<String>(
              // (Le calendrier d'avant peut ne plus être celui d'une frise)
              initialValue:
                  widget.calendars.any((choice) => choice.calendar.id == _calendarId)
                      ? _calendarId
                      : null,
              decoration: const InputDecoration(labelText: 'Calendrier'),
              items: [
                for (final CalendarWithMath choice in widget.calendars)
                  DropdownMenuItem(
                      value: choice.calendar.id, child: Text(choice.calendar.name)),
              ],
              onChanged: (id) => setState(() => _calendarId = id),
            ),
          ],
        _ => const [],
      };
}


//////////////////////////////////////////////////////
//        REPRENDRE LES LIGNES D'UNE AUTRE SCÈNE    //
//////////////////////////////////////////////////////

/// Fenêtre pour choisir la scène dont on reprend les lignes : son nom, et
/// dessous le nom des lignes. Retourne ces lignes (null si on annule).
Future<List<SceneField>?> showReuseFieldsDialog(
    BuildContext context, List<ReusableFields> choices) {
  return showDialog<List<SceneField>>(
    context: context,
    builder: (dialogContext) => FramedDialog(
      title: const Text('Reprendre les lignes'),
      content: SizedBox(
        width: 300,
        height: 400,
        child: choices.isEmpty
            ? const Center(
                child: Text(
                  'Aucune ligne à reprendre dans les autres scènes de ses frises.',
                  textAlign: TextAlign.center,
                ),
              )
            : ListView(
                children: [
                  for (final ReusableFields choice in choices)
                    ListTile(
                      title: Text(choice.sceneName),
                      subtitle: Text(choice.fields.map((field) => field.name).join(', ')),
                      onTap: () => Navigator.pop(dialogContext, choice.fields),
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
