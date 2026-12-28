import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/models/calendar_event.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:sqflite/sqflite.dart';

/// Service des évènements des calendriers : lire, enregistrer, supprimer.
class CalendarEventService {

  static final CalendarEventService _instance = CalendarEventService._internal();
  factory CalendarEventService() => _instance;
  CalendarEventService._internal();

  // Les sortes de lignes de la table calendarEventItems
  static const String _participant = 'participant';
  static const String _link = 'link';
  static const String _image = 'image';
  static const String _skipped = 'skipped';

  // Une fois enlevée d'une répétition : sa date, écrite « année;mois;jour »
  static String _writeDate(CalendarDate date) => '${date.year};${date.monthId};${date.day}';
  static CalendarDate _readDate(String text) {
    final List<int> parts = text.split(';').map(int.parse).toList();
    return (year: parts[0], monthId: parts[1], day: parts[2]);
  }


  //////////////////////////////////////////////////////
  //                     LECTURE                      //
  //////////////////////////////////////////////////////

  /// Tous les évènements du calendrier [calendarId].
  Future<List<CalendarEvent>> getEvents(String calendarId) async {
    final db = await DatabaseHelper().database;
    final rows = await db.query('calendarEvents',
        where: 'parentCalendar = ?', whereArgs: [calendarId]);
    // Les participants, liens et images de tous ces évènements, d'un coup
    final items = await db.rawQuery('''
      SELECT items.* FROM calendarEventItems items
      JOIN calendarEvents events ON events.id = items.parentEvent
      WHERE events.parentCalendar = ? ORDER BY items.position
    ''', [calendarId]);

    // Rangés par évènement et par sorte : « event_00001 image » → chemins
    final Map<String, List<String>> values = {};
    for (final item in items) {
      values
          .putIfAbsent('${item['parentEvent']} ${item['kind']}', () => [])
          .add(item['value'] as String);
    }
    return [
      for (final row in rows)
        CalendarEvent.fromMap(
          row,
          participants: values['${row['id']} $_participant'] ?? [],
          links: values['${row['id']} $_link'] ?? [],
          images: values['${row['id']} $_image'] ?? [],
          skipped: (values['${row['id']} $_skipped'] ?? []).map(_readDate).toList(),
        ),
    ];
  }


  //////////////////////////////////////////////////////
  //             ENREGISTREMENT, SUPPRESSION          //
  //////////////////////////////////////////////////////

  /// Enregistre [event] : nouveau si son ID est vide, sinon remplace
  /// l'ancien (tout ou rien).
  Future<void> save(CalendarEvent event) async {
    if (event.name.trim().isEmpty) throw Exception("Le nom de l'évènement est vide.");
    final db = await DatabaseHelper().database;
    final String id = event.id.isEmpty ? await _generateId() : event.id;
    await db.transaction((txn) async {
      if (event.id.isEmpty) {
        await txn.insert('calendarEvents', {'id': id, ...event.toMap()});
      } else {
        await txn.update('calendarEvents', event.toMap(), where: 'id = ?', whereArgs: [id]);
      }
      // Les listes : le plus simple, on efface puis on réécrit
      await txn.delete('calendarEventItems', where: 'parentEvent = ?', whereArgs: [id]);
      final Batch batch = txn.batch();
      for (final (kind, values) in [
        (_participant, event.participants),
        (_link, event.links),
        (_image, event.images),
        (_skipped, event.skipped.map(_writeDate).toList()),
      ]) {
        for (int i = 0; i < values.length; i++) {
          batch.insert('calendarEventItems',
              {'parentEvent': id, 'kind': kind, 'position': i, 'value': values[i]});
        }
      }
      await batch.commit(noResult: true);
    });
  }

  /// Supprime l'évènement [id]. Ses listes partent avec lui (ON DELETE
  /// CASCADE) ; ses images inutilisées, au prochain démarrage (voir
  /// StorageMaintenance).
  Future<void> delete(String id) async {
    final db = await DatabaseHelper().database;
    await db.delete('calendarEvents', where: 'id = ?', whereArgs: [id]);
  }


  //////////////////////////////////////////////////////
  //                 MOIS SUPPRIMÉ                    //
  //////////////////////////////////////////////////////

  /// Combien d'évènements commencent ou finissent dans le mois [monthId] (ou
  /// y finissent de se répéter).
  Future<int> countInMonth(String calendarId, int monthId) async {
    final db = await DatabaseHelper().database;
    final rows = await db.rawQuery('''
      SELECT COUNT(*) AS total FROM calendarEvents
      WHERE parentCalendar = ? AND (startMonth = ? OR endMonth = ? OR untilMonth = ?)
    ''', [calendarId, monthId, monthId, monthId]);
    return rows.first['total'] as int;
  }

  /// Le mois [monthId] va être supprimé : ses évènements passent au 1er
  /// jour du mois [nextId] ([yearShift] années plus tard : 1 si le mois
  /// suivant est dans l'année d'après).
  Future<void> moveOutOfMonth(
    String calendarId,
    int monthId, {
    required int nextId,
    required int yearShift,
  }) async {
    final db = await DatabaseHelper().database;
    for (final String side in ['start', 'end', 'until']) {
      await db.rawUpdate('''
        UPDATE calendarEvents
        SET ${side}Year = ${side}Year + ?, ${side}Month = ?, ${side}Day = 1
        WHERE parentCalendar = ? AND ${side}Month = ?
      ''', [yearShift, nextId, calendarId, monthId]);
    }
  }


  //////////////////////////////////////////////////////
  //                      OUTILS                      //
  //////////////////////////////////////////////////////

  /// Génère un ID unique : « event_00001 », puis le plus grand numéro + 1.
  Future<String> _generateId() async {
    const String prefix = 'event_';
    final db = await DatabaseHelper().database;
    final String? lastId = (await db.rawQuery('SELECT MAX(id) AS last FROM calendarEvents'))
        .first['last'] as String?;
    final int nextId = lastId == null ? 1 : int.parse(lastId.substring(prefix.length)) + 1;
    return prefix + nextId.toString().padLeft(5, '0');
  }
}
