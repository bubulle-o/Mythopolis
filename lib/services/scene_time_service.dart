import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/models/calendar_link.dart';
import 'package:mythopolis/models/scene.dart';
import 'package:mythopolis/models/scene_time.dart';
import 'package:mythopolis/models/timeline.dart';
import 'package:mythopolis/services/calendar_link_service.dart';
import 'package:mythopolis/services/calendar_service.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/scene_time_rules.dart';
import 'package:mythopolis/utils/calendar_math.dart';
import 'package:mythopolis/utils/scene_dates.dart';
import 'package:sqflite/sqflite.dart';

/// Ce que l'encadré d'une scène montre de sa place dans le temps :
/// - [label] : son temps en toutes lettres (null : aucun) ;
/// - [timelines] : ses frises, de A à Z ;
/// - [positions] : par rapport aux autres scènes de ces frises.
typedef ScenePlacement = ({
  String? label,
  List<Timeline> timelines,
  List<ScenePosition> positions,
});

/// Un mois supprimé : ses dates passent au 1er jour du mois [nextId],
/// [yearShift] années plus tard.
typedef MonthMove = ({int monthId, int nextId, int yearShift});

/// Service du temps des scènes (date, période, durée) et de leurs positions
/// (avant, après, pendant, en parallèle).
///
/// Une position appartient à UNE frise. En base (table `scenePositions`),
/// elle n'est écrite qu'une fois : « B après A » est rangé « A avant B ».
/// Tout changement qui pourrait créer une contradiction passe par
/// SceneTimeRules.apply.
class SceneTimeService {

  static final SceneTimeService _instance = SceneTimeService._internal();
  factory SceneTimeService() => _instance;
  SceneTimeService._internal();


  //////////////////////////////////////////////////////
  //                     LECTURE                      //
  //////////////////////////////////////////////////////

  /// La place de [scene] dans le temps, pour son encadré.
  Future<ScenePlacement> loadPlacement(Scene scene) async {
    final db = await DatabaseHelper().database;
    final timelines = await db.rawQuery('''
      SELECT timelines.* FROM timelines
      JOIN sceneTimelines ON sceneTimelines.timelineId = timelines.id
      WHERE sceneTimelines.sceneId = ?
      ORDER BY timelines.name COLLATE NOCASE
    ''', [scene.id]);

    // Les positions où la scène est écrite en premier, et celles où elle est
    // l'autre
    final rows = await db.rawQuery('''
      SELECT p.*, a.name AS sceneName, b.name AS otherName FROM scenePositions p
      JOIN scenes a ON a.id = p.sceneId
      JOIN scenes b ON b.id = p.otherId
      WHERE p.sceneId = ? OR p.otherId = ?
    ''', [scene.id, scene.id]);
    final List<ScenePosition> positions = [
      for (final row in rows)
        if (PositionKind.values.byName(row['kind'] as String) case final PositionKind kind)
          row['sceneId'] == scene.id
              ? (
                  timelineId: row['timelineId'] as String,
                  kind: kind,
                  otherId: row['otherId'] as String,
                  otherName: row['otherName'] as String,
                )
              : (
                  timelineId: row['timelineId'] as String,
                  kind: kind.opposite,
                  otherId: row['sceneId'] as String,
                  otherName: row['sceneName'] as String,
                ),
    ];
    // Avant, après, pendant… puis de A à Z
    positions.sort((a, b) => a.kind != b.kind
        ? a.kind.index - b.kind.index
        : a.otherName.toLowerCase().compareTo(b.otherName.toLowerCase()));

    return (
      label: await _labelOf(scene.time),
      timelines: timelines.map(Timeline.fromMap).toList(),
      positions: positions,
    );
  }

