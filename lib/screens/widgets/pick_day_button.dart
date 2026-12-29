import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/screens/calendar_screen.dart';
import 'package:mythopolis/services/calendar_service.dart';


//////////////////////////////////////////////////////
//        BOUTON « CHOISIR DANS LE CALENDRIER »     //
//////////////////////////////////////////////////////

/// L'icône calendrier à gauche des champs d'une date : ouvre le calendrier,
/// où un clic sur un jour le choisit. Retour sans choisir : rien ne change.
class PickDayButton extends StatelessWidget {
  final String calendarId;

  /// La date déjà écrite : le calendrier s'ouvre à cet endroit. (null : au
  /// dernier mois consulté.) Son mois peut manquer.
  final ({int year, int? monthId})? from;

  /// false : un jour hors mois ne peut pas être choisi.
  final bool withOutsideDays;

  /// Reçoit le jour choisi.
  final ValueChanged<CalendarDate> onPicked;

  const PickDayButton({
    super.key,
    required this.calendarId,
    required this.from,
    this.withOutsideDays = true,
    required this.onPicked,
  });

  Future<void> _pick(BuildContext context) async {
    final Calendar? calendar = (await CalendarService().getAllCalendars())
        .where((calendar) => calendar.id == calendarId)
        .firstOrNull;
    if (calendar == null || !context.mounted) return;
    final CalendarDate? day = await Navigator.push<CalendarDate>(
      context,
      MaterialPageRoute(
        builder: (_) => CalendarScreen(
          calendar: calendar,
          pickDay: true,
          pickOutsideDays: withOutsideDays,
          openAt: from,
        ),
      ),
    );
    if (day != null && context.mounted) onPicked(day);
  }

  @override
  Widget build(BuildContext context) => IconButton(
        icon: const Icon(Icons.calendar_month),
        tooltip: 'Choisir dans le calendrier',
        onPressed: () => _pick(context),
      );
}
