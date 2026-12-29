import 'dart:math' as math;

import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/models/calendar_link.dart';
import 'package:mythopolis/models/scene_time.dart';
import 'package:mythopolis/services/calendar_link_service.dart';
import 'package:mythopolis/services/calendar_service.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/utils/calendar_math.dart';
import 'package:mythopolis/utils/scene_dates.dart';
import 'package:sqflite/sqflite.dart';

/// Une règle entre deux moments : [later] est au plus [gap] après [earlier].
/// (Un [gap] négatif : il est au moins autant AVANT.)
typedef _Rule = ({int earlier, int later, int gap});

/// Un calendrier et son décalage (voir RelatedCalendar.offsetHours).
typedef _PlacedCalendar = ({CalendarMath calendarMath, int offsetHours});


//////////////////////////////////////////////////////
//          PAS DE CONTRADICTION DANS LE TEMPS      //
//////////////////////////////////////////////////////

/// Vérifie que toutes les scènes peuvent vraiment avoir lieu quand on le
/// dit : dates, périodes, durées et positions ensemble.
///
/// PRINCIPE. Chaque scène a deux moments inconnus : son début et sa fin.
/// Chaque date et chaque position donne une petite règle entre deux moments
/// (« A avant B » : la fin de A est au plus tard au début de B). On cherche
/// alors s'il existe des moments qui respectent toutes les règles à la
/// fois. Une date incomplète laisse plus de liberté : « an 3 » avant
/// « Janvier, an 3 » est donc permis.
///
/// UNITÉ. Tout est compté en millièmes de seconde, pour comparer des
/// calendriers associés, dont les heures durent pareil.
class SceneTimeRules {
  SceneTimeRules._();

  static const int _hour = 3600000;

  /// Fait [change] dans la base, puis vérifie. S'il y a une contradiction :
  /// TOUT est annulé (c'est une transaction), et l'erreur nomme les scènes.
  ///
  /// Dans [change], utiliser seulement `txn` (jamais DatabaseHelper : la
  /// base attendrait la fin de la transaction, pour toujours).
  static Future<void> apply(Future<void> Function(Transaction txn) change) async {
    final db = await DatabaseHelper().database;
    await db.transaction((txn) async {
      await change(txn);
      await _check(txn);
    });
  }

