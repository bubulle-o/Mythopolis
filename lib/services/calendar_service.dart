import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/rubric_date_service.dart';
import 'package:mythopolis/services/scene_field_service.dart';
import 'package:mythopolis/services/scene_participant_service.dart';
import 'package:mythopolis/services/scene_time_rules.dart';
import 'package:mythopolis/services/scene_time_service.dart';
import 'package:mythopolis/services/timeline_rules.dart';
import 'package:mythopolis/utils/sorting.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';
import 'package:sqflite/sqflite.dart';

/// Service des calendriers : créer, lire, renommer, colorier, supprimer.
///
/// Noms : un calendrier ne peut pas porter le nom d'un autre calendrier
/// (majuscules ignorées), comme pour les dictionnaires.
class CalendarService {

  static final CalendarService _instance = CalendarService._internal();
  factory CalendarService() => _instance;
  CalendarService._internal();


  //////////////////////////////////////////////////////
  //                     LECTURE                      //
  //////////////////////////////////////////////////////

  /// Tous les calendriers, de A à Z (sans tenir compte des majuscules ni
  /// des accents). [on] : la transaction en cours, s'il y en a une.
  Future<List<Calendar>> getAllCalendars({DatabaseExecutor? on}) async {
    final DatabaseExecutor db = on ?? await DatabaseHelper().database;
    final rows = await db.query('calendars');
    return rows.map(Calendar.fromMap).toList()
      ..sort((a, b) => compareText(a.name, b.name));
  }

  /// Tous les réglages du calendrier [id]. Erreur s'il n'existe plus.
  /// [on] : la transaction en cours, s'il y en a une.
  Future<CalendarSettings> loadSettings(String id, {DatabaseExecutor? on}) async {
    final DatabaseExecutor db = on ?? await DatabaseHelper().database;
    final rows = await db.query('calendars', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) throw Exception("Ce calendrier n'existe plus.");
    return settingsFrom(rows.first, {
      for (final MapEntry(key: table, value: order) in lineTables.entries)
        table: await db.query(table, where: 'parentCalendar = ?', whereArgs: [id], orderBy: order),
    });
  }

  /// Les tables des réglages d'un calendrier (en plus de la sienne), et la
  /// colonne qui donne l'ordre de leurs lignes.
  static const Map<String, String> lineTables = {
    'calendarWeekdays': 'position',
    'calendarWeekNames': 'position',
    'calendarMonths': 'position',
    'calendarEras': 'startYear',
    'calendarSeasons': 'position',
  };

  /// Les réglages d'après les lignes de la base (ou d'un fichier importé) :
  /// [row] = le calendrier ; [lines] = ses lignes, dans l'ordre, pour chaque
  /// table de [lineTables].
  static CalendarSettings settingsFrom(
      Map<String, Object?> row, Map<String, List<Map<String, Object?>>> lines) {
    final int? leapEvery = row['leapEvery'] as int?;
    return CalendarSettings(
      hoursPerDay: row['hoursPerDay'] as int,
      minutesPerHour: row['minutesPerHour'] as int,
      weekRestarts: row['weekRestarts'] == 1,
      hasWeekNames: row['hasWeekNames'] == 1,
      weekNames: [
        for (final line in lines['calendarWeekNames']!) line['name'] as String,
      ],
      leapRule: leapEvery == null
          ? null
          : (
              every: leapEvery,
              except: row['leapExcept'] as int?,
              unless: row['leapUnless'] as int?,
            ),
      nameBeforeYearOne: row['nameBeforeYearOne'] as String,
      weekdays: [
        for (final line in lines['calendarWeekdays']!)
          CalendarWeekday(line['name'] as String),
      ],
      months: [
        for (final line in lines['calendarMonths']!)
          CalendarMonth(
            id: line['monthId'] as int,
            name: line['name'] as String,
            days: line['days'] as int,
            isMonth: line['isMonth'] == 1,
            hasWeekday: line['hasWeekday'] == 1,
            hasLeapDay: line['hasLeapDay'] == 1,
            color: line['color'] as int?,
            imagePath: line['imagePath'] as String?,
          ),
      ],
      eras: [
        for (final line in lines['calendarEras']!)
          CalendarEra(name: line['name'] as String, startYear: line['startYear'] as int),
      ],
      seasons: [
        for (final line in lines['calendarSeasons']!)
          CalendarSeason(
            name: line['name'] as String,
            color: line['color'] as int,
            monthId: line['monthId'] as int,
            day: line['day'] as int,
            wordId: line['wordId'] as String?,
          ),
      ],
    );
  }


