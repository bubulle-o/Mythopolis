import 'package:mythopolis/models/calendar_link.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/utils/sorting.dart';

/// Une frise [timelineId] qui passe au calendrier [calendarId] (null = aucun).
typedef TimelineMove = ({String timelineId, String? calendarId});

/// La règle des frises qui partagent une scène.
///
/// Une scène peut être sur plusieurs frises seulement si elles sont du même
/// GROUPE :
/// - toutes sans calendrier ;
/// - ou toutes avec le même calendrier, ou des calendriers associés (même
///   de proche en proche : A relié à B, B relié à C).
class TimelineRules {
  TimelineRules._();

  /// Le groupe des frises sans calendrier.
  static const String _noCalendar = '';

  /// Le groupe de chaque frise : ID de la frise → nom du groupe. Deux
  /// frises de même groupe peuvent partager une scène.
  ///
  /// Les paramètres font COMME SI un changement était déjà fait, pour savoir
  /// ce qu'il donnerait : frise changée de calendrier ([move]), calendrier
  /// supprimé ([withoutCalendar]), association supprimée ([withoutLink]).
  static Future<Map<String, String>> groups({
    TimelineMove? move,
    String? withoutCalendar,
    CalendarLink? withoutLink,
  }) async {
    final db = await DatabaseHelper().database;
    final Map<String, String> groupOf =
        await calendarGroups(withoutCalendar: withoutCalendar, withoutLink: withoutLink);

    // Le groupe d'une frise est celui de son calendrier
    final Map<String, String> result = {};
    for (final row in await db.query('timelines')) {
      final String id = row['id'] as String;
      final Object? calendar =
          move?.timelineId == id ? move!.calendarId : row['parentCalendar'];
      result[id] = groupOf[calendar] ?? _noCalendar;
    }
    return result;
  }

  /// Le groupe de chaque calendrier : ID → nom du groupe. (Mêmes
  /// paramètres que [groups].)
  static Future<Map<String, String>> calendarGroups({
    String? withoutCalendar,
    CalendarLink? withoutLink,
  }) async {
    final db = await DatabaseHelper().database;

    // Au départ, chaque calendrier est seul dans son groupe
    final Map<String, String> groupOf = {
      for (final row in await db.query('calendars', columns: ['id']))
        if (row['id'] != withoutCalendar) row['id'] as String: row['id'] as String,
    };

    // Chaque association réunit deux groupes
    for (final row in await db.query('calendarLinks')) {
      final CalendarLink link = CalendarLink.fromMap(row);
      if (link.calendarA == withoutLink?.calendarA &&
          link.calendarB == withoutLink?.calendarB) {
        continue;
      }
      final String? a = groupOf[link.calendarA];
      final String? b = groupOf[link.calendarB];
      if (a == null || b == null) continue; // calendrier « supprimé »
      groupOf.updateAll((_, group) => group == b ? a : group);
    }
    return groupOf;
  }

  /// Vérifie qu'un changement (mêmes paramètres que [groups]) ne sépare pas
  /// des frises qui partagent une scène, ni une scène de sa date. Erreur
  /// sinon, avec le nom des scènes concernées.
  static Future<void> check({
    TimelineMove? move,
    String? withoutCalendar,
    CalendarLink? withoutLink,
  }) async {
    final Map<String, String> groupOf = await groups(
        move: move, withoutCalendar: withoutCalendar, withoutLink: withoutLink);
    final Map<String, String> groupOfCalendar =
        await calendarGroups(withoutCalendar: withoutCalendar, withoutLink: withoutLink);
    final db = await DatabaseHelper().database;

    // Les groupes de chaque scène (ses frises, et le calendrier de sa
    // date) : il ne doit y en avoir qu'un
    final Map<String, String> names = {};
    final Map<String, Set<String>> groupsOfScene = {};
    for (final row in sortRows(await db.rawQuery('''
      SELECT scenes.id, scenes.name, scenes.timeCalendar, sceneTimelines.timelineId FROM scenes
      JOIN sceneTimelines ON sceneTimelines.sceneId = scenes.id
    '''))) {
      final String id = row['id'] as String;
      names[id] = row['name'] as String;
      final Set<String> groups = groupsOfScene[id] ??= {};
      groups.add(groupOf[row['timelineId']]!);
      if (groupOfCalendar[row['timeCalendar']] case final String group) groups.add(group);
    }
    final List<String> problems = [
      for (final id in names.keys)
        if (groupsOfScene[id]!.length > 1) '« ${names[id]} »',
    ];
    if (problems.isEmpty) return;
    throw Exception('Impossible : la date ou les frises de ces scènes auraient des '
        'calendriers non associés : ${problems.join(', ')}.');
  }
}
