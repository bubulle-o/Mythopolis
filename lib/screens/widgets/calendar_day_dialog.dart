import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/calendar_event.dart';
import 'package:mythopolis/models/calendar_link.dart';
import 'package:mythopolis/screens/widgets/event_band.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';


//////////////////////////////////////////////////////
//                  CARTE D'UN JOUR                 //
//////////////////////////////////////////////////////

/// La petite carte d'un jour (clic sur un jour du calendrier) :
/// - en haut, sa date dans les calendriers associés, s'il y en a ;
/// - puis ses évènements, un par un : juste leur nom. Un clic ouvre
///   l'évènement avec toutes ses infos.
///
/// Elle reste ouverte quand on ajoute ou modifie un évènement : [events]
/// la prévient et elle se redessine.
class CalendarDayDialog extends StatelessWidget {
  /// Le titre (la date), et le numéro du jour (voir CalendarMath).
  final String title;
  final int day;

  /// Les calendriers associés, et le nombre d'heures d'un jour d'ici.
  final List<RelatedCalendar> related;
  final int hoursPerDay;

  /// Les évènements du mois affiché.
  final ValueListenable<List<EventSpan>> events;

  final VoidCallback onAdd;
  final ValueChanged<EventSpan> onOpen;

  const CalendarDayDialog({
    super.key,
    required this.title,
    required this.day,
    required this.related,
    required this.hoursPerDay,
    required this.events,
    required this.onAdd,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final Size screen = MediaQuery.sizeOf(context);
    return FramedDialog(
      title: Text(title),
      content: SizedBox(
        width: math.min(340, screen.width * 0.8),
        child: ConstrainedBox(
          // Une carte, même sans évènement ; elle défile s'il y en a trop
          constraints: BoxConstraints(minHeight: 160, maxHeight: screen.height * 0.6),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (related.isNotEmpty) ...[
                  for (final RelatedCalendar other in related) _buildRelated(other),
                  const Divider(),
                ],
                ValueListenableBuilder<List<EventSpan>>(
                  valueListenable: events,
                  builder: (context, all, _) => _buildEvents(
                    all.where((span) => span.isOn(day)).toList(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: onAdd,
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Évènement'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fermer'),
        ),
      ],
    );
  }

  /// Le jour dans le calendrier [other] : son nom, puis une ligne par jour :
  ///   **Elfes**
  ///   3 Moisson, an 10 (0 h – 6 h)
  ///   4 Moisson, an 10 (6 h – 24 h)
  Widget _buildRelated(RelatedCalendar other) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(other.calendar.name, style: const TextStyle(fontWeight: FontWeight.bold)),
          for (final String line in other.describeDay(day, hoursPerDay)) Text(line),
        ],
      ),
    );
  }

  /// Les évènements du jour, l'un sous l'autre.
  Widget _buildEvents(List<EventSpan> today) {
    if (today.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Text('Aucun évènement ce jour-là.', textAlign: TextAlign.center),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final EventSpan span in today)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: _buildEvent(span),
          ),
      ],
    );
  }

  /// Un évènement : une pastille de sa couleur, son nom au milieu.
  Widget _buildEvent(EventSpan span) {
    final Color color = Color(span.event.color);
    return Material(
      color: color,
      shape: const StadiumBorder(),
      child: InkWell(
        onTap: () => onOpen(span),
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text(
            span.event.name,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: EventBand.textOn(color)),
          ),
        ),
      ),
    );
  }
}
