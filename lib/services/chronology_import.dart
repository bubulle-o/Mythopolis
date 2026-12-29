import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/models/calendar_link.dart';
import 'package:mythopolis/services/calendar_link_service.dart';
import 'package:mythopolis/services/calendar_service.dart';
import 'package:mythopolis/services/timeline_rules.dart';
import 'package:mythopolis/utils/calendar_math.dart';
import 'package:sqflite/sqflite.dart';

/// Un calendrier du fichier porte le nom d'un calendrier d'ici : prendre
/// celui d'ici ([use]), ou ajouter celui du fichier ([create]) ?
enum CalendarChoice { use, create }

/// Les questions que l'import pose en route. Une réponse null = annuler
/// tout l'import.
/// - calendar : le calendrier [name] existe déjà. [isSame] : les réglages
///   sont les mêmes (sinon, « utiliser » n'est pas proposé) ; [newName] : le
///   nom qu'aurait celui du fichier.
/// - folder : dans quel dossier ranger les scènes de la frise [timeline] ?
typedef ImportQuestions = ({
  Future<CalendarChoice?> Function(String name, {required bool isSame, required String newName})
      calendar,
  Future<String?> Function(String timeline) folder,
});


//////////////////////////////////////////////////////
//        IMPORT DES FRISES ET DES CALENDRIERS      //
//////////////////////////////////////////////////////

/// La partie « chronologie » de l'import (voir ImportService) : décide quels
/// calendriers du fichier sont ajoutés, et donne des noms libres.
///
/// Rien n'est écrit dans la base ici : seules les lignes du fichier
/// ([_tables]) et les nouveaux ids ([_newIds]) changent.
class ChronologyImport {
  final Database _db;
  final Map<String, List<Map<String, Object?>>> _tables;

  /// Ancien id → nouvel id (partagé avec ImportService).
  final Map<String, String> _newIds;

  ChronologyImport(this._db, this._tables, this._newIds);

  /// Les calendriers du fichier remplacés par un calendrier d'ici.
  final Set<String> _reused = {};

  /// Les lignes de [table] dans le fichier (liste vide si aucune).
  List<Map<String, Object?>> _rows(String table) => _tables.putIfAbsent(table, () => []);


  //////////////////////////////////////////////////////
  //            CALENDRIERS DE MÊME NOM               //
  //////////////////////////////////////////////////////

  /// Pose la question de chaque calendrier dont le nom existe déjà ici.
  /// Retourne false si l'utilisateur annule.
  Future<bool> matchCalendars(ImportQuestions questions) async {
    // Les noms déjà pris (en minuscules) → leur calendrier
    final Map<String, String?> idOfName = {
      for (final Calendar calendar in await CalendarService().getAllCalendars())
        calendar.name.toLowerCase(): calendar.id,
    };

    for (final Map<String, Object?> calendar in List.of(_rows('calendars'))) {
      final String fileId = calendar['id'] as String;
      final String name = calendar['name'] as String;
      final String? localId = idOfName[name.toLowerCase()];
      final String newName = freeName(name, idOfName.keys);
      if (localId != null) {
        final CalendarChoice? choice = await questions.calendar(name,
            isSame: await _isSame(fileId, localId), newName: newName);
        if (choice == null) return false;
        if (choice == CalendarChoice.use) {
          await _reuse(fileId, localId);
          continue;
        }
      }
      calendar['name'] = newName;
      idOfName[newName.toLowerCase()] = null; // pris, mais pas encore en base
    }
    await _keepNewLinks();
    return true;
  }

  /// Ce qui doit être identique pour que les dates veuillent dire la même
  /// chose. (Les couleurs et les images des mois ne comptent pas.)
  static const Map<String, List<String>> _comparedColumns = {
    'calendars': [
      'hoursPerDay', 'minutesPerHour', 'weekRestarts', 'leapEvery', 'leapExcept',
      'leapUnless', 'nameBeforeYearOne', 'hasWeekNames',
    ],
    'calendarWeekdays': ['position', 'name'],
    'calendarWeekNames': ['position', 'name'],
    'calendarMonths': [
      'position', 'monthId', 'name', 'days', 'isMonth', 'hasWeekday', 'hasLeapDay',
    ],
    'calendarEras': ['startYear', 'name'],
    'calendarSeasons': ['position', 'name', 'monthId', 'day'],
  };

  /// Le calendrier [fileId] du fichier est-il le même que [localId] ?
  Future<bool> _isSame(String fileId, String localId) async {
    for (final MapEntry(key: table, value: columns) in _comparedColumns.entries) {
      /// Des lignes → un texte par ligne, triés : faciles à comparer.
      String summaryOf(Iterable<Map<String, Object?>> rows) =>
          ([for (final row in rows) columns.map((column) => row[column]).join('\u0000')]..sort())
              .join('\n');

      final String idColumn = table == 'calendars' ? 'id' : 'parentCalendar';
      final fileRows = _rows(table).where((row) => row[idColumn] == fileId);
      final localRows = await _db.query(table, where: '$idColumn = ?', whereArgs: [localId]);
      if (summaryOf(fileRows) != summaryOf(localRows)) return false;
    }

    // Avec les autres calendriers déjà remplacés : s'ils sont associés des
    // deux côtés, leurs dates doivent se correspondre pareil
    final Map<String, int> fileOffsets = _offsetsOf(_fileNetwork(fileId));
    final Map<String, int> localOffsets =
        _offsetsOf(await CalendarLinkService().loadNetwork(localId));
    for (final String other in _reused) {
      final int? here = localOffsets[_newIds[other]];
      final int? there = fileOffsets[other];
      if (here != null && there != null && here != there) return false;
    }
    return true;
  }