  static Future<void> _check(Transaction txn) async {
    // Seulement les scènes qui ont un temps ou une position
    final scenes = await txn.rawQuery('''
      SELECT * FROM scenes
      WHERE startYear IS NOT NULL OR durationCount IS NOT NULL
        OR id IN (SELECT sceneId FROM scenePositions UNION SELECT otherId FROM scenePositions)
    ''');
    if (scenes.isEmpty) return;

    // Les moments sont numérotés : 0 = l'an 1 (fixe), puis le début et la
    // fin de chaque scène
    final Map<String, int> startOf = {
      for (int i = 0; i < scenes.length; i++) scenes[i]['id'] as String: 1 + 2 * i,
    };
    final List<_Rule> rules = [];

    /// [later] arrive au plus tard [gap] après [earlier].
    void atMost(int later, int earlier, int gap) =>
        rules.add((earlier: earlier, later: later, gap: gap));

    /// Le moment [moment] est entre [from] et [to] (depuis l'an 1).
    void between(int moment, int from, int to) {
      atMost(moment, 0, to);
      atMost(0, moment, -from);
    }

    final Map<String, _PlacedCalendar> calendars = await _loadCalendars(txn, {
      for (final row in scenes)
        if (row['timeCalendar'] case final String id) id,
    });
    final Map<String, List<CalendarMath>> calendarsOfScene =
        scenes.any((row) => row['durationCount'] != null)
            ? await _loadTimelineCalendars(txn)
            : const {};

    // ── Les règles de chaque scène ──
    for (final row in scenes) {
      final int start = startOf[row['id']]!;
      final int end = start + 1;
      atMost(start, end, -1); // elle finit après avoir commencé

      final SceneTime? time = SceneTime.fromMap(row);
      if (time == null) continue;
      if (time.start case final SceneDate first) {
        final _PlacedCalendar calendar = calendars[time.calendarId]!;
        final from = _windowOf(calendar, first);
        final SceneDate? last = time.end;
        if (last == null) {
          // Une date : la scène est quelque part dedans
          between(start, from.from, from.to);
          between(end, from.from, from.to);
        } else {
          // Une période. Un bout précis au jour près compte en entier : du
          // début du premier jour à la fin du dernier. Un bout incomplet
          // reste « quelque part dedans ».
          between(start, from.from, first.day == null ? from.to : from.from);
          final to = _windowOf(calendar, last);
          if (last.time != null) {
            between(end, to.from, to.from);
          } else {
            between(end, last.day == null ? to.from : to.to, to.to);
          }
        }
      } else {
        // Une durée, selon les calendriers de ses frises (sans calendrier :
        // celui du vrai monde)
        final List<CalendarMath> maths = calendarsOfScene[row['id']] ?? [_realWorld];
        final lengths = [for (final m in maths) _lengthOf(time.unit!, m)];
        atMost(start, end, -time.count! * lengths.map((l) => l.shortest).reduce(math.min));
        atMost(end, start, time.count! * lengths.map((l) => l.longest).reduce(math.max));
      }
    }

    // ── Les règles des positions ──
    for (final row in await txn.query('scenePositions')) {
      final int startA = startOf[row['sceneId']]!;
      final int startB = startOf[row['otherId']]!;
      final int endA = startA + 1;
      final int endB = startB + 1;
      switch (PositionKind.values.byName(row['kind'] as String)) {
        case PositionKind.before:
          atMost(endA, startB, 0);
        case PositionKind.during:
          atMost(startB, startA, 0);
          atMost(endA, endB, 0);
        case PositionKind.parallel:
          atMost(startA, endB, -1);
          atMost(startB, endA, -1);
        // Jamais enregistrés : voir SceneTimeService.addPosition
        case PositionKind.after || PositionKind.contains:
          break;
      }
    }

    final Set<int>? conflict = _findConflict(1 + 2 * scenes.length, rules);
    if (conflict == null) return;
    // Les moments en cause → le nom de leurs scènes
    final List<String> names = [
      for (int i = 0; i < scenes.length; i++)
        if (conflict.contains(1 + 2 * i) || conflict.contains(2 + 2 * i))
          '« ${scenes[i]['name']} »',
    ];
    if (names.length == 1) {
      throw Exception('Impossible : la fin de ${names.first} serait avant son début.');
    }
    final String last = names.removeLast();
    throw Exception('Impossible : ${names.join(', ')} et $last se contrediraient dans le temps.');
  }


  //////////////////////////////////////////////////////
  //             RECHERCHE D'UNE CONTRADICTION        //
  //////////////////////////////////////////////////////

  /// Cherche une contradiction entre [rules]. Retourne les moments en cause
  /// (null : tout est possible).
  ///
  /// C'est l'algorithme de Bellman-Ford : tous les moments partent de 0, et
  /// chaque règle non respectée avance un moment. Si tout est possible, ça
  /// s'arrête en moins de [count] tours. Sinon, des règles se répondent en
  /// boucle sans fin : cette boucle est la contradiction.
  static Set<int>? _findConflict(int count, List<_Rule> rules) {
    final List<int> moments = List.filled(count, 0);

    /// Pour chaque moment : celui qui l'a fait avancer en dernier.
    final List<int> movedBy = List.filled(count, -1);
    int moved = -1;
    for (int turn = 0; turn < count; turn++) {
      moved = -1;
      for (final _Rule rule in rules) {
        final int limit = moments[rule.earlier] + rule.gap;
        if (moments[rule.later] > limit) {
          moments[rule.later] = limit;
          movedBy[rule.later] = rule.earlier;
          moved = rule.later;
        }
      }
      if (moved < 0) return null; // plus rien ne bouge : tout est respecté
    }

    // On remonte assez loin pour être sûr d'être DANS la boucle…
    for (int i = 0; i < count; i++) {
      moved = movedBy[moved];
    }
    // … puis on en fait le tour
    final Set<int> loop = {};
    while (loop.add(moved)) {
      moved = movedBy[moved];
    }
    return loop;
  }


  //////////////////////////////////////////////////////
  //                   CALENDRIERS                    //
  //////////////////////////////////////////////////////

