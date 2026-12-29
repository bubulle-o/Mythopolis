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

  /// « Depuis toujours » : a lieu chaque année, même avant la date de
  /// l'évènement (dont l'année ne compte pas). Seulement avec [unit] =
  /// année et [every] = 1, et sans [count] (on ne saurait pas d'où compter).
  final bool always;

  const EventRepeat({
    required this.unit,
    this.every = 1,
    this.weekdays = const {},
    this.until,
    this.count,
    this.always = false,
  });

  /// Chaque année, depuis toujours et pour toujours.
  static const EventRepeat everyYear = EventRepeat(unit: RepeatUnit.year, always: true);
}

/// Un évènement d'un calendrier. Il se répète toujours : un calendrier ne
/// contient pas d'évènement unique. Il y en a deux types :
/// - l'ÉVÈNEMENT (« Pluie d'étoiles »), avec sa répétition ;
/// - la NAISSANCE ([isBirth]) : [name] est né le jour [start], et a un
///   anniversaire chaque année jusqu'à sa mort ([death]).
/// Le type ne change plus après la création.
/// Obligatoires : le nom, la date de début et la répétition. Tout le reste
/// peut être vide.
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

  /// Sa répétition. [start] et [end] sont les dates de la PREMIÈRE fois.
  final EventRepeat repeat;

  /// Les fois supprimées de la répétition : leur date de début.
  final List<CalendarDate> skipped;

  /// Est-ce une naissance ? Alors [start] = [end] = la date de naissance, et
  /// [repeat] ne sert pas (les anniversaires : voir CalendarMath.occurrencesOfLife).
  final bool isBirth;

  /// Naissance : la date de mort (null : pas de mort), et la fiche, la note
  /// ou la rubrique de la personne (null : aucune).
  final CalendarDate? death;
  final String? birthTarget;

  /// Texte mis en forme (Delta JSON de Quill). Vide : pas de description.
  final String description;

  /// Le lieu, écrit librement (peut être vide), et l'objet de l'appli
  /// (carte, fiche, note…) qu'il ouvre (null = aucun).
  final String place;
  final String? placeTarget;

  /// Les participants : des objets de l'appli (leurs IDs), et des noms
  /// simplement écrits.
  final List<String> participants;
  final List<String> writtenParticipants;

  /// Les autres liens : IDs d'objets de l'appli.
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
    required this.repeat,
    this.skipped = const [],
    this.isBirth = false,
    this.death,
    this.birthTarget,
    this.description = '',
    this.place = '',
    this.placeTarget,
    this.participants = const [],
    this.writtenParticipants = const [],
    this.links = const [],
    this.images = const [],
  });

  /// Une copie, avec une autre répétition [repeat] et ce qu'on donne en
  /// plus ; le reste ne change pas.
  CalendarEvent copyWithRepeat(
    EventRepeat repeat, {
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
        isBirth: isBirth,
        death: death,
        birthTarget: birthTarget,
        description: description,
        place: place,
        placeTarget: placeTarget,
        participants: participants,
        writtenParticipants: writtenParticipants,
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
    required List<String> writtenParticipants,
    required List<String> links,
    required List<String> images,
    required List<CalendarDate> skipped,
  }) {
    final String weekdays = map['repeatWeekdays'] as String? ?? '';

    /// L'heure rangée dans les colonnes [hour] et [minute] (null : aucune).
    EventTime? time(String hour, String minute) => map[hour] == null
        ? null
        : (hour: map[hour] as int, minute: map[minute] as int);

    /// La date rangée dans [side]Year, [side]Month et [side]Day (null :
    /// aucune).
    CalendarDate? date(String side) => map['${side}Year'] == null
        ? null
        : (
            year: map['${side}Year'] as int,
            monthId: map['${side}Month'] as int,
            day: map['${side}Day'] as int,
          );

    return CalendarEvent(
      id: map['id'] as String,
      parentCalendar: map['parentCalendar'] as String,
      name: map['name'] as String,
      color: map['color'] as int,
      icon: map['icon'] as String?,
      start: date('start')!,
      end: date('end')!,
      startTime: time('startHour', 'startMinute'),
      endTime: time('endHour', 'endMinute'),
      repeat: EventRepeat(
        unit: RepeatUnit.values.byName(map['repeatUnit'] as String),
        every: map['repeatEvery'] as int,
        weekdays: weekdays.isEmpty ? const {} : weekdays.split(';').map(int.parse).toSet(),
        until: date('until'),
        count: map['repeatCount'] as int?,
        always: map['repeatAlways'] == 1,
      ),
      skipped: skipped,
      isBirth: map['isBirth'] == 1,
      death: date('death'),
      birthTarget: map['birthTarget'] as String?,
      description: map['description'] as String,
      place: map['place'] as String,
      placeTarget: map['placeTarget'] as String?,
      participants: participants,
      writtenParticipants: writtenParticipants,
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
        'repeatUnit': repeat.unit.name,
        'repeatEvery': repeat.every,
        'repeatWeekdays': repeat.weekdays.join(';'),
        'untilYear': repeat.until?.year,
        'untilMonth': repeat.until?.monthId,
        'untilDay': repeat.until?.day,
        'repeatCount': repeat.count,
        'repeatAlways': repeat.always ? 1 : 0,
        'isBirth': isBirth ? 1 : 0,
        'deathYear': death?.year,
        'deathMonth': death?.monthId,
        'deathDay': death?.day,
        'birthTarget': birthTarget,
        'description': description,
        'place': place,
        'placeTarget': placeTarget,
      };
}


//////////////////////////////////////////////////////
//           PLACE DE L'ÉVÈNEMENT DANS LE TEMPS     //
//////////////////////////////////////////////////////

/// La naissance et la mort (null : aucune) d'une personne : deux moments
/// précis, à minuit dans le calendrier où on les a écrits.
typedef EventLife = ({EventSpan birth, EventSpan? death});

/// Un évènement, avec ses dates en numéros de jours (voir CalendarMath,
/// « numéro d'un jour ») et ses heures en minutes depuis minuit : tout ce
/// qu'il faut pour le dessiner. Il y en a un par fois où l'évènement a lieu
/// (voir CalendarMath.occurrencesOf).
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

  /// Le nom à montrer : celui de l'évènement ; pour une naissance,
  /// « Naissance de Elora », « Elora (25 ans) » ou « Mort de Elora ».
  final String title;

  EventSpan({
    this.original,
    String? title,
    required this.event,
    required this.firstDay,
    required this.lastDay,
    required this.from,
    required this.to,
  }) : title = title ?? event.name;

  /// Le même, qui commence le jour [day] : une autre fois de l'évènement.
  EventSpan movedTo(int day) => EventSpan(
        event: event,
        firstDay: day,
        lastDay: day + lastDay - firstDay,
        from: from,
        to: to,
      );

  /// Le même, avec un autre nom à montrer.
  EventSpan titled(String title) => EventSpan(
        original: original,
        title: title,
        event: event,
        firstDay: firstDay,
        lastDay: lastDay,
        from: from,
        to: to,
      );

  /// Est-ce une scène, montrée comme un évènement ? (Voir
  /// CalendarSceneService ; l'ID de [event] est alors celui de la scène.)
  bool get isScene => event.id.startsWith('scene_');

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
