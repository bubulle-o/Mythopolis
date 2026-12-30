import 'package:material_ui/material_ui.dart' show Colors;
import 'package:mythopolis/models/calendar_event.dart';
import 'package:mythopolis/models/calendar_link.dart';
import 'package:mythopolis/models/scene.dart';
import 'package:mythopolis/models/scene_time.dart';
import 'package:mythopolis/models/timeline.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/timeline_service.dart';
import 'package:mythopolis/utils/calendar_math.dart';
import 'package:mythopolis/utils/scene_dates.dart';
import 'package:mythopolis/utils/sorting.dart';

/// Ce qu'on sait de la date d'une scène :
/// - day : le jour, elle a sa place dans une case du calendrier ;
/// - month, year : pas le jour, juste « pendant ce mois » ou « pendant cette
///   année ». Elle est seulement dans le résumé du mois (?).
enum ScenePrecision { day, month, year }

/// Une scène dans un calendrier. [span] : sa place, sous la forme d'un
/// évènement (voir EventSpan.isScene) pour être dessinée pareil.
typedef CalendarScene = ({EventSpan span, ScenePrecision precision});


//////////////////////////////////////////////////////
//          LES SCÈNES D'UN CALENDRIER              //
//////////////////////////////////////////////////////

/// Lit les scènes à montrer dans un calendrier. Rien n'est écrit : ce ne sont
/// pas de vrais évènements. (Une scène se modifie sur sa page ; du
/// calendrier, on change seulement son icône et sa couleur.)
class CalendarSceneService {

  static final CalendarSceneService _instance = CalendarSceneService._internal();
  factory CalendarSceneService() => _instance;
  CalendarSceneService._internal();

  /// Les frises et les scènes du calendrier [calendarId] ([calendarMath] :
  /// ses calculs) et de ses associés [related], pour ceux qui sont affichés
  /// ([shown] : leurs IDs). Les dates sont converties à celles de
  /// [calendarId].
  ///
  /// Une scène est montrée si au moins UNE de ses frises est cochée. Sur
  /// aucune frise : toujours.
  Future<({List<Timeline> timelines, List<CalendarScene> scenes})> load(
    String calendarId, {
    required CalendarMath calendarMath,
    required List<RelatedCalendar> related,
    required Set<String> shown,
  }) async {
    final db = await DatabaseHelper().database;

    // ── Les frises : celles d'ici d'abord, puis celles des associés ──
    final List<Timeline> all = await TimelineService().getAllTimelines();
    final List<Timeline> timelines = [
      for (final String id in [calendarId, for (final other in related) other.calendar.id])
        if (shown.contains(id)) ...all.where((timeline) => timeline.parentCalendar == id),
    ];
    // Les frises qui ont un calendrier, et celles qu'on voit
    final Set<String> withCalendar = {
      for (final Timeline timeline in all)
        if (timeline.parentCalendar != null) timeline.id,
    };
    final Set<String> checked = {
      for (final Timeline timeline in timelines)
        if (timeline.isShown) timeline.id,
    };

    // ── Sur quelles frises est chaque scène ──
    final Map<String, Set<String>> timelinesOf = {};
    for (final row in await db.query('sceneTimelines')) {
      final String timelineId = row['timelineId'] as String;
      if (withCalendar.contains(timelineId)) {
        (timelinesOf[row['sceneId'] as String] ??= {}).add(timelineId);
      }
    }

    // ── Les scènes qui ont une date (sans leur texte, qui peut être long) ──
    final rows = sortRows(await db.rawQuery('''
      SELECT id, name, parentFolder, color, lastModified, icon, timeCalendar,
        startYear, startMonth, startDay, startHour, startMinute,
        endYear, endMonth, endDay, endHour, endMinute
      FROM scenes WHERE startYear IS NOT NULL
    '''));
    final List<CalendarScene> scenes = [];
    for (final Scene scene in rows.map(Scene.fromMap)) {
      final SceneTime time = scene.time!;
      final Set<String>? itsTimelines = timelinesOf[scene.id];
      final bool isShown = itsTimelines == null
          ? shown.contains(time.calendarId)
          : itsTimelines.any(checked.contains);
      if (!isShown) continue;

      if (time.calendarId == calendarId) {
        scenes.add((span: _spanOf(scene, calendarMath), precision: _precisionOf(time)));
        continue;
      }
      // Sa date est écrite dans un calendrier associé : convertie
      for (final RelatedCalendar other in related) {
        if (other.calendar.id != time.calendarId) continue;
        scenes.add((
          span: other.convert(_spanOf(scene, other.calendarMath), calendarMath),
          precision: _precisionOf(time),
        ));
      }
    }
    return (timelines: timelines, scenes: scenes);
  }

  /// La précision d'une date ; d'une période : celle de son bout le plus
  /// vague.
  ScenePrecision _precisionOf(SceneTime time) {
    final List<SceneDate> dates = [time.start!, ?time.end];
    if (dates.any((date) => date.monthId == null)) return ScenePrecision.year;
    if (dates.any((date) => date.day == null)) return ScenePrecision.month;
    return ScenePrecision.day;
  }

  /// La place de [scene] dans SON calendrier ([calendarMath]). Date
  /// incomplète : tout le mois, ou toute l'année.
  EventSpan _spanOf(Scene scene, CalendarMath calendarMath) {
    final SceneTime time = scene.time!;
    final SceneDate start = time.start!;
    final SceneDate? end = time.end;
    // En minutes depuis l'an 1 ([to] : la première minute d'après)
    final int from = calendarMath.windowOf(start).from;
    int to = calendarMath.windowOf(end ?? start).to;
    // Finir à 10 h, c'est finir à 10 h pile
    if (end?.time != null) to = calendarMath.windowOf(end!).from;

    final int minutesPerDay = calendarMath.minutesPerDay;
    final int firstDay = (from / minutesPerDay).floor();
    // Finir à minuit pile, c'est finir la veille au soir
    final int lastDay = to <= from ? firstDay : ((to - 1) / minutesPerDay).floor();
    return EventSpan(
      // Un évènement de passage, jamais enregistré : son nom, sa couleur et
      // son icône
      event: CalendarEvent(
        id: scene.id,
        parentCalendar: time.calendarId!,
        name: scene.name,
        color: scene.color ?? Colors.white.toARGB32(),
        icon: scene.icon,
        start: calendarMath.dateAt(firstDay),
        end: calendarMath.dateAt(lastDay),
        repeat: EventRepeat.everyYear, // (obligatoire, mais ne sert pas)
      ),
      firstDay: firstDay,
      lastDay: lastDay,
      from: from - firstDay * minutesPerDay,
      to: to - lastDay * minutesPerDay,
    );
  }
}
