import 'package:mythopolis/models/calendar_link.dart';
import 'package:mythopolis/models/scene.dart';
import 'package:mythopolis/models/scene_time.dart';
import 'package:mythopolis/models/timeline.dart';
import 'package:mythopolis/services/calendar_link_service.dart';
import 'package:mythopolis/services/calendar_service.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/utils/calendar_math.dart';
import 'package:mythopolis/utils/default_icon_colors.dart';
import 'package:mythopolis/utils/scene_dates.dart';
import 'package:mythopolis/utils/sorting.dart';
import 'package:mythopolis/utils/timeline_order.dart';

/// Un calendrier, et son décalage (voir RelatedCalendar.offsetHours).
typedef _PlacedCalendar = ({CalendarMath calendarMath, int offsetHours});

/// Les scènes rangées dans le temps, et le calendrier pour graduer la flèche
/// (null : pas de calendrier).
typedef TimelineContent = ({TimelineOrder order, CalendarMath? calendarMath});


//////////////////////////////////////////////////////
//          CE QU'IL FAUT POUR DESSINER UNE FRISE   //
//////////////////////////////////////////////////////

/// Lit en base les scènes d'une frise (ou de plusieurs, vues ensemble) avec
/// leur place dans le temps, et leurs positions. (L'ordre est calculé ensuite :
/// voir TimelineOrder.)
class TimelineDrawingService {

  static final TimelineDrawingService _instance = TimelineDrawingService._internal();
  factory TimelineDrawingService() => _instance;
  TimelineDrawingService._internal();

  /// La couleur (ou texture) de [timeline] ; pas choisie : la même que son
  /// icône.
  static int colorOf(Timeline timeline) => timeline.color ?? defaultIconColors(1).first;

  /// Les scènes de la frise [timeline], qui utilise les deux côtés.
  Future<TimelineContent> loadOne(Timeline timeline) =>
      _load([timeline], timeline.parentCalendar, withSides: false);

  /// Les scènes des frises [timelines] du calendrier [calendarId], vues
  /// ensemble : chacune de son côté.
  Future<TimelineContent> loadTogether(List<Timeline> timelines, String calendarId) =>
      _load(timelines, calendarId, withSides: true);

  Future<TimelineContent> _load(List<Timeline> timelines, String? calendarId,
      {required bool withSides}) async {
    final db = await DatabaseHelper().database;
    final List<String> ids = [for (final Timeline timeline in timelines) timeline.id];
    final String marks = List.filled(ids.length, '?').join(', '); // « ?, ?, ? »

    // Les frises de chaque scène, dans l'ordre où elle y a été mise
    final Map<String, List<Timeline>> timelinesOf = {};
    for (final row in await db.query('sceneTimelines',
        where: 'timelineId IN ($marks)', whereArgs: ids, orderBy: 'rowid')) {
      (timelinesOf[row['sceneId'] as String] ??= [])
          .add(timelines.firstWhere((timeline) => timeline.id == row['timelineId']));
    }

    // Tout sauf le texte des scènes, qui peut être long
    final rows = await db.rawQuery('''
      SELECT id, name, parentFolder, color, lastModified, summary,
        timelineImagePath, icon, timeCalendar,
        startYear, startMonth, startDay, startHour, startMinute,
        endYear, endMonth, endDay, endHour, endMinute,
        durationCount, durationUnit
      FROM scenes
      WHERE id IN (SELECT sceneId FROM sceneTimelines WHERE timelineId IN ($marks))
    ''', ids);
    final positions =
        await db.query('scenePositions', where: 'timelineId IN ($marks)', whereArgs: ids);

    final Map<String, _PlacedCalendar> calendars = await _loadCalendars(calendarId);
    final TimelineOrder order = TimelineOrder.of(
      [
        for (final row in sortRows(rows))
          _read(Scene.fromMap(row), calendars, timelinesOf[row['id']]!, withSides: withSides),
      ],
      [
        for (final row in positions)
          (
            sceneId: row['sceneId'] as String,
            kind: PositionKind.values.byName(row['kind'] as String),
            otherId: row['otherId'] as String,
          ),
      ],
    );
    return (order: order, calendarMath: calendars[calendarId]?.calendarMath);
  }

  /// Le calendrier [id] de la frise, et tous ceux qui lui sont associés (une
  /// scène peut avoir sa date dans l'un d'eux).
  Future<Map<String, _PlacedCalendar>> _loadCalendars(String? id) async {
    if (id == null) return const {};
    final CalendarNetwork network = await CalendarLinkService().loadNetwork(id);
    return {
      id: (
        calendarMath: CalendarMath(await CalendarService().loadSettings(id)),
        offsetHours: 0,
      ),
      for (final RelatedCalendar other in network.related)
        other.calendar.id: (calendarMath: other.calendarMath, offsetHours: other.offsetHours),
    };
  }

  /// La scène [scene], avec sa date écrite et sa date en heures ;
  /// [timelines] : celles de ses frises qu'on voit.
  TimelineScene _read(
    Scene scene,
    Map<String, _PlacedCalendar> calendars,
    List<Timeline> timelines, {
    required bool withSides,
  }) {
    // Ce qui change d'une sorte de temps à l'autre ; le reste est pareil
    TimelineScene make({String? label, double? start, double? startEnd, double? end}) =>
        TimelineScene(
          scene: scene,
          label: label,
          start: start,
          startEnd: startEnd,
          end: end,
          timelineId: timelines.first.id,
          colors: [for (final Timeline timeline in timelines) colorOf(timeline)],
          isTop: withSides ? timelines.first.isTop : null,
        );

    final SceneTime? time = scene.time;
    final SceneDate? start = time?.start;
    final _PlacedCalendar? calendar = calendars[time?.calendarId];
    if (time?.count case final int count) {
      // Une durée seule : « 3 jours », placée seulement par ses positions
      return make(label: '$count ${count == 1 ? time!.unit!.singular : time!.unit!.plural}');
    }
    if (start == null || calendar == null) return make();

    /// En heures depuis l'an 1 du calendrier de la frise : les heures durent
    /// pareil dans tous les calendriers associés.
    double hours(int minutes) =>
        minutes / calendar.calendarMath.settings.minutesPerHour - calendar.offsetHours;

    final SceneDate? end = time!.end;
    double? endHours;
    if (end != null) {
      final window = calendar.calendarMath.windowOf(end);
      // Un dernier jour précis compte en entier ; une fin incomplète ou à
      // une heure précise : son début
      endHours = hours(end.day != null && end.time == null ? window.to : window.from);
    }
    final String first = calendar.calendarMath.sceneDateLabel(start);
    return make(
      label: end == null ? first : '$first → ${calendar.calendarMath.sceneDateLabel(end)}',
      start: hours(calendar.calendarMath.windowOf(start).from),
      startEnd: hours(calendar.calendarMath.windowOf(start).to),
      end: endHours,
    );
  }
}
