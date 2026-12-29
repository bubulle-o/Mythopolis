import 'dart:math' as math;

import 'package:mythopolis/models/calendar_event.dart';

/// Une bande : de la colonne [from] à la colonne [to], sur la ligne [line]
/// (0 = la plus haute).
typedef WeekBand = ({EventSpan span, int from, int to, int line});


//////////////////////////////////////////////////////
//        RANGEMENT DES ÉVÈNEMENTS D'UNE SEMAINE    //
//////////////////////////////////////////////////////

/// Où va chaque évènement d'une semaine de la vue mois :
/// - [small] : en petit en haut de la case (son icône, ou un rond avec sa
///   première lettre), pour chaque colonne ;
/// - [bands] : en bande, dessous.
///
/// Un évènement avec une icône et d'un seul jour est toujours en petit ; les
/// autres sont en bande. S'il y a trop de bandes un jour :
/// 1. celles d'un seul jour deviennent des ronds, ce jour-là ;
/// 2. si ça ne suffit pas, celles de plusieurs jours qui n'ont pas de place
///    aussi (un rond sur chacun de leurs jours de la semaine).
class WeekEventsLayout {
  final List<List<EventSpan>> small;
  final List<WeekBand> bands;

  const WeekEventsLayout._(this.small, this.bands);

  /// Range [events] (dans l'ordre d'affichage). [start] : numéro du jour de
  /// la colonne 0 ; seules les colonnes de [firstColumn] à [lastColumn] ont
  /// un jour. [linesFor] : combien de lignes de bandes tiennent, selon qu'il
  /// y a ou non une ligne en petit au-dessus.
  factory WeekEventsLayout({
    required List<EventSpan> events,
    required int start,
    required int firstColumn,
    required int lastColumn,
    required int Function({required bool hasSmall}) linesFor,
  }) {
    // Les colonnes d'un évènement, dans cette semaine
    int fromOf(EventSpan span) => math.max(firstColumn, span.firstDay - start);
    int toOf(EventSpan span) => math.min(lastColumn, span.lastDay - start);

    // Ceux qui sont en petit. On recommence tant qu'une bande n'a pas de
    // place ; à chaque tour, au moins une bande de plus devient un rond.
    final Set<EventSpan> small = events.where((span) => span.showsIcon).toSet();
    while (true) {
      final int lines = linesFor(hasSmall: small.isNotEmpty);
      final List<WeekBand> bands = [];
      final List<int> lineEnds = []; // dernière colonne occupée de chaque ligne
      final List<int> count = List.filled(lastColumn + 1, 0); // bandes par colonne

      // ── Chaque bande sur la première ligne libre ──
      for (final EventSpan span in events) {
        if (small.contains(span)) continue;
        final int from = fromOf(span);
        final int to = toOf(span);
        int line = lineEnds.indexWhere((end) => end < from);
        if (line < 0) {
          line = lineEnds.length;
          lineEnds.add(to);
        } else {
          lineEnds[line] = to;
        }
        bands.add((span: span, from: from, to: to, line: line));
        for (int column = from; column <= to; column++) {
          count[column]++;
        }
      }

      // ── Toutes ont une place : c'est fini ──
      if (lineEnds.length <= lines) {
        return WeekEventsLayout._([
          for (int column = 0; column <= lastColumn; column++)
            [
              for (final EventSpan span in events)
                if (small.contains(span) && column >= fromOf(span) && column <= toOf(span)) span,
            ],
        ], bands);
      }

      // ── Sinon : les bandes d'un seul jour des jours trop pleins, ou, s'il
      // n'y en a plus, celles qui dépassent ──
      final List<EventSpan> oneDay = [
        for (final WeekBand band in bands)
          if (band.span.firstDay == band.span.lastDay && count[band.from] > lines) band.span,
      ];
      small.addAll(oneDay.isNotEmpty
          ? oneDay
          : [for (final WeekBand band in bands) if (band.line >= lines) band.span]);
    }
  }
}
