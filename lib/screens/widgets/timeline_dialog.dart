import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/models/timeline.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/services/calendar_service.dart';
import 'package:mythopolis/services/timeline_service.dart';
import 'package:mythopolis/utils/error_message.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';


//////////////////////////////////////////////////////
//               FENÊTRE D'UNE FRISE                //
//////////////////////////////////////////////////////

/// La même fenêtre pour :
/// - créer une frise (depuis « Nouvelle scène ») : son nom et son
///   calendrier ;
/// - changer le calendrier de la frise [timeline] : le menu seulement.
class TimelineDialog extends StatefulWidget {
  /// La frise à changer (null = en créer une).
  final Timeline? timeline;

  /// Nouvelle frise : le calendrier proposé au départ (null = aucun).
  final String? calendarId;

  /// Les calendriers proposés, de A à Z.
  final List<Calendar> calendars;

  const TimelineDialog({super.key, this.timeline, this.calendarId, required this.calendars});

  /// Ouvre la fenêtre. Retourne la frise créée (null si annulé, ou si l'on
  /// a seulement changé le calendrier).
  static Future<Timeline?> show(
    BuildContext context, {
    Timeline? timeline,
    String? calendarId,
  }) async {
    // (Tutoriel masqué : son calendrier n'est proposé que s'il est déjà choisi)
    final String? current = timeline == null ? calendarId : timeline.parentCalendar;
    final List<Calendar> calendars = [
      for (final Calendar calendar in await CalendarService().getAllCalendars())
        if (isOffered(calendar.id, current: current)) calendar,
    ];
    if (!context.mounted) return null;
    return showDialog<Timeline>(
      context: context,
      barrierDismissible: false, // un clic à côté ne perd pas la saisie
      builder: (context) => TimelineDialog(
        timeline: timeline,
        calendarId: calendarId,
        calendars: calendars,
      ),
    );
  }

  @override
  State<TimelineDialog> createState() => _TimelineDialogState();
}

class _TimelineDialogState extends State<TimelineDialog> {
  final TextEditingController _name = TextEditingController();

  /// ID du calendrier choisi (null = aucun).
  late String? _calendarId = _isNew ? widget.calendarId : widget.timeline!.parentCalendar;

  /// true pendant l'enregistrement (bouton grisé : pas de double clic).
  bool _saving = false;

  bool get _isNew => widget.timeline == null;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving || (_isNew && _name.text.trim().isEmpty)) return;
    setState(() => _saving = true);
    try {
      Timeline? created;
      if (_isNew) {
        created = await TimelineService().createTimeline(_name.text, _calendarId);
      } else {
        await TimelineService().setCalendar(widget.timeline!.id, _calendarId);
      }
      if (mounted) Navigator.pop(context, created);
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
      title: Text(_isNew ? 'Nouvelle frise' : 'Changer de calendrier'),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_isNew) ...[
              TextField(
                controller: _name,
                autofocus: true,
                decoration: const InputDecoration(hintText: 'Nom de la frise'),
                onSubmitted: (_) => _submit(), // touche Entrée
              ),
              const SizedBox(height: 16),
              const Text('Calendrier'),
            ],
            DropdownButton<String?>(
              value: _calendarId,
              isExpanded: true,
              items: [
                const DropdownMenuItem(value: null, child: Text('Aucun')),
                for (final Calendar calendar in widget.calendars)
                  DropdownMenuItem(value: calendar.id, child: Text(calendar.name)),
              ],
              onChanged: (id) => setState(() => _calendarId = id),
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
          child: Text(_isNew ? 'Créer' : 'Changer'),
        ),
      ],
    );
  }
}