  /// [time] en toutes lettres : « Janvier, an 3 », « 1 Janvier, an 3 →
  /// 5 Janvier, an 3 », « 3 jours ».
  Future<String?> _labelOf(SceneTime? time) async {
    if (time == null) return null;
    if (time.start case final SceneDate start) {
      final CalendarMath calendarMath =
          CalendarMath(await CalendarService().loadSettings(time.calendarId!));
      final SceneDate? end = time.end;
      final String first = calendarMath.sceneDateLabel(start);
      return end == null ? first : '$first → ${calendarMath.sceneDateLabel(end)}';
    }
    final int count = time.count!;
    return '$count ${count == 1 ? time.unit!.singular : time.unit!.plural}';
  }

  /// Les calendriers où l'on peut écrire la date de [scene] : ceux de ses
  /// frises [timelines], et celui de sa date actuelle. Vide : pas de date
  /// possible.
  Future<List<CalendarWithMath>> loadCalendars(Scene scene, List<Timeline> timelines) async {
    final Set<String?> ids = {
      scene.time?.calendarId,
      for (final Timeline timeline in timelines) timeline.parentCalendar,
    };
    return [
      for (final Calendar calendar in await CalendarService().getAllCalendars())
        if (ids.contains(calendar.id))
          (
            calendar: calendar,
            calendarMath: CalendarMath(await CalendarService().loadSettings(calendar.id)),
          ),
    ];
  }

  /// Les noms des scènes qui ont une date du calendrier [calendarId].
  Future<List<String>> getDatedScenes(String calendarId) async {
    final db = await DatabaseHelper().database;
    final rows = await db.query('scenes',
        columns: ['name'],
        where: 'timeCalendar = ?',
        whereArgs: [calendarId],
        orderBy: 'name COLLATE NOCASE');
    return [for (final row in rows) row['name'] as String];
  }


  //////////////////////////////////////////////////////
  //                    ÉCRITURE                      //
  //////////////////////////////////////////////////////

  /// Donne le temps [time] à la scène [id] (null = l'enlève). Refusé s'il
  /// contredit les autres scènes.
  Future<void> setTime(String id, SceneTime? time) => SceneTimeRules.apply((txn) async {
        await txn.update('scenes', SceneTime.toMap(time), where: 'id = ?', whereArgs: [id]);
      });

  /// Sur la frise [timelineId], la scène [id] se passe [kind] (avant,
  /// après…) la scène [otherId]. Refusé si elles y ont déjà une position,
  /// ou si c'est impossible.
  Future<void> addPosition(String timelineId, String id, PositionKind kind, String otherId) {
    // « Après » et « contient » : rangés dans l'autre sens
    if (kind == PositionKind.after || kind == PositionKind.contains) {
      return addPosition(timelineId, otherId, kind.opposite, id);
    }
    return SceneTimeRules.apply((txn) async {
      final existing = await txn.rawQuery('''
        SELECT p.kind, a.name AS sceneName, b.name AS otherName FROM scenePositions p
        JOIN scenes a ON a.id = p.sceneId
        JOIN scenes b ON b.id = p.otherId
        WHERE p.timelineId = ? AND p.sceneId IN (?, ?) AND p.otherId IN (?, ?)
      ''', [timelineId, id, otherId, id, otherId]);
      if (existing.isNotEmpty) {
        final row = existing.first;
        final String label =
            PositionKind.values.byName(row['kind'] as String).label.toLowerCase();
        throw Exception('Impossible : « ${row['sceneName']} » est déjà $label '
            '« ${row['otherName']} » sur cette frise. Enlève d\'abord cette position.');
      }
      await txn.insert('scenePositions', {
        'timelineId': timelineId,
        'sceneId': id,
        'kind': kind.name,
        'otherId': otherId,
      });
    });
  }

  /// Enlève la [position] de la scène [id].
  Future<void> removePosition(String id, ScenePosition position) async {
    final db = await DatabaseHelper().database;
    await db.delete(
      'scenePositions',
      where: 'timelineId = ? AND sceneId IN (?, ?) AND otherId IN (?, ?)',
      whereArgs: [position.timelineId, id, position.otherId, id, position.otherId],
    );
  }