  /// Le dernier mois consulté du calendrier [id] : son année et sa place
  /// parmi les vrais mois (voir CalendarMath). Jamais ouvert : 1er mois de
  /// l'an 1.
  Future<({int year, int month})> loadLastViewed(String id) async {
    final db = await DatabaseHelper().database;
    final rows = await db.query('calendars',
        columns: ['lastYear', 'lastMonth'], where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) throw Exception("Ce calendrier n'existe plus.");
    return (year: rows.first['lastYear'] as int, month: rows.first['lastMonth'] as int);
  }

  /// Retient le mois affiché, pour rouvrir le calendrier au même endroit.
  Future<void> saveLastViewed(String id, int year, int month) async {
    final db = await DatabaseHelper().database;
    await db.update('calendars', {'lastYear': year, 'lastMonth': month},
        where: 'id = ?', whereArgs: [id]);
  }


  //////////////////////////////////////////////////////
  //                    CRÉATION                      //
  //////////////////////////////////////////////////////

  /// Crée un calendrier avec les options [draft] (voir
  /// CalendarDefaults.settingsFor) et le retourne. Refusé si le nom est
  /// vide ou déjà pris.
  Future<Calendar> createCalendar(CalendarDraft draft) async {
    final String name = await _checkName(draft.name);
    final db = await DatabaseHelper().database;
    final Calendar calendar = Calendar(id: await _generateId(), name: name);
    final CalendarSettings settings = CalendarDefaults.settingsFor(draft);

    // Tout ou rien : le calendrier et ses réglages ensemble
    await db.transaction((txn) async {
      final Batch batch = txn.batch();
      batch.insert('calendars', {...calendar.toMap(), ...settings.toMap()});
      _insertLines(batch, calendar.id, settings);
      await batch.commit(noResult: true);
    });
    return calendar;
  }

  /// Ajoute à [batch] les lignes de la semaine, des mois, des ères et des
  /// saisons.
  void _insertLines(Batch batch, String calendarId, CalendarSettings settings) {
    for (int i = 0; i < settings.weekdays.length; i++) {
      batch.insert('calendarWeekdays', {
        'parentCalendar': calendarId,
        'position': i,
        'name': settings.weekdays[i].name,
      });
    }
    for (int i = 0; i < settings.weekNames.length; i++) {
      batch.insert('calendarWeekNames', {
        'parentCalendar': calendarId,
        'position': i,
        'name': settings.weekNames[i],
      });
    }
    for (int i = 0; i < settings.months.length; i++) {
      final CalendarMonth month = settings.months[i];
      batch.insert('calendarMonths', {
        'parentCalendar': calendarId,
        'position': i,
        'monthId': month.id,
        'name': month.name,
        'days': month.days,
        'isMonth': month.isMonth ? 1 : 0,
        'hasWeekday': month.hasWeekday ? 1 : 0,
        'hasLeapDay': month.hasLeapDay ? 1 : 0,
        'color': month.color,
        'imagePath': month.imagePath,
      });
    }
    for (final CalendarEra era in settings.eras) {
      batch.insert('calendarEras', {
        'parentCalendar': calendarId,
        'name': era.name,
        'startYear': era.startYear,
      });
    }
    for (int i = 0; i < settings.seasons.length; i++) {
      final CalendarSeason season = settings.seasons[i];
      batch.insert('calendarSeasons', {
        'parentCalendar': calendarId,
        'position': i,
        'name': season.name,
        'color': season.color,
        'monthId': season.monthId,
        'day': season.day,
        'wordId': season.wordId,
      });
    }
  }


  //////////////////////////////////////////////////////
  //             MODIFICATION, SUPPRESSION            //
  //////////////////////////////////////////////////////