  /// Les calendriers [ids], et ceux qui leur sont associés, placés les uns
  /// par rapport aux autres.
  static Future<Map<String, _PlacedCalendar>> _loadCalendars(
      Transaction txn, Set<String> ids) async {
    final Map<String, _PlacedCalendar> result = {};
    for (final String id in ids) {
      if (result.containsKey(id)) continue; // associé à un précédent
      result[id] = (
        calendarMath: CalendarMath(await CalendarService().loadSettings(id, on: txn)),
        offsetHours: 0,
      );
      final CalendarNetwork network = await CalendarLinkService().loadNetwork(id, on: txn);
      for (final RelatedCalendar other in network.related) {
        result[other.calendar.id] =
            (calendarMath: other.calendarMath, offsetHours: other.offsetHours);
      }
    }
    return result;
  }

  /// Les calendriers des frises de chaque scène (ID de la scène → les
  /// calculs ; absente si elle n'en a aucun).
  static Future<Map<String, List<CalendarMath>>> _loadTimelineCalendars(Transaction txn) async {
    final Map<String, CalendarMath> maths = {};
    final Map<String, List<CalendarMath>> result = {};
    for (final row in await txn.rawQuery('''
      SELECT DISTINCT sceneTimelines.sceneId, timelines.parentCalendar FROM sceneTimelines
      JOIN timelines ON timelines.id = sceneTimelines.timelineId
      JOIN scenes ON scenes.id = sceneTimelines.sceneId
      WHERE timelines.parentCalendar IS NOT NULL AND scenes.durationCount IS NOT NULL
    ''')) {
      final String id = row['parentCalendar'] as String;
      final CalendarMath calendarMath =
          maths[id] ??= CalendarMath(await CalendarService().loadSettings(id, on: txn));
      (result[row['sceneId'] as String] ??= []).add(calendarMath);
    }
    return result;
  }

  /// SceneDates.windowOf, en millièmes de seconde, à la même origine pour
  /// tous les calendriers associés.
  static ({int from, int to}) _windowOf(_PlacedCalendar calendar, SceneDate date) {
    final int minutesPerHour = calendar.calendarMath.settings.minutesPerHour;
    int convert(int minutes) {
      final int total = minutes * _hour;
      // (Division arrondie vers le bas, même avant l'an 1)
      return (total - total % minutesPerHour) ~/ minutesPerHour - calendar.offsetHours * _hour;
    }

    final window = calendar.calendarMath.windowOf(date);
    return (from: convert(window.from), to: convert(window.to));
  }

  /// La durée la plus courte et la plus longue de [unit] : un mois ou une
  /// année ne dure pas toujours pareil.
  static ({int shortest, int longest}) _lengthOf(DurationUnit unit, CalendarMath calendarMath) {
    final CalendarSettings settings = calendarMath.settings;
    final int day = settings.hoursPerDay * _hour;
    // Le jour en plus des années bissextiles
    final int leapDay = settings.leapRule == null ? 0 : 1;
    switch (unit) {
      case DurationUnit.minute:
        final int minute = _hour ~/ settings.minutesPerHour;
        return (shortest: minute, longest: minute);
      case DurationUnit.hour:
        return (shortest: _hour, longest: _hour);
      case DurationUnit.day:
        return (shortest: day, longest: day);
      case DurationUnit.week:
        final int week = settings.weekdays.length * day;
        return (shortest: week, longest: week);
      case DurationUnit.month:
        final lengths = calendarMath.months.map((month) => month.days);
        return (
          shortest: lengths.reduce(math.min) * day,
          longest: (lengths.reduce(math.max) + leapDay) * day,
        );
      case DurationUnit.year:
        return (
          shortest: settings.daysPerYear * day,
          longest: (settings.daysPerYear + leapDay) * day,
        );
    }
  }

  /// Le calendrier du vrai monde.
  static final CalendarMath _realWorld = CalendarMath(CalendarDefaults.settingsFor((
    name: '',
    hoursPerDay: CalendarDefaults.hoursPerDay,
    minutesPerHour: CalendarDefaults.minutesPerHour,
    daysPerWeek: CalendarDefaults.weekdayNames.length,
    monthsPerYear: CalendarDefaults.monthNames.length,
    daysPerYear: CalendarDefaults.daysPerYear,
  )));
}
