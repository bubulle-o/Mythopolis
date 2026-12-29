import 'package:mythopolis/models/timeline.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/scene_time_rules.dart';
import 'package:mythopolis/services/scene_time_service.dart';
import 'package:mythopolis/services/timeline_rules.dart';
import 'package:mythopolis/utils/sorting.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';

/// Service des frises : créer, lire, renommer, colorier, changer de
/// calendrier, supprimer.
///
/// Noms : une frise ne peut pas porter le nom d'une autre frise
/// (majuscules ignorées), comme pour les calendriers.
class TimelineService {

  static final TimelineService _instance = TimelineService._internal();
  factory TimelineService() => _instance;
  TimelineService._internal();


  //////////////////////////////////////////////////////
  //                     LECTURE                      //
  //////////////////////////////////////////////////////

  /// Toutes les frises, de A à Z.
  Future<List<Timeline>> getAllTimelines() async {
    final db = await DatabaseHelper().database;
    final rows = await db.query('timelines');
    return rows.map(Timeline.fromMap).toList()
      ..sort((a, b) => compareText(a.name, b.name));
  }

  /// Les frises du calendrier [calendarId], de A à Z.
  Future<List<Timeline>> getTimelinesOf(String calendarId) async => [
        for (final Timeline timeline in await getAllTimelines())
          if (timeline.parentCalendar == calendarId) timeline,
      ];

  /// Comme [getTimelinesOf], pour les voir toutes ensemble : chacune a son
  /// côté de la flèche. Celles qui n'en ont pas encore le reçoivent ici, dans
  /// l'ordre de leur création : la première en haut, puis chaque fois le côté
  /// qui a le moins de scènes. Ensuite, il ne change plus tout seul.
  Future<List<Timeline>> getTimelinesWithSides(String calendarId) async {
    final List<Timeline> timelines = await getTimelinesOf(calendarId);
    if (timelines.every((timeline) => timeline.isTop != null)) return timelines;

    // Combien de scènes sur chaque frise
    final db = await DatabaseHelper().database;
    final Map<String, int> scenesOf = {
      for (final row in await db.rawQuery(
          'SELECT timelineId, COUNT(*) AS n FROM sceneTimelines GROUP BY timelineId'))
        row['timelineId'] as String: row['n'] as int,
    };
    int top = 0;
    int bottom = 0;
    void count(String id, bool isTop) =>
        isTop ? top += scenesOf[id] ?? 0 : bottom += scenesOf[id] ?? 0;

    for (final Timeline timeline in timelines) {
      if (timeline.isTop case final bool isTop) count(timeline.id, isTop);
    }
    // (Les IDs se suivent : les ranger, c'est ranger par création)
    for (final Timeline timeline in [...timelines]..sort((a, b) => a.id.compareTo(b.id))) {
      if (timeline.isTop != null) continue;
      final bool isTop = top <= bottom;
      await setSide(timeline.id, isTop: isTop);
      count(timeline.id, isTop);
    }
    return getTimelinesOf(calendarId);
  }


  //////////////////////////////////////////////////////
  //                    ÉCRITURE                      //
  //////////////////////////////////////////////////////

  /// Crée une frise, sur le calendrier [calendarId] (null = aucun).
  Future<Timeline> createTimeline(String name, String? calendarId) async {
    final Timeline timeline = Timeline(
      name: await _checkName(name),
      id: await _generateId(),
      parentCalendar: calendarId,
    );
    final db = await DatabaseHelper().database;
    await db.insert('timelines', timeline.toMap());
    return timeline;
  }

  /// Renomme la frise [id] (mêmes règles qu'à la création).
  Future<void> renameTimeline(String id, String name) async =>
      _update(id, {'name': await _checkName(name, exceptId: id)});

  /// Change la couleur de la frise [id].
  Future<void> setColor(String id, int color) => _update(id, {'color': color});

  /// Met la frise [id] au-dessus ou en dessous de la flèche commune.
  Future<void> setSide(String id, {required bool isTop}) =>
      _update(id, {'isTop': isTop ? 1 : 0});

  /// Coche ou décoche la frise [id] dans la légende.
  Future<void> setShown(String id, {required bool isShown}) =>
      _update(id, {'isShown': isShown ? 1 : 0});

  /// Change le calendrier de la frise [id] (null = aucun). Refusé si une
  /// de ses scènes a une date, ou est aussi sur une frise, d'un calendrier
  /// non associé. Vers un calendrier associé : les dates sont converties.
  Future<void> setCalendar(String id, String? calendarId) async {
    await TimelineRules.check(move: (timelineId: id, calendarId: calendarId));
    // (Une durée ou une date convertie peut créer une contradiction : alors
    // tout est annulé)
    await SceneTimeRules.apply((txn) async {
      final rows = await txn.query('timelines', where: 'id = ?', whereArgs: [id]);
      final String? before = Timeline.fromMap(rows.first).parentCalendar;
      // (Son côté sera choisi de nouveau, parmi les frises de ce calendrier)
      await txn.update('timelines',
          {'parentCalendar': calendarId, if (before != calendarId) 'isTop': null},
          where: 'id = ?', whereArgs: [id]);
      if (before != null && calendarId != null && before != calendarId) {
        await SceneTimeService().convertDates(txn, id, before, calendarId);
      }
    });
  }

  /// Supprime la frise [id]. Ses scènes restent dans leurs dossiers, avec
  /// leur date ; les positions données sur cette frise disparaissent (ON
  /// DELETE CASCADE).
  Future<void> deleteTimeline(String id) async {
    final db = await DatabaseHelper().database;
    await db.delete('timelines', where: 'id = ?', whereArgs: [id]);
  }


  //////////////////////////////////////////////////////
  //                      OUTILS                      //
  //////////////////////////////////////////////////////

  /// Change les colonnes [values] de la frise [id].
  Future<void> _update(String id, Map<String, Object?> values) async {
    final db = await DatabaseHelper().database;
    await db.update('timelines', values, where: 'id = ?', whereArgs: [id]);
  }

  /// Nom nettoyé (espaces au bout retirés). Erreur s'il est vide, ou déjà
  /// pris par une AUTRE frise que [exceptId].
  Future<String> _checkName(String name, {String? exceptId}) async {
    final String clean = name.trim();
    if (clean.isEmpty) throw Exception('Le nom de la frise est vide.');
    final db = await DatabaseHelper().database;
    final rows = await db.query(
      'timelines',
      where: 'name = ? COLLATE NOCASE AND id != ?',
      whereArgs: [clean, exceptId ?? ''],
    );
    if (rows.isNotEmpty) throw Exception('La frise « $clean » existe déjà.');
    return clean;
  }

  /// Génère un ID unique : « timeline_00001 », puis le plus grand
  /// numéro + 1.
  Future<String> _generateId() async {
    const String prefix = 'timeline_';
    final db = await DatabaseHelper().database;
    final String? lastId =
        (await db.rawQuery('SELECT MAX(id) AS last FROM timelines $notTutorial')).first['last'] as String?;
    final int nextId = lastId == null ? 1 : int.parse(lastId.substring(prefix.length)) + 1;
    return prefix + nextId.toString().padLeft(5, '0');
  }
}
