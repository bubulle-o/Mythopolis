import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/models/calendar_event.dart';
import 'package:mythopolis/utils/calendar_math.dart';


//////////////////////////////////////////////////////
//            DEUX CALENDRIERS ASSOCIÉS             //
//////////////////////////////////////////////////////

/// L'association de deux calendriers, avec leur DATE COMMUNE : le même
/// jour, à minuit, écrit dans chacun des deux. Tout le reste est calculé.
///
/// Aucun des deux côtés n'est « le principal » : l'association se voit et
/// se supprime des deux.
/// En base : table `calendarLinks`.
class CalendarLink {
  final String calendarA;
  final CalendarDate dateA;
  final String calendarB;
  final CalendarDate dateB;

  const CalendarLink({
    required this.calendarA,
    required this.dateA,
    required this.calendarB,
    required this.dateB,
  });

  factory CalendarLink.fromMap(Map<String, Object?> map) => CalendarLink(
        calendarA: map['calendarA'] as String,
        dateA: (
          year: map['yearA'] as int,
          monthId: map['monthA'] as int,
          day: map['dayA'] as int,
        ),
        calendarB: map['calendarB'] as String,
        dateB: (
          year: map['yearB'] as int,
          monthId: map['monthB'] as int,
          day: map['dayB'] as int,
        ),
      );

  Map<String, Object?> toMap() => {
        'calendarA': calendarA,
        'yearA': dateA.year,
        'monthA': dateA.monthId,
        'dayA': dateA.day,
        'calendarB': calendarB,
        'yearB': dateB.year,
        'monthB': dateB.monthId,
        'dayB': dateB.day,
      };

  /// L'autre calendrier que [id] (null si [id] n'est pas dans le lien).
  String? otherThan(String id) =>
      id == calendarA ? calendarB : (id == calendarB ? calendarA : null);

  /// La date commune, écrite dans le calendrier [id].
  CalendarDate dateIn(String id) => id == calendarA ? dateA : dateB;
}


//////////////////////////////////////////////////////
//          UN CALENDRIER VU DEPUIS UN AUTRE        //
//////////////////////////////////////////////////////

/// Un calendrier relié à celui qu'on regarde, directement ou par
/// l'intermédiaire d'autres, avec de quoi convertir les dates.
///
/// Les heures durent pareil dans tous les calendriers. On compte donc les
/// heures écoulées depuis l'an 1 de chacun : entre deux calendriers, il y a
/// toujours le même écart ([offsetHours]).
class RelatedCalendar {
  final Calendar calendar;
  final CalendarMath calendarMath;

  /// À ajouter aux heures du calendrier regardé pour avoir celles d'ici.
  final int offsetHours;

  /// Le lien direct (null : relié par des intermédiaires).
  final CalendarLink? link;

  /// Les noms des intermédiaires, dans l'ordre (vide si lien direct).
  final List<String> path;

  const RelatedCalendar({
    required this.calendar,
    required this.calendarMath,
    required this.offsetHours,
    required this.link,
    required this.path,
  });

  /// Les jours d'ici pendant le jour [dayNumber] du calendrier regardé, qui
  /// dure [hoursPerDay] heures. Souvent deux, car minuit ne tombe pas en
  /// même temps : [fromHour] = l'heure (du calendrier regardé) où chacun
  /// commence, 0 pour le premier.
  List<({int dayNumber, int fromHour})> daysDuring(int dayNumber, int hoursPerDay) {
    final int hoursHere = calendarMath.settings.hoursPerDay;
    // Heure d'ici au début du jour regardé
    final int start = dayNumber * hoursPerDay + offsetHours;
    // (floor : arrondi vers le bas, même avant l'an 1)
    int day = (start / hoursHere).floor();
    final days = [(dayNumber: day, fromHour: 0)];
    // Puis chaque minuit d'ici qui tombe pendant ce jour
    while ((day + 1) * hoursHere < start + hoursPerDay) {
      day++;
      days.add((dayNumber: day, fromHour: day * hoursHere - start));
    }
    return days;
  }