  /// La scène [id] quitte la frise [timelineId] (null : toutes, elle va
  /// être supprimée) : ses positions y sont effacées. Mais si elle était
  /// entre deux autres (A, elle, C), alors A reste avant C.
  Future<void> forgetPositions(Transaction txn, String id, {String? timelineId}) async {
    // (OR IGNORE : A est peut-être déjà avant C)
    await txn.rawInsert('''
      INSERT OR IGNORE INTO scenePositions(timelineId, sceneId, kind, otherId)
      SELECT a.timelineId, a.sceneId, 'before', c.otherId
      FROM scenePositions a
      JOIN scenePositions c ON c.timelineId = a.timelineId AND c.sceneId = a.otherId
      WHERE a.otherId = ? AND a.kind = 'before' AND c.kind = 'before'
        AND a.timelineId = COALESCE(?, a.timelineId)
    ''', [id, timelineId]);
    await txn.rawDelete('''
      DELETE FROM scenePositions
      WHERE (sceneId = ? OR otherId = ?) AND timelineId = COALESCE(?, timelineId)
    ''', [id, id, timelineId]);
  }


  //////////////////////////////////////////////////////
  //            CHANGEMENTS D'UN CALENDRIER           //
  //////////////////////////////////////////////////////

  /// Combien de scènes ont une date dans le mois [monthId] du calendrier
  /// [calendarId] ?
  Future<int> countInMonth(String calendarId, int monthId) async {
    final db = await DatabaseHelper().database;
    final rows = await db.rawQuery('''
      SELECT COUNT(*) AS n FROM scenes
      WHERE timeCalendar = ? AND (startMonth = ? OR endMonth = ?)
    ''', [calendarId, monthId, monthId]);
    return rows.first['n'] as int;
  }

  /// Un mois va être supprimé : ses dates passent dans un autre, comme les
  /// évènements. (Un mois sans jour reste sans jour ; l'heure, elle, ne veut
  /// plus rien dire : elle est enlevée.)
  Future<void> moveOutOfMonth(Transaction txn, String calendarId, MonthMove move) async {
    for (final String side in ['start', 'end']) {
      await txn.rawUpdate('''
        UPDATE scenes SET
          ${side}Year = ${side}Year + ?,
          ${side}Month = ?,
          ${side}Day = CASE WHEN ${side}Day IS NULL THEN NULL ELSE 1 END,
          ${side}Hour = NULL,
          ${side}Minute = NULL
        WHERE timeCalendar = ? AND ${side}Month = ?
      ''', [move.yearShift, move.nextId, calendarId, move.monthId]);
    }
  }

  /// La frise [timelineId] vient de passer du calendrier [from] au
  /// calendrier associé [to] : les dates de ses scènes y sont converties.
  /// (Sauf si la scène est aussi sur une autre frise du calendrier [from] :
  /// sa date peut y rester.)
  Future<void> convertDates(
      Transaction txn, String timelineId, String from, String to) async {
    final rows = await txn.rawQuery('''
      SELECT scenes.* FROM scenes
      JOIN sceneTimelines ON sceneTimelines.sceneId = scenes.id
      WHERE sceneTimelines.timelineId = ? AND scenes.timeCalendar = ?
        AND NOT EXISTS (
          SELECT 1 FROM sceneTimelines other
          JOIN timelines ON timelines.id = other.timelineId
          WHERE other.sceneId = scenes.id AND timelines.parentCalendar = ?)
    ''', [timelineId, from, from]);
    if (rows.isEmpty) return;

    final CalendarMath here =
        CalendarMath(await CalendarService().loadSettings(from, on: txn));
    final CalendarNetwork network = await CalendarLinkService().loadNetwork(from, on: txn);
    final RelatedCalendar there =
        network.related.firstWhere((other) => other.calendar.id == to);
    for (final row in rows) {
      final SceneTime time = SceneTime.fromMap(row)!;
      final SceneDate? end = time.end;
      final SceneTime converted = SceneTime.date(to, here.convertTo(there, time.start!),
          end == null ? null : here.convertTo(there, end));
      await txn.update('scenes', SceneTime.toMap(converted),
          where: 'id = ?', whereArgs: [row['id']]);
    }
  }
}