  /// Le décalage de chaque calendrier associé : son ID → les heures.
  static Map<String, int> _offsetsOf(CalendarNetwork network) => {
        for (final RelatedCalendar other in network.related)
          other.calendar.id: other.offsetHours,
      };

  /// Les calendriers autour de [fileId], d'après le fichier.
  CalendarNetwork _fileNetwork(String fileId) {
    final Map<String, CalendarWithMath> all = {
      for (final row in _rows('calendars'))
        row['id'] as String: (
          calendar: Calendar.fromMap(row),
          calendarMath: CalendarMath(CalendarService.settingsFrom(row, {
            for (final MapEntry(key: table, value: order) in CalendarService.lineTables.entries)
              table: _rows(table).where((line) => line['parentCalendar'] == row['id']).toList()
                ..sort((a, b) => (a[order] as int).compareTo(b[order] as int)),
          })),
        ),
    };
    return CalendarLinkService.networkOf(
        fileId, all, _rows('calendarLinks').map(CalendarLink.fromMap).toList());
  }

  /// Remplace le calendrier [fileId] du fichier par [localId]. Ses
  /// évènements déjà là sont réutilisés ; les autres y seront ajoutés (comme
  /// les mots d'un dictionnaire).
  Future<void> _reuse(String fileId, String localId) async {
    _newIds[fileId] = localId;
    _reused.add(fileId);

    /// Deux évènements sont le même s'ils ont tout ceci en commun.
    String keyOf(Map<String, Object?> event) => [
          for (final String column in [
            'name', 'isBirth', 'startYear', 'startMonth', 'startDay', 'repeatUnit', 'repeatEvery',
          ])
            event[column],
        ].join('\u0000');
    final Map<String, String> localEvents = {
      for (final row in await _db
          .query('calendarEvents', where: 'parentCalendar = ?', whereArgs: [localId]))
        keyOf(row): row['id'] as String,
    };
    final Set<Object?> knownEvents = {};
    for (final event in _rows('calendarEvents')) {
      if (event['parentCalendar'] != fileId) continue;
      final String? localEvent = localEvents[keyOf(event)];
      if (localEvent == null) continue;
      _newIds[event['id'] as String] = localEvent;
      knownEvents.add(event['id']);
    }
    _rows('calendarEvents').removeWhere((row) => knownEvents.contains(row['id']));
    _rows('calendarEventItems').removeWhere((row) => knownEvents.contains(row['parentEvent']));
    // (Le calendrier et ses réglages restent dans _tables jusqu'à la fin des
    // questions : _fileNetwork en a besoin)
  }

  /// Garde seulement les associations qui manquent ici, et retire les
  /// calendriers remplacés, avec leurs réglages.
  Future<void> _keepNewLinks() async {
    // Le groupe de chaque calendrier : deux calendriers du même groupe sont
    // déjà reliés, on ne les associe pas une deuxième fois
    final Map<String, String> groupOf = await TimelineRules.calendarGroups();

    /// Un calendrier du fichier, une fois ici. (« nouveau » : pour ne pas
    /// confondre son ancien ID avec celui d'un calendrier d'ici)
    String keyOf(Object? fileId) => _newIds[fileId] ?? 'nouveau $fileId';

    _rows('calendarLinks').removeWhere((row) {
      final String keyA = keyOf(row['calendarA']);
      final String keyB = keyOf(row['calendarB']);
      final String a = groupOf[keyA] ??= keyA;
      final String b = groupOf[keyB] ??= keyB;
      if (a == b) return true;
      groupOf.updateAll((_, group) => group == b ? a : group);
      return false;
    });

    _rows('calendars').removeWhere((row) => _reused.contains(row['id']));
    for (final String table in CalendarService.lineTables.keys) {
      _rows(table).removeWhere((row) => _reused.contains(row['parentCalendar']));
    }
  }


  //////////////////////////////////////////////////////
  //                NOMS DES FRISES                   //
  //////////////////////////////////////////////////////

  /// Une frise du fichier arrive toujours comme une nouvelle frise, avec un
  /// nom libre.
  Future<void> prepareTimelines() async {
    final Set<String> taken = {
      for (final row in await _db.query('timelines', columns: ['name'])) row['name'] as String,
    };
    for (final timeline in _rows('timelines')) {
      final String name = freeName(timeline['name'] as String, taken);
      timeline['name'] = name;
      taken.add(name);
      // Elle rejoint les frises d'un calendrier d'ici : son côté de la flèche
      // sera choisi parmi elles
      if (_reused.contains(timeline['parentCalendar'])) timeline['isTop'] = null;
    }
  }

  /// [name], ou « name 2 », « name 3 »… s'il est dans [taken] (majuscules
  /// ignorées).
  static String freeName(String name, Iterable<String> taken) {
    final Set<String> lower = {for (final String other in taken) other.toLowerCase()};
    String free = name;
    for (int n = 2; lower.contains(free.toLowerCase()); n++) {
      free = '$name $n';
    }
    return free;
  }
}
