import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/models/scene_field.dart';
import 'package:mythopolis/services/calendar_service.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/rubric_date_service.dart';
import 'package:mythopolis/utils/calendar_math.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/sorting.dart';
import 'package:sqflite/sqflite.dart';

/// Une autre scène dont on peut reprendre les lignes.
typedef ReusableFields = ({String sceneId, String sceneName, List<SceneField> fields});

/// Service des lignes personnalisées de l'encadré des scènes : lire,
/// ajouter, remplir, déplacer, reprendre d'une autre scène.
class SceneFieldService {

  static final SceneFieldService _instance = SceneFieldService._internal();
  factory SceneFieldService() => _instance;
  SceneFieldService._internal();


  //////////////////////////////////////////////////////
  //                     LECTURE                      //
  //////////////////////////////////////////////////////

  /// Les lignes de la scène [sceneId], de haut en bas.
  Future<List<SceneField>> getFields(String sceneId) async {
    final db = await DatabaseHelper().database;
    final rows = await db.query('sceneFields',
        where: 'sceneId = ?', whereArgs: [sceneId], orderBy: 'slot, position, id');
    return [
      for (final row in rows) SceneField.fromMap(row, dateLabel: await _dateLabel(row)),
    ];
  }

  /// La date d'une ligne Date en toutes lettres (null : pas de date).
  Future<String?> _dateLabel(Map<String, Object?> row) async {
    final String? calendarId = row['calendarId'] as String?;
    if (row['type'] != RubricFieldType.date.name || calendarId == null) return null;
    final CalendarDate? date = RubricDateService.decode(row['value'] as String?);
    if (date == null) return null;
    final CalendarMath calendarMath =
        CalendarMath(await CalendarService().loadSettings(calendarId));
    return calendarMath.dateLabel(calendarMath.dayNumberOfDate(date));
  }

  /// Les autres scènes des mêmes frises que [sceneId] qui ont des lignes
  /// qu'elle n'a pas (même nom), de A à Z.
  Future<List<ReusableFields>> getReusable(String sceneId) async {
    final db = await DatabaseHelper().database;
    final scenes = sortRows(await db.rawQuery('''
      SELECT id, name FROM scenes
      WHERE id != ? AND id IN (
        SELECT sceneId FROM sceneTimelines WHERE timelineId IN (
          SELECT timelineId FROM sceneTimelines WHERE sceneId = ?))
    ''', [sceneId, sceneId]));
    final Set<String> names = {
      for (final field in await getFields(sceneId)) field.name.toLowerCase(),
    };
    final List<ReusableFields> result = [];
    for (final scene in scenes) {
      final String id = scene['id'] as String;
      final List<SceneField> fields = [
        for (final field in await getFields(id))
          if (!names.contains(field.name.toLowerCase())) field,
      ];
      if (fields.isEmpty) continue;
      result.add((sceneId: id, sceneName: scene['name'] as String, fields: fields));
    }
    return result;
  }


  //////////////////////////////////////////////////////
  //              AJOUT, MODIFICATION                 //
  //////////////////////////////////////////////////////

  /// Ajoute des lignes à la scène [sceneId], à leur place ([SceneField.slot]),
  /// sous celles qui y sont déjà. [withValues] : remplies (scène dupliquée) ;
  /// sinon vides.
  Future<void> addAll(String sceneId, List<SceneField> fields, {bool withValues = false}) async {
    final db = await DatabaseHelper().database;
    await db.transaction((txn) async {
      final last = await txn.rawQuery(
          'SELECT COALESCE(MAX(position), -1) AS last FROM sceneFields WHERE sceneId = ?',
          [sceneId]);
      int position = last.first['last'] as int;
      for (final SceneField field in fields) {
        _check(field);
        await txn.insert('sceneFields', {
          'sceneId': sceneId,
          ...field.settingsToMap(),
          'value': withValues ? field.value : null,
          'slot': field.slot,
          'position': ++position,
        });
      }
    });
  }

