import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/models/calendar_event.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/screens/widgets/word_popup.dart';
import 'package:mythopolis/utils/calendar_math.dart';


//////////////////////////////////////////////////////
//                 RÉSUMÉ D'UN MOIS                 //
//////////////////////////////////////////////////////

/// Le résumé d'un mois (bouton « ? » à côté de son nom) : son nombre de
/// jours, ses saisons, les jours hors mois affichés avec lui, et combien
/// d'évènements il contient. Une ligne vide n'est pas montrée.
///
/// En bas, s'il y a des calendriers associés : lesquels afficher, à cocher.
/// Les évènements changent tout de suite, la fenêtre reste ouverte.
class MonthSummaryDialog extends StatelessWidget {
  final CalendarMath calendarMath;

  /// L'année, et la place du mois parmi les vrais mois (voir CalendarMath).
  final int year;
  final int month;

  /// Les évènements de ce mois (un évènement répété y est une fois par date).
  final ValueListenable<List<EventSpan>> events;

  /// Le calendrier regardé, puis ses calendriers associés.
  final List<Calendar> calendars;

  /// Un calendrier est-il affiché ? Et ce qu'il faut faire quand on le coche
  /// ou le décoche ([events] prévient ensuite la fenêtre).
  final bool Function(String calendarId) isShown;
  final void Function(String calendarId, bool isShown) onShownChanged;

  const MonthSummaryDialog({
    super.key,
    required this.calendarMath,
    required this.year,
    required this.month,
    required this.events,
    required this.calendars,
    required this.isShown,
    required this.onShownChanged,
  });

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: events,
        builder: (context, spans, _) => _buildDialog(context, spans),
      );

  Widget _buildDialog(BuildContext context, List<EventSpan> spans) {
    final CalendarMonth entry = calendarMath.months[month];
    final int length = calendarMath.lengthOf(entry, year);
    final seasons = calendarMath.seasonsOf(entry, year);
    final outside = calendarMath.outsideDaysAround(month);
    final List<CalendarMonth> outsideDays = [...outside.before, ...outside.after];

    // Un évènement répété compte une seule fois, même s'il revient plusieurs
    // fois dans le mois
    final int single = spans.where((span) => span.event.repeat == null).length;
    final int repeated = spans
        .where((span) => span.event.repeat != null)
        .map((span) => span.event.id)
        .toSet()
        .length;

    return FramedDialog(
      title: Text('${entry.name}, ${calendarMath.yearLabel(year)}'),
      content: SizedBox(
        width: math.min(340, MediaQuery.sizeOf(context).width * 0.8),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildLine('Jours', [Text('$length')]),
              if (seasons.isNotEmpty)
                _buildLine(seasons.length == 1 ? 'Saison' : 'Saisons', [
                  for (int i = 0; i < seasons.length; i++)
                    _buildSeason(
                      context,
                      seasons[i].season,
                      // Une saison finit la veille de la suivante ; la
                      // dernière, à la fin du mois
                      seasons.length == 1
                          ? ''
                          : ' (${seasons[i].fromDay} – '
                              '${i + 1 < seasons.length ? seasons[i + 1].fromDay - 1 : length})',
                    ),
                ]),
              if (outsideDays.isNotEmpty)
                _buildLine(outsideDays.length == 1 ? 'Jour hors mois' : 'Jours hors mois', [
                  for (final CalendarMonth day in outsideDays) Text(day.name),
                ]),
              _buildLine('Évènements récurrents', [Text('$repeated')]),
              _buildLine('Évènements exceptionnels', [Text('$single')]),
              if (calendars.length > 1) ...[
                const Divider(),
                const Text('Calendriers affichés',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                for (final Calendar calendar in calendars)
                  CheckboxListTile(
                    value: isShown(calendar.id),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(calendar == calendars.first
                        ? '${calendar.name} (celui-ci)'
                        : calendar.name),
                    onChanged: (checked) => onShownChanged(calendar.id, checked!),
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fermer'),
        ),
      ],
    );
  }

  /// Une ligne du résumé : « Saisons », en gras, puis ses valeurs l'une
  /// sous l'autre.
  Widget _buildLine(String label, List<Widget> values) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.bold))),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: values),
          ),
        ],
      ),
    );
  }

  /// Une saison : rond de sa couleur, nom, et ses jours [days]. Reliée à
  /// une entrée de dictionnaire, elle est soulignée et un clic l'ouvre.
  Widget _buildSeason(BuildContext context, CalendarSeason season, String days) {
    final String? wordId = season.wordId;
    return InkWell(
      onTap: wordId == null ? null : () => showWordDefinition(context, wordId),
      child: Text.rich(TextSpan(children: [
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Icon(Icons.circle, size: 12, color: Color(season.color)),
          ),
        ),
        TextSpan(
          text: season.name,
          style: TextStyle(decoration: wordId == null ? null : TextDecoration.underline),
        ),
        TextSpan(text: days),
      ])),
    );
  }
}
