import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/models/calendar_link.dart';
import 'package:mythopolis/screens/widgets/calendar_date_fields.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/services/calendar_link_service.dart';
import 'package:mythopolis/utils/error_message.dart';


//////////////////////////////////////////////////////
//          FENÊTRE « ASSOCIER UN CALENDRIER »      //
//////////////////////////////////////////////////////

/// Associe le calendrier [current] à un autre : on choisit l'autre, puis la
/// même date dans chacun des deux (la date commune, à minuit).
class LinkCalendarDialog extends StatefulWidget {
  final CalendarWithMath current;

  /// Les calendriers qu'on peut associer (au moins un).
  final List<CalendarWithMath> available;

  const LinkCalendarDialog({super.key, required this.current, required this.available});

  /// Ouvre la fenêtre. Retourne true si l'association a été créée.
  static Future<bool?> show(
    BuildContext context, {
    required CalendarWithMath current,
    required List<CalendarWithMath> available,
  }) =>
      showDialog<bool>(
        context: context,
        builder: (context) => LinkCalendarDialog(current: current, available: available),
      );

  @override
  State<LinkCalendarDialog> createState() => _LinkCalendarDialogState();
}

class _LinkCalendarDialogState extends State<LinkCalendarDialog> {
  late CalendarWithMath _other = widget.available.first;

  /// Les deux dates (null : ce qui est écrit n'est pas une date correcte).
  /// Au départ : le tout premier jour de l'an 1 dans les deux.
  late CalendarDate? _dateHere = _firstDate(widget.current);
  late CalendarDate? _dateThere = _firstDate(_other);

  /// true pendant l'enregistrement (bouton grisé : pas de double clic).
  bool _saving = false;

  static CalendarDate _firstDate(CalendarWithMath calendar) =>
      (year: 1, monthId: calendar.calendarMath.months.first.id, day: 1);

  Future<void> _submit() async {
    setState(() => _saving = true);
    try {
      await CalendarLinkService().createLink(CalendarLink(
        calendarA: widget.current.calendar.id,
        dateA: _dateHere!,
        calendarB: _other.calendar.id,
        dateB: _dateThere!,
      ));
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errorMessage(e))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool canSubmit = !_saving && _dateHere != null && _dateThere != null;
    return FramedDialog(
      title: const Text('Associer un calendrier'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── L'autre calendrier ──
              DropdownButton<CalendarWithMath>(
                value: _other,
                isExpanded: true,
                items: [
                  for (final CalendarWithMath other in widget.available)
                    DropdownMenuItem(value: other, child: Text(other.calendar.name)),
                ],
                onChanged: (other) => setState(() {
                  _other = other!;
                  _dateThere = _firstDate(_other);
                }),
              ),
              const SizedBox(height: 16),
              const Text('Choisis un même jour, écrit dans les deux calendriers :'),

              // ── La même date, dans chacun ──
              _buildDate(widget.current, (date) => _dateHere = date),
              _buildDate(_other, (date) => _dateThere = date),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        TextButton(
          onPressed: canSubmit ? _submit : null,
          child: const Text('Associer'),
        ),
      ],
    );
  }

  /// Le nom d'un calendrier, et les champs de sa date.
  Widget _buildDate(CalendarWithMath calendar, void Function(CalendarDate? date) onChanged) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(calendar.calendar.name, style: const TextStyle(fontWeight: FontWeight.bold)),
          CalendarDateFields(
            // Autre calendrier choisi : on repart de champs neufs
            key: ValueKey(calendar.calendar.id),
            calendarMath: calendar.calendarMath,
            calendarId: calendar.calendar.id,
            onChanged: (date) => setState(() => onChanged(date)),
          ),
        ],
      ),
    );
  }
}
