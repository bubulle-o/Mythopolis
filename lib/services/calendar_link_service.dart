import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/models/calendar_link.dart';
import 'package:mythopolis/services/calendar_service.dart';
import 'package:mythopolis/services/timeline_rules.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/utils/calendar_math.dart';
import 'package:sqflite/sqflite.dart';

/// Un calendrier et ses calculs.
typedef CalendarWithMath = ({Calendar calendar, CalendarMath calendarMath});

/// Les calendriers autour d'un calendrier :
/// - [related] : ceux qui lui sont reliés (directement, puis par des
///   intermédiaires) ;
/// - [available] : ceux qu'on peut encore lui associer.
typedef CalendarNetwork = ({List<RelatedCalendar> related, List<CalendarWithMath> available});

/// Service des associations entre calendriers.
///
/// Si A est associé à B, et B à C, alors A et C sont reliés aussi : on ne
/// peut pas les associer à la main, sinon les dates pourraient se
/// contredire.
class CalendarLinkService {

  static final CalendarLinkService _instance = CalendarLinkService._internal();
  factory CalendarLinkService() => _instance;
  CalendarLinkService._internal();


  //////////////////////////////////////////////////////
  //                     LECTURE                      //
  //////////////////////////////////////////////////////

  /// Les calendriers autour de [id]. Tout est relu et recalculé : si les
  /// réglages d'un calendrier ont changé, les correspondances suivent.
  /// [on] : la transaction en cours, s'il y en a une.
  Future<CalendarNetwork> loadNetwork(String id, {DatabaseExecutor? on}) async {
    final DatabaseExecutor db = on ?? await DatabaseHelper().database;
    // Tous les calendriers (de A à Z) et tous les liens
    final Map<String, CalendarWithMath> all = {
      for (final Calendar calendar in await CalendarService().getAllCalendars(on: db))
        calendar.id: (
          calendar: calendar,
          calendarMath: CalendarMath(await CalendarService().loadSettings(calendar.id, on: db)),
        ),
    };
    return networkOf(id, all, (await db.query('calendarLinks')).map(CalendarLink.fromMap).toList());
  }

  /// Comme [loadNetwork], mais parmi les calendriers [all] (ID → calendrier)
  /// et les associations [links] qu'on donne (l'import les lit dans son
  /// fichier).
  static CalendarNetwork networkOf(
      String id, Map<String, CalendarWithMath> all, List<CalendarLink> links) {
    /// Heures écoulées depuis l'an 1 du calendrier [calendarId] à la date
    /// commune de [link].
    int hoursAt(CalendarLink link, String calendarId) {
      final CalendarMath calendarMath = all[calendarId]!.calendarMath;
      return calendarMath.dayNumberOfDate(link.dateIn(calendarId)) *
          calendarMath.settings.hoursPerDay;
    }

    // De proche en proche : les voisins de [id], puis les voisins des
    // voisins… (found : aussi la file de ceux qui restent à explorer)
    final List<RelatedCalendar> found = [];
    final Set<String> seen = {id};

    /// Ajoute les voisins pas encore vus de [from] (null = [id] lui-même).
    void addNeighbours(RelatedCalendar? from) {
      final String fromId = from?.calendar.id ?? id;
      for (final CalendarLink link in links) {
        final String? otherId = link.otherThan(fromId);
        if (otherId == null || !seen.add(otherId)) continue;
        found.add(RelatedCalendar(
          calendar: all[otherId]!.calendar,
          calendarMath: all[otherId]!.calendarMath,
          // Les écarts s'ajoutent le long du chemin
          offsetHours:
              (from?.offsetHours ?? 0) + hoursAt(link, otherId) - hoursAt(link, fromId),
          link: from == null ? link : null,
          path: from == null ? const [] : [...from.path, from.calendar.name],
        ));
      }
    }

    addNeighbours(null);
    for (int i = 0; i < found.length; i++) {
      addNeighbours(found[i]); // (allonge la liste pendant qu'on la parcourt)
    }

    return (
      related: found,
      available: [
        for (final CalendarWithMath other in all.values)
          if (!seen.contains(other.calendar.id)) other,
      ],
    );
  }


  //////////////////////////////////////////////////////
  //              CALENDRIERS AFFICHÉS                //
  //////////////////////////////////////////////////////

  /// Les calendriers dont on voit les évènements quand on regarde [id] :
  /// lui-même, sauf s'il a été décoché, et ceux qu'on a cochés.
  Future<Set<String>> loadShown(String id) async {
    final db = await DatabaseHelper().database;
    final Set<String> shown = {id};
    for (final row
        in await db.query('calendarShown', where: 'parentCalendar = ?', whereArgs: [id])) {
      final String other = row['shownCalendar'] as String;
      row['isShown'] == 1 ? shown.add(other) : shown.remove(other);
    }
    return shown;
  }

  /// Retient si on voit les évènements de [other] quand on regarde [id].
  Future<void> setShown(String id, String other, bool isShown) async {
    final db = await DatabaseHelper().database;
    await db.insert(
      'calendarShown',
      {'parentCalendar': id, 'shownCalendar': other, 'isShown': isShown ? 1 : 0},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }


  //////////////////////////////////////////////////////
  //              CRÉATION, SUPPRESSION               //
  //////////////////////////////////////////////////////

  /// Associe deux calendriers. Refusé s'ils sont déjà reliés.
  Future<void> createLink(CalendarLink link) async {
    final CalendarNetwork network = await loadNetwork(link.calendarA);
    if (!network.available.any((other) => other.calendar.id == link.calendarB)) {
      throw Exception('Ces calendriers sont déjà reliés.');
    }
    final db = await DatabaseHelper().database;
    await db.insert('calendarLinks', link.toMap());
  }

  /// Supprime l'association [link] (des deux côtés). Refusé si cela sépare
  /// des frises qui partagent une scène (voir TimelineRules).
  Future<void> deleteLink(CalendarLink link) async {
    await TimelineRules.check(withoutLink: link);
    final db = await DatabaseHelper().database;
    await db.delete('calendarLinks',
        where: 'calendarA = ? AND calendarB = ?', whereArgs: [link.calendarA, link.calendarB]);
  }
}
