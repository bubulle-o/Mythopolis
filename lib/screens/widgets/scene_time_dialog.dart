import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/scene_time.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/screens/widgets/scene_date_fields.dart';
import 'package:mythopolis/services/calendar_link_service.dart';
import 'package:mythopolis/utils/error_message.dart';


//////////////////////////////////////////////////////
//             FENÊTRE « TEMPS » D'UNE SCÈNE        //
//////////////////////////////////////////////////////

/// Les trois choix de la fenêtre.
enum _TimeKind {
  date('Une date'),
  period('Une période'),
  duration('Une durée');

  final String label;
  const _TimeKind(this.label);
}

/// Dit quand se passe une scène : une date, une période, ou une durée seule.
/// Sans calendrier ([calendars] vide) : une durée seulement.
class SceneTimeDialog extends StatefulWidget {
  /// Le temps actuel (null : aucun).
  final SceneTime? initial;

  /// Les calendriers possibles (voir SceneTimeService.loadCalendars).
  final List<CalendarWithMath> calendars;

  /// Enregistre le temps choisi (null = l'enlever). Une erreur est montrée
  /// dans la fenêtre, qui reste ouverte.
  final Future<void> Function(SceneTime? time) onSave;

  const SceneTimeDialog({
    super.key,
    required this.initial,
    required this.calendars,
    required this.onSave,
  });

  @override
  State<SceneTimeDialog> createState() => _SceneTimeDialogState();
}

class _SceneTimeDialogState extends State<SceneTimeDialog> {
  SceneTime? get _initial => widget.initial;

  late _TimeKind _kind = _initial?.count != null || widget.calendars.isEmpty
      ? _TimeKind.duration
      : (_initial?.end != null ? _TimeKind.period : _TimeKind.date);

  /// Le calendrier où l'on écrit la date (null : aucun possible).
  late CalendarWithMath? _calendar = widget.calendars
          .where((c) => c.calendar.id == _initial?.calendarId)
          .firstOrNull ??
      widget.calendars.firstOrNull;

  /// Le début (ou la date seule) et la fin. null : pas corrects.
  late SceneDate? _start = _initial?.start;
  late SceneDate? _end = _initial?.end;

  late final TextEditingController _count =
      TextEditingController(text: _initial?.count?.toString() ?? '');
  late DurationUnit _unit = _initial?.unit ?? DurationUnit.day;

  /// Pourquoi l'enregistrement a été refusé (null : pas refusé).
  String? _refusal;

  /// true pendant l'enregistrement (boutons grisés : pas de double clic).
  bool _saving = false;

  @override
  void dispose() {
    _count.dispose();
    super.dispose();
  }

  /// Le temps écrit dans la fenêtre (null : incomplet).
  SceneTime? get _written {
    final SceneDate? start = _start;
    final SceneDate? end = _end;
    switch (_kind) {
      case _TimeKind.date:
        return start == null ? null : SceneTime.date(_calendar!.calendar.id, start);
      case _TimeKind.period:
        return start == null || end == null
            ? null
            : SceneTime.date(_calendar!.calendar.id, start, end);
      case _TimeKind.duration:
        final int count = int.tryParse(_count.text) ?? 0;
        return count < 1 ? null : SceneTime.duration(count, _unit);
    }
  }

  Future<void> _save(SceneTime? time) async {
    setState(() => _saving = true);
    try {
      await widget.onSave(time);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _refusal = errorMessage(e);
      });
    }
  }

  /// Quelque chose a changé : l'ancien refus ne veut plus rien dire.
  void _change(VoidCallback change) => setState(() {
        change();
        _refusal = null;
      });

  @override
  Widget build(BuildContext context) {
    final SceneTime? written = _written;
    return FramedDialog(
      title: const Text('Temps'),
      content: SizedBox(
        width: 420,
        // Défile si l'écran est petit
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildKinds(),
              const SizedBox(height: 8),
              if (_kind == _TimeKind.duration) _buildDuration() else ..._buildDates(),
              if (_refusal != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    _refusal!,
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        if (_initial != null)
          TextButton(
            onPressed: _saving ? null : () => _save(null),
            child: const Text('Enlever'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        TextButton(
          onPressed: _saving || written == null ? null : () => _save(written),
          child: const Text('Valider'),
        ),
      ],
    );
  }

  /// Les trois choix. Sans calendrier, seule la durée est possible : on dit
  /// pourquoi.
  Widget _buildKinds() {
    final bool noCalendar = widget.calendars.isEmpty;
    return RadioGroup<_TimeKind>(
      groupValue: _kind,
      onChanged: (kind) => _change(() => _kind = kind!),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final _TimeKind kind in _TimeKind.values)
                if (!noCalendar || kind == _TimeKind.duration)
                  InkWell(
                    onTap: () => _change(() => _kind = kind), // le texte se clique aussi
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Radio<_TimeKind>(value: kind),
                        Text(kind.label),
                        const SizedBox(width: 8),
                      ],
                    ),
                  ),
            ],
          ),
          if (noCalendar)
            const Text(
              'Pour écrire une date, la scène doit être sur une frise qui a un calendrier.',
              style: TextStyle(fontSize: 12),
            ),
        ],
      ),
    );
  }

  /// La date, ou le début et la fin ; avant, le calendrier s'il y en a
  /// plusieurs.
  List<Widget> _buildDates() {
    final CalendarWithMath calendar = _calendar!;
    // (La clé change avec le calendrier : les champs sont alors refaits)
    // [near] : où ouvrir le calendrier si les champs sont vides
    Widget fields(String side, SceneDate? initial, ValueChanged<SceneDate?> onChanged,
            {SceneDate? near}) =>
        SceneDateFields(
          near: near,
          key: ValueKey('$side ${calendar.calendar.id}'),
          calendarId: calendar.calendar.id,
          calendarMath: calendar.calendarMath,
          initial: initial,
          onChanged: (date) => _change(() => onChanged(date)),
        );

    return [
      if (widget.calendars.length > 1)
        DropdownButtonFormField<CalendarWithMath>(
          initialValue: calendar,
          decoration: const InputDecoration(labelText: 'Calendrier'),
          items: [
            for (final CalendarWithMath choice in widget.calendars)
              DropdownMenuItem(value: choice, child: Text(choice.calendar.name)),
          ],
          // Les mois ne sont plus les mêmes : on repart de champs vides
          onChanged: (choice) => _change(() {
            _calendar = choice;
            _start = null;
            _end = null;
          }),
        ),
      if (_kind == _TimeKind.period) _buildSide('Début'),
      fields('start', _start, (date) => _start = date),
      if (_kind == _TimeKind.period) ...[
        _buildSide('Fin'),
        fields('end', _end, (date) => _end = date, near: _start),
      ],
      const SizedBox(height: 8),
      const Text("Seule l'année est obligatoire.", style: TextStyle(fontSize: 12)),
    ];
  }

  Widget _buildSide(String name) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(name, style: TextStyle(color: MenuLook.accent(context))),
      );

  /// « 3 jours » : un nombre et son unité.
  Widget _buildDuration() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: 12,
      children: [
        SizedBox(
          width: 72,
          child: TextField(
            controller: _count,
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Durée'),
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(5),
            ],
            onChanged: (_) => _change(() {}),
          ),
        ),
        Expanded(
          child: DropdownButtonFormField<DurationUnit>(
            initialValue: _unit,
            items: [
              for (final DurationUnit unit in DurationUnit.values)
                DropdownMenuItem(value: unit, child: Text(unit.plural)),
            ],
            onChanged: (unit) => _change(() => _unit = unit!),
          ),
        ),
      ],
    );
  }
}