  /// Enregistre tous les réglages du calendrier [id]. Le plus simple : on
  /// efface sa semaine, ses mois, ses ères et ses saisons, puis on les
  /// réécrit (tout ou rien : jamais de calendrier à moitié enregistré).
  /// Refusé si les scènes datées se contrediraient alors (voir
  /// SceneTimeRules). [removedMonth] : un mois vient d'être supprimé, les
  /// dates de scènes qui y étaient passent dans un autre.
  Future<void> saveSettings(String id, CalendarSettings settings,
      {MonthMove? removedMonth}) async {
    await SceneTimeRules.apply((txn) async {
      if (removedMonth != null) {
        await SceneTimeService().moveOutOfMonth(txn, id, removedMonth);
      }
      final Batch batch = txn.batch();
      batch.update('calendars', settings.toMap(), where: 'id = ?', whereArgs: [id]);
      for (final String table in [
        'calendarWeekdays', 'calendarWeekNames', 'calendarMonths', 'calendarEras',
        'calendarSeasons',
      ]) {
        batch.delete(table, where: 'parentCalendar = ?', whereArgs: [id]);
      }
      _insertLines(batch, id, settings);
      await batch.commit(noResult: true);
    });
  }

  /// Renomme le calendrier [id] (mêmes règles qu'à la création).
  Future<void> renameCalendar(String id, String name) async {
    name = await _checkName(name, exceptId: id);
    final db = await DatabaseHelper().database;
    await db.update('calendars', {'name': name}, where: 'id = ?', whereArgs: [id]);
  }

  /// Change la couleur de l'icône du calendrier [id].
  Future<void> setColor(String id, int color) async {
    final db = await DatabaseHelper().database;
    await db.update('calendars', {'color': color}, where: 'id = ?', whereArgs: [id]);
  }

  /// Supprime le calendrier [id]. Sa semaine, ses mois, ses ères et ses
  /// saisons partent avec lui (ON DELETE CASCADE). Les dates des rubriques
  /// et de l'encadré des scènes qui l'utilisaient sont vidées. Refusé si des
  /// scènes y ont leur date, ou si cela sépare des frises qui partagent une
  /// scène (voir TimelineRules).
  Future<void> deleteCalendar(String id) async {
    final List<String> scenes = await SceneTimeService().getDatedScenes(id);
    if (scenes.isNotEmpty) {
      throw Exception('Impossible : la date de ces scènes utilise ce calendrier : '
          '${scenes.map((name) => '« $name »').join(', ')}.');
    }
    await TimelineRules.check(withoutCalendar: id);
    final db = await DatabaseHelper().database;
    await db.transaction((txn) async {
      await RubricDateService().clearDates(txn, id);
      await SceneFieldService().clearDates(txn, id);
      await SceneParticipantService().clearBirthDays(txn, id);
      await txn.delete('calendars', where: 'id = ?', whereArgs: [id]);
    });
  }


  //////////////////////////////////////////////////////
  //                      OUTILS                      //
  //////////////////////////////////////////////////////

  /// Nom nettoyé (espaces au bout retirés). Erreur s'il est vide, ou déjà
  /// pris par un AUTRE calendrier que [exceptId].
  Future<String> _checkName(String name, {String? exceptId}) async {
    final String clean = name.trim();
    if (clean.isEmpty) throw Exception('Le nom du calendrier est vide.');
    final db = await DatabaseHelper().database;
    final rows = await db.query(
      'calendars',
      where: 'name = ? COLLATE NOCASE AND id != ?',
      whereArgs: [clean, exceptId ?? ''],
    );
    if (rows.isNotEmpty) throw Exception('Le calendrier « $clean » existe déjà.');
    return clean;
  }

  /// Génère un ID unique : « calendar_00001 », puis le plus grand
  /// numéro + 1.
  Future<String> _generateId() async {
    const String prefix = 'calendar_';
    final db = await DatabaseHelper().database;
    final String? lastId =
        (await db.rawQuery('SELECT MAX(id) AS last FROM calendars $notTutorial')).first['last'] as String?;
    final int nextId = lastId == null ? 1 : int.parse(lastId.substring(prefix.length)) + 1;
    return prefix + nextId.toString().padLeft(5, '0');
  }
}
