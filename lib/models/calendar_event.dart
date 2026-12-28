import 'package:mythopolis/models/calendar.dart';


//////////////////////////////////////////////////////
//                   ÉVÈNEMENT                      //
//////////////////////////////////////////////////////

/// Une heure de la journée (0 h 00 = minuit).
typedef EventTime = ({int hour, int minute});

/// Ce qui sépare deux répétitions : des jours, des semaines…
enum RepeatUnit { day, week, month, year }

/// La répétition d'un évènement : « toutes les 2 semaines, lundi et jeudi,
/// 10 fois ». Les dates sont calculées par CalendarMath.occurrencesOf.
class EventRepeat {
  /// Tous les [every] jours, semaines, mois ou années.
  final RepeatUnit unit;
  final int every;

  /// Pour les semaines : les jours EN PLUS de celui du début (0 = le premier
  /// jour de la semaine).
  final Set<int> weekdays;

  /// La fin : une date (comprise), OU un nombre de fois. Toutes les deux
  /// null : ne s'arrête jamais.
  final CalendarDate? until;
  final int? count;

  const EventRepeat({
    required this.unit,
    this.every = 1,
    this.weekdays = const {},
    this.until,
    this.count,
  });
}

/// Un évènement d'un calendrier (« Bataille du col »).
/// Obligatoires : le nom et la date de début. Tout le reste peut être vide.
///
/// En base : table `calendarEvents` ; ses participants, liens et images
/// sont dans `calendarEventItems`.
class CalendarEvent {
  /// ID au format « event_00001 » (vide : pas encore enregistré).
  final String id;

  /// Le calendrier qui contient l'évènement.
  final String parentCalendar;

  final String name;

  /// Couleur de sa bande, ou de son icône (ARGB en entier).
  final int color;

  /// Son icône : un design de pin des cartes (« flag », « global:potion »,
  /// voir IconCatalog). null = pas d'icône, on montre sa bande.
  final String? icon;

  /// Premier et dernier jour (les mêmes s'il ne dure qu'un jour).
  final CalendarDate start;
  final CalendarDate end;

  /// Heures de début et de fin. Toutes les deux null : l'évènement dure
  /// toute la journée.
  final EventTime? startTime;
  final EventTime? endTime;

  /// Sa répétition (null : il n'a lieu qu'une fois). [start] et [end] sont
  /// alors les dates de la PREMIÈRE fois.
  final EventRepeat? repeat;

  /// Les fois enlevées de la répétition (supprimées, ou modifiées à part) :
  /// leur date de début.
  final List<CalendarDate> skipped;

  /// Texte mis en forme (Delta JSON de Quill). Vide : pas de description.
  final String description;

  /// Le lieu, écrit librement (peut être vide), et l'objet de l'appli
  /// (carte, fiche, note…) qu'il ouvre (null = aucun).
  final String place;
  final String? placeTarget;

  /// IDs des objets de l'appli : ceux qui participent, et les autres liens.
  final List<String> participants;
  final List<String> links;

  /// Chemins des images.
  final List<String> images;

  const CalendarEvent({
    this.id = '',
    required this.parentCalendar,
    required this.name,
    this.color = defaultColor,
    this.icon,
    required this.start,
    required this.end,
    this.startTime,
    this.endTime,
    this.repeat,
    this.skipped = const [],
    this.description = '',
    this.place = '',
    this.placeTarget,
    this.participants = const [],
    this.links = const [],
    this.images = const [],
  });

  /// Une copie, avec une autre répétition [repeat] (null : aucune) et ce
  /// qu'on donne en plus ; le reste ne change pas.
  CalendarEvent copyWithRepeat(
    EventRepeat? repeat, {
    String? id,
    CalendarDate? start,
    CalendarDate? end,
    List<CalendarDate>? skipped,
  }) =>
      CalendarEvent(
        id: id ?? this.id,
        parentCalendar: parentCalendar,
        name: name,
        color: color,
        icon: icon,
        start: start ?? this.start,
        end: end ?? this.end,
        startTime: startTime,
        endTime: endTime,
        repeat: repeat,
        skipped: skipped ?? this.skipped,
        description: description,
        place: place,
        placeTarget: placeTarget,
        participants: participants,
        links: links,
        images: images,
      );

  static const int defaultColor = 0xFF5C8DD6; // bleu

  bool get isAllDay => startTime == null;

