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
/// - puis ses évènements et ses scènes, un par un : juste leur nom. Un clic
///   ouvre l'évènement avec toutes ses infos, ou le résumé de la scène ; un
///   clic droit change son icône ou sa couleur.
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

  /// Le bouton « + », et son texte (« + Évènement » ; « + Nouvelle » quand
  /// on choisit une naissance). null : pas de bouton.
  final VoidCallback? onAdd;
  final String addLabel;

  final ValueChanged<EventSpan> onOpen;

  /// Clic droit sur un évènement, à un endroit de l'écran (null : rien).
  final void Function(EventSpan span, Offset position)? onMenu;

  const CalendarDayDialog({
    super.key,
    required this.title,
    required this.day,
    required this.related,
    required this.hoursPerDay,
    required this.events,
    required this.onAdd,
    this.addLabel = 'Évènement',
    required this.onOpen,
    this.onMenu,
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
        if (onAdd != null)
          TextButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add, size: 18),
            label: Text(addLabel),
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
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text(
          'Aucun évènement ce jour-là.',
          textAlign: TextAlign.center,
        ),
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
    final Color color = EventBand.plainOf(span.event.color);
    return Material(
      color: color,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias, // la texture d'une scène suit les bouts ronds
      child: EventBand.withTexture(span.event.color, InkWell(
        onTap: () => onOpen(span),
        onSecondaryTapUp:
            onMenu == null ? null : (details) => onMenu!(span, details.globalPosition),
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text(
            span.title,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: EventBand.textOn(color)),
          ),
        ),
      )),
    );
  }
}