  /// Les évènements [events] d'ici qui ont lieu entre les jours [first] et
  /// [last] du calendrier regardé ([viewed]), placés à ses dates et à ses
  /// heures. Un jour d'ici peut donc tomber sur deux jours là-bas.
  List<EventSpan> occurrencesDuring(
    List<CalendarEvent> events,
    int first,
    int last,
    CalendarMath viewed,
  ) {
    final int hoursPerDay = viewed.settings.hoursPerDay;
    final int from = daysDuring(first, hoursPerDay).first.dayNumber;
    final int to = daysDuring(last, hoursPerDay).last.dayNumber;
    return [
      for (final CalendarEvent event in events)
        if (event.isBirth)
          // Les anniversaires sont recalculés dans le calendrier regardé
          ...viewed.occurrencesOfLife(lifeOf(event, viewed), first, last)
        else
          for (final EventSpan span in calendarMath.occurrencesOf(event, from, to))
            if (convert(span, viewed) case final EventSpan converted
                when converted.firstDay <= last && converted.lastDay >= first)
              converted,
    ];
  }

  /// La naissance et la mort de [event] (d'ici), aux jours et aux heures du
  /// calendrier [viewed].
  EventLife lifeOf(CalendarEvent event, CalendarMath viewed) {
    final EventLife life = calendarMath.lifeOf(event);
    final EventSpan? death = life.death;
    return (
      birth: convert(life.birth, viewed),
      death: death == null ? null : convert(death, viewed),
    );
  }

  /// [span] (d'ici), avec les jours et les heures du calendrier [viewed].
  EventSpan convert(EventSpan span, CalendarMath viewed) {
    /// Les minutes de [viewed] depuis son an 1, à la minute [minute] du jour
    /// [day] d'ici. (Une heure dure pareil partout, mais peut être découpée
    /// en plus ou moins de minutes.)
    int minutesAt(int day, int minute) =>
        (day * calendarMath.settings.hoursPerDay - offsetHours) * viewed.settings.minutesPerHour +
        (minute * viewed.settings.minutesPerHour / calendarMath.settings.minutesPerHour).round();

    final int start = minutesAt(span.firstDay, span.from);
    final int end = minutesAt(span.lastDay, span.to);
    final int firstDay = (start / viewed.minutesPerDay).floor();
    // Finir à minuit pile, c'est finir la veille au soir
    final int lastDay =
        end == start ? firstDay : ((end - 1) / viewed.minutesPerDay).floor();
    return EventSpan(
      event: span.event,
      firstDay: firstDay,
      lastDay: lastDay,
      from: start - firstDay * viewed.minutesPerDay,
      to: end - lastDay * viewed.minutesPerDay,
      original: span,
    );
  }

  /// Les jours de [daysDuring] en toutes lettres, une ligne par jour, avec
  /// ses heures (celles du calendrier regardé) entre parenthèses :
  ///   3 Moisson, an 10 (0 h – 6 h)
  ///   4 Moisson, an 10 (6 h – 24 h)
  /// Sans décalage, il n'y a qu'un jour : une seule ligne, sans heures.
  List<String> describeDay(int dayNumber, int hoursPerDay) {
    final days = daysDuring(dayNumber, hoursPerDay);
    final String first = calendarMath.dateLabel(days.first.dayNumber);
    if (days.length == 1) return [first];
    // Beaucoup de petits jours d'ici dans un grand jour : juste le premier
    // et le dernier
    if (days.length > 3) return ['du $first au ${calendarMath.dateLabel(days.last.dayNumber)}'];

    final List<String> lines = [];
    for (int i = 0; i < days.length; i++) {
      // Un jour finit quand le suivant commence ; le dernier, à minuit
      final int end = i + 1 < days.length ? days[i + 1].fromHour : hoursPerDay;
      lines.add('${calendarMath.dateLabel(days[i].dayNumber)} (${days[i].fromHour} h – $end h)');
    }
    return lines;
  }
}
