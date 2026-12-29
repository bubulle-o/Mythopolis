import 'package:mythopolis/models/calendar_link.dart';
import 'package:mythopolis/services/calendar_service.dart';
import 'package:mythopolis/services/export_service.dart';
import 'package:sqflite/sqflite.dart';

/// Les lignes exportées, table par table.
typedef ExportTables = Map<String, List<Map<String, Object?>>>;


//////////////////////////////////////////////////////
//    EXPORT DES SCÈNES, FRISES ET CALENDRIERS      //
//////////////////////////////////////////////////////

/// La partie « chronologie » d'un fichier .mytho (voir ExportService).
///
/// Ce qui part, selon l'objet exporté :
/// - dossier ou scène : ses scènes, leurs frises, et les calendriers dont
///   elles ont besoin ;
/// - frise            : toutes ses scènes et ses calendriers (mais pas les
///   AUTRES frises de ces scènes) ;
/// - calendrier       : ses réglages et ses évènements, sans ses frises ;
/// - rubrique (ou sa template) : le calendrier de ses champs Date.
///
/// Une scène d'une de ces frises, rangée hors du dossier exporté, ne part
/// pas. L'ordre entre celles qui restent est gardé (voir
/// [_forgetLeftOutScenes]).
class ChronologyExport {
  final Database _db;
  final ExportTables _tables;
  final String _rootTable;
  final String _rootId;

  ChronologyExport(this._db, this._tables, this._rootTable, this._rootId);

  /// Complète les tables de l'export. À appeler quand l'objet de départ, ses
  /// dossiers, notes, fiches, rubriques (avec leurs champs) et cartes y sont
  /// déjà.
  Future<void> collect() async {
    await _collectScenes();
    await _collectTimelines();
    await _collectCalendars();
    await _nameLeftOutParticipants();
  }


  //////////////////////////////////////////////////////
  //                     SCÈNES                       //
  //////////////////////////////////////////////////////

  Future<void> _collectScenes() async {
    // (Une scène exportée seule est déjà dans les tables)
    if (_rootTable == 'folders') {
      await _add('scenes', 'parentFolder', _valuesOf('folders', 'id'));
    } else if (_rootTable == 'timelines') {
      final rows = await ExportService.whereIn(_db, 'sceneTimelines', 'timelineId', [_rootId]);
      await _add('scenes', 'id', [for (final row in rows) row['sceneId'] as String]);
    }
    final List<String> sceneIds = _valuesOf('scenes', 'id');
    await _add('sceneFields', 'sceneId', sceneIds);
    await _add('sceneParticipants', 'sceneId', sceneIds);
    // (L'ID d'un participant est un nombre, pas un texte)
    await _add('sceneParticipantLinks', 'participantId',
        [for (final row in _rows('sceneParticipants')) row['id'] as int]);

    // Note liée qui ne part pas : la scène emporte une copie de son texte et
    // de sa bannière (comme quand on supprime la note)
    final Set<String> exportedNotes = _valuesOf('notes', 'id').toSet();
    for (final scene in _rows('scenes')) {
      final Object? noteId = scene['noteId'];
      if (noteId == null || exportedNotes.contains(noteId)) continue;
      final notes = await _db.query('notes', where: 'id = ?', whereArgs: [noteId]);
      scene['noteId'] = null;
      if (notes.isEmpty) continue;
      for (final String column in ['content', 'bannerPath', 'bannerOriginalPath']) {
        scene[column] = notes.first[column];
      }
    }
  }


  //////////////////////////////////////////////////////
  //                     FRISES                       //
  //////////////////////////////////////////////////////

  Future<void> _collectTimelines() async {
    await _add('sceneTimelines', 'sceneId', _valuesOf('scenes', 'id'));
    if (_rootTable == 'timelines') {
      // Frise exportée seule : ses scènes n'emportent pas leurs autres frises
      _rows('sceneTimelines').removeWhere((row) => row['timelineId'] != _rootId);
    } else {
      await _add('timelines', 'id', _valuesOf('sceneTimelines', 'timelineId'));
    }
    await _add('scenePositions', 'timelineId', _valuesOf('timelines', 'id'));
    _forgetLeftOutScenes();
  }