  /// Enregistre le nom et les réglages de [field]. Sa valeur est gardée,
  /// sauf une date dont le calendrier a changé.
  Future<void> update(SceneField field) async {
    _check(field);
    final db = await DatabaseHelper().database;
    await db.transaction((txn) async {
      final old = (await txn.query('sceneFields', where: 'id = ?', whereArgs: [field.id])).first;
      final bool isLost = field.calendarId != old['calendarId'];
      await txn.update('sceneFields', {...field.settingsToMap(), if (isLost) 'value': null},
          where: 'id = ?', whereArgs: [field.id]);
    });
  }

  void _check(SceneField field) {
    if (field.name.trim().isEmpty) throw Exception('Le nom de la ligne est vide.');
  }

  /// Remplit la ligne [id] (null = la vide). Date : [calendarId] est le
  /// calendrier où elle est écrite.
  Future<void> setValue(int id, String? value, {String? calendarId}) async {
    final db = await DatabaseHelper().database;
    await db.update('sceneFields', {'value': value, 'calendarId': ?calendarId},
        where: 'id = ?', whereArgs: [id]);
  }

  /// Enlève la ligne [id]. Sa photo, si plus rien ne l'utilise, est
  /// supprimée au prochain démarrage (voir StorageMaintenance).
  Future<void> delete(int id) async {
    final db = await DatabaseHelper().database;
    await db.delete('sceneFields', where: 'id = ?', whereArgs: [id]);
  }

  /// Enregistre l'ordre de l'encadré, de haut en bas : [order] a une case
  /// par ligne, null pour une ligne de base.
  Future<void> saveOrder(List<SceneField?> order) async {
    final db = await DatabaseHelper().database;
    await db.transaction((txn) async {
      int slot = 0;
      for (int i = 0; i < order.length; i++) {
        final SceneField? field = order[i];
        if (field == null) {
          slot++;
        } else {
          await txn.update('sceneFields', {'slot': slot, 'position': i},
              where: 'id = ?', whereArgs: [field.id]);
        }
      }
    });
  }


  //////////////////////////////////////////////////////
  //        CALENDRIER OU MOIS QU'ON SUPPRIME         //
  //////////////////////////////////////////////////////

  /// Les lignes Date remplies dans le calendrier [calendarId] ([monthId] :
  /// seulement celles de ce mois).
  Future<List<({int id, CalendarDate date})>> _datesOf(
      DatabaseExecutor db, String calendarId, int? monthId) async {
    final rows = await db.query('sceneFields',
        where: 'type = ? AND calendarId = ?',
        whereArgs: [RubricFieldType.date.name, calendarId]);
    return [
      for (final row in rows)
        if (RubricDateService.decode(row['value'] as String?) case final CalendarDate date)
          if (monthId == null || date.monthId == monthId) (id: row['id'] as int, date: date),
    ];
  }

  /// Combien de ces lignes ?
  Future<int> countDates(String calendarId, {int? monthId}) async =>
      (await _datesOf(await DatabaseHelper().database, calendarId, monthId)).length;

  /// Le mois [monthId] va être supprimé : ses dates passent au 1er jour du
  /// mois [nextId], comme celles des rubriques.
  Future<void> moveOutOfMonth(
    String calendarId,
    int monthId, {
    required int nextId,
    required int yearShift,
  }) async {
    final db = await DatabaseHelper().database;
    await db.transaction((txn) async {
      for (final (:id, :date) in await _datesOf(txn, calendarId, monthId)) {
        final String moved = RubricDateService.encode(
            (year: date.year + yearShift, monthId: nextId, day: 1));
        await txn.update('sceneFields', {'value': moved}, where: 'id = ?', whereArgs: [id]);
      }
    });
  }

  /// Vide les dates du calendrier [calendarId], qui va être supprimé
  /// (dans la même transaction). Les lignes restent.
  Future<void> clearDates(Transaction txn, String calendarId) => txn.update(
      'sceneFields', {'value': null, 'calendarId': null},
      where: 'calendarId = ?', whereArgs: [calendarId]);
}
