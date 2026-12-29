import 'package:mythopolis/models/calendar_event.dart';

/// Une date de scène, parfois incomplète : seule l'année est obligatoire.
/// - sans mois : « un moment de l'an 3 » ;
/// - sans jour : « un moment de Janvier, an 3 » ;
/// - sans heure : « un moment du 12 Janvier, an 3 ».
/// (L'année 0 est « l'an 1 avant » : voir CalendarMath.)
typedef SceneDate = ({int year, int? monthId, int? day, EventTime? time});

/// L'unité d'une durée.
enum DurationUnit {
  minute('minute', 'minutes'),
  hour('heure', 'heures'),
  day('jour', 'jours'),
  week('semaine', 'semaines'),
  month('mois', 'mois'),
  year('année', 'années');

  final String singular;
  final String plural;
  const DurationUnit(this.singular, this.plural);
}


//////////////////////////////////////////////////////
//               TEMPS D'UNE SCÈNE                  //
//////////////////////////////////////////////////////

/// Quand se passe une scène. Trois possibilités :
/// - une DATE : [start] seulement ;
/// - une PÉRIODE : [start] et [end] ;
/// - une DURÉE seule : [count] et [unit] (« 3 jours »), sans calendrier.
/// Une scène sans rien de tout ça n'a pas de SceneTime (null).
/// En base : des colonnes de la table `scenes`.
class SceneTime {
  /// Le calendrier dans lequel la date est écrite (null pour une durée).
  final String? calendarId;
  final SceneDate? start;
  final SceneDate? end;

  final int? count;
  final DurationUnit? unit;

  /// Une date, ou une période si [end] est donné.
  const SceneTime.date(String this.calendarId, SceneDate this.start, [this.end])
      : count = null,
        unit = null;

  const SceneTime.duration(int this.count, DurationUnit this.unit)
      : calendarId = null,
        start = null,
        end = null;

  /// Ligne de la table scenes → temps (null si la scène n'en a pas, ou si
  /// ces colonnes n'ont pas été lues).
  static SceneTime? fromMap(Map<String, Object?> map) {
    final int? count = map['durationCount'] as int?;
    if (count != null) {
      return SceneTime.duration(
          count, DurationUnit.values.byName(map['durationUnit'] as String));
    }
    final SceneDate? start = _dateIn(map, 'start');
    if (start == null) return null;
    return SceneTime.date(map['timeCalendar'] as String, start, _dateIn(map, 'end'));
  }

  /// Temps → colonnes de la table scenes ([time] null : toutes vidées).
  static Map<String, Object?> toMap(SceneTime? time) => {
        'timeCalendar': time?.calendarId,
        ...dateToMap('start', time?.start),
        ...dateToMap('end', time?.end),
        'durationCount': time?.count,
        'durationUnit': time?.unit?.name,
      };

  /// Les colonnes d'une date : « startYear », « startMonth »… ([side] vaut
  /// « start » ou « end »).
  static Map<String, Object?> dateToMap(String side, SceneDate? date) => {
        '${side}Year': date?.year,
        '${side}Month': date?.monthId,
        '${side}Day': date?.day,
        '${side}Hour': date?.time?.hour,
        '${side}Minute': date?.time?.minute,
      };

  /// L'inverse de [dateToMap] (null : pas de date).
  static SceneDate? _dateIn(Map<String, Object?> map, String side) {
    final int? year = map['${side}Year'] as int?;
    if (year == null) return null;
    final int? hour = map['${side}Hour'] as int?;
    return (
      year: year,
      monthId: map['${side}Month'] as int?,
      day: map['${side}Day'] as int?,
      time: hour == null ? null : (hour: hour, minute: map['${side}Minute'] as int),
    );
  }
}


//////////////////////////////////////////////////////
//             POSITION ENTRE DEUX SCÈNES           //
//////////////////////////////////////////////////////

/// La place d'une scène par rapport à une autre, vue de la première :
/// « Après : Le bal » = elle se passe après Le bal.
enum PositionKind {
  before('Avant'),
  after('Après'),
  during('Pendant'),             // entièrement dedans
  parallel('En parallèle'),      // en même temps, au moins en partie
  contains('Contient');          // l'inverse de « Pendant »

  final String label;
  const PositionKind(this.label);

  /// Les choix du « + ». (« Contient » se voit seulement de l'autre scène.)
  static const List<PositionKind> choices = [before, after, during, parallel];

  /// La même position, vue de l'autre scène.
  PositionKind get opposite => switch (this) {
        before => after,
        after => before,
        during => contains,
        contains => during,
        parallel => parallel,
      };
}

/// Une position, vue d'une scène : [kind], l'autre scène, et la frise à
/// laquelle elle appartient.
/// En base : table `scenePositions` (voir SceneTimeService).
typedef ScenePosition = ({
  String timelineId,
  PositionKind kind,
  String otherId,
  String otherName,
});