  /// Retire les positions des scènes qui ne partent pas. Mais si l'une
  /// d'elles était entre deux autres (A, elle, C), alors A reste avant C.
  /// (La même règle que SceneTimeService.forgetPositions, sans toucher à la
  /// base.)
  void _forgetLeftOutScenes() {
    final List<Map<String, Object?>> positions = _rows('scenePositions');
    final Set<String> exported = _valuesOf('scenes', 'id').toSet();
    final Set<Object?> leftOut = {
      for (final row in positions) ...[row['sceneId'], row['otherId']],
    }..removeWhere(exported.contains);

    for (final Object? scene in leftOut) {
      final before =
          positions.where((p) => p['otherId'] == scene && p['kind'] == 'before').toList();
      final after =
          positions.where((p) => p['sceneId'] == scene && p['kind'] == 'before').toList();
      positions.removeWhere((p) => p['sceneId'] == scene || p['otherId'] == scene);
      for (final a in before) {
        for (final c in after.where((c) => c['timelineId'] == a['timelineId'])) {
          final bool alreadyThere = positions.any((p) =>
              p['timelineId'] == a['timelineId'] &&
              p['sceneId'] == a['sceneId'] &&
              p['otherId'] == c['otherId']);
          if (!alreadyThere) positions.add({...a, 'otherId': c['otherId']});
        }
      }
    }
  }


  //////////////////////////////////////////////////////
  //                   CALENDRIERS                    //
  //////////////////////////////////////////////////////

  Future<void> _collectCalendars() async {
    // Les calendriers utilisés : celui des frises, des dates (scènes et
    // rubriques), et de la naissance des participants
    final births = await ExportService.whereIn(
        _db, 'calendarEvents', 'id', _valuesOf('sceneParticipants', 'birthId'));
    final Set<String> needed = {
      ..._valuesOf('calendars', 'id'), // le calendrier exporté seul
      ..._valuesOf('timelines', 'parentCalendar'),
      ..._valuesOf('scenes', 'timeCalendar'),
      ..._valuesOf('sceneFields', 'calendarId'),
      ..._valuesOf('sceneParticipants', 'birthCalendar'),
      ..._valuesOf('rubricFields', 'calendarId'),
      for (final birth in births) birth['parentCalendar'] as String,
    };
    final List<CalendarLink> links = await _linksBetween(needed);
    _rows('calendarLinks').addAll(links.map((link) => link.toMap()));

    final Set<String> all = {
      ...needed,
      for (final CalendarLink link in links) ...[link.calendarA, link.calendarB],
    };
    if (_rootTable != 'calendars') await _add('calendars', 'id', all);
    for (final String table in CalendarService.lineTables.keys) {
      await _add(table, 'parentCalendar', all);
    }
    await _add('calendarEvents', 'parentCalendar', all);
    await _add('calendarEventItems', 'parentEvent', _valuesOf('calendarEvents', 'id'));
  }

  /// Les associations qui relient entre eux les calendriers [needed], même
  /// en passant par d'autres : pour A et C, « A – B » et « B – C ».
  Future<List<CalendarLink>> _linksBetween(Set<String> needed) async {
    final List<CalendarLink> links =
        (await _db.query('calendarLinks')).map(CalendarLink.fromMap).toList();

    /// Un bout inutile : pas demandé, et relié à rien d'autre.
    bool isUselessEnd(String id) =>
        !needed.contains(id) && links.where((link) => link.otherThan(id) != null).length == 1;

    // On enlève les bouts inutiles un par un : il reste juste les chemins
    while (true) {
      final int useless = links.indexWhere(
          (link) => isUselessEnd(link.calendarA) || isUselessEnd(link.calendarB));
      if (useless < 0) return links;
      links.removeAt(useless);
    }
  }

  /// Un participant d'un évènement est un objet de l'appli (une fiche…). S'il
  /// ne part pas, on garde au moins son nom, simplement écrit.
  Future<void> _nameLeftOutParticipants() async {
    final Set<String> exported = {
      for (final String table in ['folders', 'notes', 'sheets', 'rubrics', 'maps', 'scenes'])
        ..._valuesOf(table, 'id'),
    };
    for (final item in _rows('calendarEventItems')) {
      if (item['kind'] != 'participant' || exported.contains(item['value'])) continue;
      final String id = item['value'] as String;
      final rows = await _db.query(ExportService.tableOf(id),
          columns: ['name'], where: 'id = ?', whereArgs: [id]);
      if (rows.isEmpty) continue; // objet supprimé : l'import le retirera
      item['kind'] = 'participantText';
      item['value'] = rows.first['name'];
    }
  }


  //////////////////////////////////////////////////////
  //                      OUTILS                      //
  //////////////////////////////////////////////////////

  /// Les lignes de [table] dans l'export (liste vide si aucune).
  List<Map<String, Object?>> _rows(String table) => _tables.putIfAbsent(table, () => []);

  /// Les textes de la colonne [column] de [table], sans doublon ni vide.
  List<String> _valuesOf(String table, String column) =>
      {for (final row in _rows(table)) row[column]}.whereType<String>().toList();

  /// Ajoute à l'export les lignes de [table] dont [column] vaut l'un des
  /// [values].
  Future<void> _add(String table, String column, Iterable<Object> values) async =>
      _rows(table).addAll(await ExportService.whereIn(_db, table, column, values.toList()));
}
