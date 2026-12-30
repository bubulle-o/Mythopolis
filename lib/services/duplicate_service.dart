import 'package:mythopolis/services/calendar_service.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/export_service.dart';
import 'package:mythopolis/services/import_service.dart';
import 'package:mythopolis/services/last_modified.dart';
import 'package:sqflite/sqflite.dart';

//////////////////////////////////////////////////////
//   DUPLIQUER UN DOSSIER, DICTIONNAIRE, CALENDRIER //
//////////////////////////////////////////////////////

/// « Dupliquer » pour ce qui contient beaucoup d'autres choses. (Une note,
/// une fiche… seule est dupliquée par son propre service.)
///
/// Étapes, toutes dans une transaction (tout est copié, ou rien) :
/// 1. on lit les lignes de l'objet, puis celles de son contenu, de table en
///    table (voir [_contents]) ;
/// 2. chaque objet lu reçoit un nouvel id ;
/// 3. on écrit les copies. Partout où l'id d'un objet COPIÉ est écrit
///    (dossier parent, lien dans un texte…), il est remplacé par le nouveau.
///    Un lien vers un objet qui n'est pas dans la copie ne change pas.
///
/// Les images ne sont pas recopiées : la copie utilise les mêmes fichiers.
class DuplicateService {

  static final DuplicateService _instance = DuplicateService._internal();
  factory DuplicateService() => _instance;
  DuplicateService._internal();

  /// Ce que contient chaque table : les tables de son contenu, et la colonne
  /// qui y donne l'id du parent.
  /// (Pas les positions des scènes entre elles : voir [_withoutTime].)
  static final Map<String, List<(String table, String column)>> _contents = {
    'folders': [
      ('folders', 'parentFolder'), // sous-dossiers, et ainsi de suite
      ('notes', 'parentFolder'),
      ('sheets', 'parentFolder'),
      ('rubrics', 'parentFolder'),
      ('maps', 'parentFolder'),
      ('scenes', 'parentFolder'),
    ],
    'sheets': [('pages', 'parentSheet')],
    'pages': [
      ('textZones', 'parentPage'),
      ('photoZones', 'parentPage'),
      ('ratingZones', 'parentPage'),
      ('choiceZones', 'parentPage'),
    ],
    'choiceZones': [('zoneChoices', 'parentZone')],
    'rubrics': [('rubricRows', 'rubricId'), ('rubricValues', 'rubricId')],
    'maps': [('pins', 'parentMap')],
    'scenes': [
      ('sceneTimelines', 'sceneId'),
      ('sceneParticipants', 'sceneId'),
      ('sceneFields', 'sceneId'),
    ],
    'sceneParticipants': [('sceneParticipantLinks', 'participantId')],
    'dictionaries': [('dictionaryWords', 'parentDictionary')],
    'calendars': [
      for (final String table in CalendarService.lineTables.keys) (table, 'parentCalendar'),
      ('calendarEvents', 'parentCalendar'),
    ],
    'calendarEvents': [('calendarEventItems', 'parentEvent')],
  };

  /// Tables dont l'id est un simple numéro, donné par la base elle-même.
  static const Set<String> _numbered = {'sceneParticipants', 'sceneFields'};


  //////////////////////////////////////////////////////
  //                    ACTIONS                       //
  //////////////////////////////////////////////////////

  /// Copie le dossier [id] et tout son contenu, au même endroit.
  Future<void> duplicateFolder(String id) => _duplicate('folders', id);

  /// « Dupliquer vers… » : copie l'objet [id] de la table [table] (dossier,
  /// note, fiche, rubrique, carte ou scène) dans le dossier [destination]
  /// (null = l'accueil, pour un dossier seulement).
  Future<void> duplicateTo(String table, String id, String? destination) =>
      _duplicate(table, id, moveTo: (folder: destination));

  /// Copie le dictionnaire [id] avec tous ses mots.
  Future<void> duplicateDictionary(String id) => _duplicate('dictionaries', id);

  /// Copie le calendrier [id] et ses réglages ; [withEvents] : avec ses
  /// évènements et ses naissances. Ses frises, les dates des scènes et ses
  /// associations avec d'autres calendriers restent sur l'original.
  Future<void> duplicateCalendar(String id, {required bool withEvents}) =>
      _duplicate('calendars', id, skipped: withEvents ? const {} : const {'calendarEvents'});


  //////////////////////////////////////////////////////
  //                    LA COPIE                      //
  //////////////////////////////////////////////////////

