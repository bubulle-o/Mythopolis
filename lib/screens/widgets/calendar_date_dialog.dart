import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/screens/widgets/calendar_date_fields.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/services/calendar_link_service.dart';


//////////////////////////////////////////////////////
//           FENÊTRE « CHOISIR UNE DATE »           //
//////////////////////////////////////////////////////

/// Ce que la fenêtre rend : la date choisie, ou date = null pour « Effacer ».
/// (La fenêtre rend null tout court si on l'annule.)
typedef PickedDate = ({CalendarDate? date});

/// Choisit une date (jour, mois ou jour hors mois, année) dans [calendar].
/// Utilisée par les champs « Date » des rubriques.
class CalendarDateDialog extends StatefulWidget {
  final CalendarWithMath calendar;

  /// La date déjà écrite (null : aucune, on part du 1er jour de l'an 1).
  final CalendarDate? initial;

  const CalendarDateDialog({super.key, required this.calendar, this.initial});

  static Future<PickedDate?> show(
    BuildContext context, {
    required CalendarWithMath calendar,
    CalendarDate? initial,
  }) =>
      showDialog<PickedDate>(
        context: context,
        builder: (context) => CalendarDateDialog(calendar: calendar, initial: initial),
      );

  @override
  State<CalendarDateDialog> createState() => _CalendarDateDialogState();
}

class _CalendarDateDialogState extends State<CalendarDateDialog> {
  /// La date écrite en ce moment (null : elle n'existe pas, ex. 31 février).
  late CalendarDate? _date = widget.initial ??
      (year: 1, monthId: widget.calendar.calendarMath.months.first.id, day: 1);

  @override
  Widget build(BuildContext context) {
    return FramedDialog(
      title: const Text('Choisir une date'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Le calendrier (choisi dans la template)
              Text(widget.calendar.calendar.name,
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              CalendarDateFields(
                calendarMath: widget.calendar.calendarMath,
                calendarId: widget.calendar.calendar.id,
                initial: widget.initial,
                withOutsideDays: true,
                onChanged: (date) => setState(() => _date = date),
              ),
            ],
          ),
        ),
      ),
      actions: [
        // Seulement s'il y a une date à effacer
        if (widget.initial != null)
          TextButton(
            onPressed: () => Navigator.pop<PickedDate>(context, (date: null)),
            child: const Text('Effacer'),
          ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
        TextButton(
          onPressed: _date == null
              ? null
              : () => Navigator.pop<PickedDate>(context, (date: _date)),
          child: const Text('Valider'),
        ),
      ],
    );
  }
}