  /// Ligne de la table calendarEvents → évènement. Les listes viennent de
  /// l'autre table (voir CalendarEventService).
  factory CalendarEvent.fromMap(
    Map<String, Object?> map, {
    required List<String> participants,
    required List<String> links,
    required List<String> images,
    required List<CalendarDate> skipped,
  }) {
    final String? repeatUnit = map['repeatUnit'] as String?;
    final String weekdays = map['repeatWeekdays'] as String? ?? '';

    /// L'heure rangée dans les colonnes [hour] et [minute] (null : aucune).
    EventTime? time(String hour, String minute) => map[hour] == null
        ? null
        : (hour: map[hour] as int, minute: map[minute] as int);

    return CalendarEvent(
      id: map['id'] as String,
      parentCalendar: map['parentCalendar'] as String,
      name: map['name'] as String,
      color: map['color'] as int,
      icon: map['icon'] as String?,
      start: (
        year: map['startYear'] as int,
        monthId: map['startMonth'] as int,
        day: map['startDay'] as int,
      ),
      end: (
        year: map['endYear'] as int,
        monthId: map['endMonth'] as int,
        day: map['endDay'] as int,
      ),
      startTime: time('startHour', 'startMinute'),
      endTime: time('endHour', 'endMinute'),
      repeat: repeatUnit == null
          ? null
          : EventRepeat(
              unit: RepeatUnit.values.byName(repeatUnit),
              every: map['repeatEvery'] as int,
              weekdays: weekdays.isEmpty ? const {} : weekdays.split(';').map(int.parse).toSet(),
              until: map['untilYear'] == null
                  ? null
                  : (
                      year: map['untilYear'] as int,
                      monthId: map['untilMonth'] as int,
                      day: map['untilDay'] as int,
                    ),
              count: map['repeatCount'] as int?,
            ),
      skipped: skipped,
      description: map['description'] as String,
      place: map['place'] as String,
      placeTarget: map['placeTarget'] as String?,
      participants: participants,
      links: links,
      images: images,
    );
  }

  /// Évènement → sa ligne de la table calendarEvents, sans l'ID.
  Map<String, Object?> toMap() => {
        'parentCalendar': parentCalendar,
        'name': name,
        'color': color,
        'icon': icon,
        'startYear': start.year,
        'startMonth': start.monthId,
        'startDay': start.day,
        'startHour': startTime?.hour,
        'startMinute': startTime?.minute,
        'endYear': end.year,
        'endMonth': end.monthId,
        'endDay': end.day,
        'endHour': endTime?.hour,
        'endMinute': endTime?.minute,
        'repeatUnit': repeat?.unit.name,
        'repeatEvery': repeat?.every,
        'repeatWeekdays': repeat?.weekdays.join(';'),
        'untilYear': repeat?.until?.year,
        'untilMonth': repeat?.until?.monthId,
        'untilDay': repeat?.until?.day,
        'repeatCount': repeat?.count,
        'description': description,
        'place': place,
        'placeTarget': placeTarget,
      };
}


//////////////////////////////////////////////////////
//           PLACE DE L'ÉVÈNEMENT DANS LE TEMPS     //
//////////////////////////////////////////////////////

/// Un évènement, avec ses dates en numéros de jours (voir CalendarMath,
/// « numéro d'un jour ») et ses heures en minutes depuis minuit : tout ce
/// qu'il faut pour le dessiner. Un évènement répété en a un par fois (voir
/// CalendarMath.occurrencesOf).
class EventSpan {
  final CalendarEvent event;

  /// Numéros du premier et du dernier jour.
  final int firstDay;
  final int lastDay;

  /// Minute de début le premier jour, et de fin le dernier jour.
  final int from;
  final int to;

  /// Évènement d'un calendrier associé : sa place dans SON calendrier (null :
  /// évènement du calendrier regardé). Voir RelatedCalendar.
  final EventSpan? original;

  const EventSpan({
    this.original,
    required this.event,
    required this.firstDay,
    required this.lastDay,
    required this.from,
    required this.to,
  });

  /// Le même, qui commence le jour [day] : une autre fois de l'évènement.
  EventSpan movedTo(int day) => EventSpan(
        event: event,
        firstDay: day,
        lastDay: day + lastDay - firstDay,
        from: from,
        to: to,
      );

  /// L'évènement a-t-il lieu le jour [day] ?
  bool isOn(int day) => day >= firstDay && day <= lastDay;

  /// Se montre-t-il par son icône ? (Il en a une, et ne dure qu'un jour ;
  /// sinon, c'est une bande.)
  bool get showsIcon => event.icon != null && firstDay == lastDay;

  /// Ordre d'affichage : le plus ancien d'abord ; le même jour, le plus
  /// long d'abord, puis par heure.
  static int compare(EventSpan a, EventSpan b) {
    if (a.firstDay != b.firstDay) return a.firstDay - b.firstDay;
    if (a.lastDay != b.lastDay) return b.lastDay - a.lastDay;
    if (a.from != b.from) return a.from - b.from;
    return a.event.id.compareTo(b.event.id);
  }
}