  /// Copie l'objet [rootId] de [rootTable], sans les tables [skipped].
  /// [moveTo] : le dossier où ranger la copie (null = au même endroit).
  Future<void> _duplicate(String rootTable, String rootId,
      {Set<String> skipped = const {}, ({String? folder})? moveTo}) async {
    final Database db = await DatabaseHelper().database;
    await db.transaction((txn) async {
      // Les liens entre les lignes sont vérifiés à la fin seulement :
      // l'ordre d'écriture n'a donc pas d'importance
      await txn.execute('PRAGMA defer_foreign_keys = ON');

      // ── 1. Lire l'objet et tout son contenu ──
      final Map<String, List<Map<String, Object?>>> tables = {};
      Future<void> collect(String table, String column, List<Object> ids) async {
        if (ids.isEmpty || skipped.contains(table)) return;
        final rows = await ExportService.whereIn(txn, table, column, ids);
        tables.putIfAbsent(table, () => []).addAll(rows);
        for (final (String child, String parentColumn) in _contents[table] ?? const []) {
          await collect(child, parentColumn, [for (final row in rows) row['id']!]);
        }
      }
      await collect(rootTable, 'id', [rootId]);
      if (tables[rootTable]!.isEmpty) throw Exception("Cet objet n'existe plus.");

      // ── 2. Un nouvel id pour chaque objet ──
      final Map<Object, Object> newIds = {};
      for (final MapEntry(key: table, value: rows) in tables.entries) {
        final (String, int)? format = ImportService.idFormats[table];
        if (format == null) continue; // table sans id, ou à numéros
        final (String prefix, int digits) = format;
        int next = await ImportService.nextNumber(txn, table, prefix);
        for (final row in rows) {
          newIds[row['id']!] = prefix + (next++).toString().padLeft(digits, '0');
        }
      }

      // ── 3. Écrire les copies ──
      final int now = LastModified.now();
      final Map<Object, Object> newParticipants = {}; // numéros des participants
      // (Les participants passent avant leurs liens : ordre de lecture)
      for (final MapEntry(key: table, value: rows) in tables.entries) {
        for (final row in rows) {
          final Map<String, Object?> copy = row.map(
              (column, value) => MapEntry(column, _translate(value, newIds)));
          if (copy.containsKey('lastModified')) copy['lastModified'] = now;
          if (row['id'] == rootId) {
            if (moveTo != null) copy['parentFolder'] = moveTo.folder;
            // (Nom libre là où va la copie)
            copy['name'] = await _freeName(txn, rootTable, copy);
          }
          if (table == 'scenes') copy.addAll(_withoutTime);
          if (table == 'sceneParticipantLinks') {
            copy['participantId'] = newParticipants[row['participantId']];
          }
          if (_numbered.contains(table)) copy.remove('id'); // numéro donné par la base
          final int number = await txn.insert(table, copy);
          if (table == 'sceneParticipants') newParticipants[row['id']!] = number;
        }
      }

      // ── 4. Les étiquettes des objets copiés ──
      final tags = await ExportService.whereIn(txn, 'objectTags', 'objectId', newIds.keys.toList());
      for (final tag in tags) {
        await txn.insert('objectTags', {...tag, 'objectId': newIds[tag['objectId']]});
      }
    });
  }

  /// Comme quand on duplique une scène seule : sa copie n'a ni date, ni
  /// durée (ni position par rapport aux autres scènes).
  static final Map<String, Object?> _withoutTime = {
    'timeCalendar': null,
    for (final String side in ['start', 'end'])
      for (final String part in ['Year', 'Month', 'Day', 'Hour', 'Minute']) '$side$part': null,
    'durationCount': null,
    'durationUnit': null,
  };

  /// Un lien dans un texte : « https://note_00012 ».
  static final RegExp _link = RegExp(r'https://(\w+)');

  /// Une case de la base, telle qu'elle est écrite dans la copie : les ids
  /// des objets copiés y deviennent les nouveaux ids.
  static Object? _translate(Object? value, Map<Object, Object> newIds) {
    if (value is! String) return value; // nombre ou case vide
    final Object? newId = newIds[value]; // toute la case est un id
    if (newId != null) return newId;
    if (!value.contains('https://')) return value;
    return value.replaceAllMapped(_link, (match) {
      final Object? target = newIds[match[1]];
      return target == null ? match[0]! : 'https://$target';
    });
  }

  /// Premier nom libre : « nom (copie) », « nom (copie 2) »… parmi les objets
  /// de [table] rangés au même endroit que [row]. (Un dictionnaire ou un
  /// calendrier n'est pas dans un dossier : parmi tous.)
  static Future<String> _freeName(
      DatabaseExecutor db, String table, Map<String, Object?> row) async {
    final rows = await db.query(table);
    final Set<String> names = {
      for (final other in rows)
        if (other['parentFolder'] == row['parentFolder']) (other['name'] as String).toLowerCase(),
    };
    String name = '${row['name']} (copie)';
    for (int number = 2; names.contains(name.toLowerCase()); number++) {
      name = '${row['name']} (copie $number)';
    }
    return name;
  }
}
