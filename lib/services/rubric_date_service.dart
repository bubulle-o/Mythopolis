import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:sqflite/sqflite.dart';

/// Service des champs « Date » des rubriques.
///
/// La valeur d'un champ Date (table rubricValues) est écrite
/// « année;mois;jour », par exemple « 312;2;14 » : le mois est son
/// identifiant (CalendarMonth.id), pas sa place dans l'année. Le
/// calendrier, lui, est choisi dans la template (RubricField.calendarId).
class RubricDateService {

  static final RubricDateService _instance = RubricDateService._internal();
  factory RubricDateService() => _instance;
  RubricDateService._internal();


  //////////////////////////////////////////////////////
  //               DATE ↔ TEXTE EN BASE               //
  //////////////////////////////////////////////////////

  /// Date → texte à enregistrer.
  static String encode(CalendarDate date) => '${date.year};${date.monthId};${date.day}';

  /// Texte enregistré → date (null si vide, ou si ce n'est pas une date).
  static CalendarDate? decode(String? value) {
    final List<int?> parts = (value ?? '').split(';').map(int.tryParse).toList();
    if (parts.length != 3 || parts.contains(null)) return null;
    return (year: parts[0]!, monthId: parts[1]!, day: parts[2]!);
  }


  //////////////////////////////////////////////////////
  //        CALENDRIER OU MOIS QU'ON SUPPRIME         //
  //////////////////////////////////////////////////////

  /// Les dates écrites dans le calendrier [calendarId], dans toutes les
  /// rubriques : la ligne de rubricValues, et sa date.
  Future<List<({Map<String, Object?> row, CalendarDate date})>> _datesOf(
      DatabaseExecutor db, String calendarId) async {
    final rows = await db.rawQuery('''
      SELECT v.* FROM rubricValues v
      JOIN rubricFields f ON f.id = v.fieldId
      WHERE f.type = 'date' AND f.calendarId = ?
    ''', [calendarId]);
    return [
      for (final row in rows)
        if (decode(row['value'] as String?) case final CalendarDate date) (row: row, date: date),
    ];
  }

  /// Combien de dates de rubriques utilisent le calendrier [calendarId] ?
  /// Avec [monthId] : seulement celles de ce mois.
  Future<int> countDates(String calendarId, {int? monthId}) async {
    final db = await DatabaseHelper().database;
    final dates = await _datesOf(db, calendarId);
    return dates.where((d) => monthId == null || d.date.monthId == monthId).length;
  }

  /// Le mois [monthId] va être supprimé : ses dates passent au 1er jour du
  /// mois [nextId], [yearShift] années plus tard (comme les évènements :
  /// voir CalendarEventService.moveOutOfMonth).
  Future<void> moveOutOfMonth(
    String calendarId,
    int monthId, {
    required int nextId,
    required int yearShift,
  }) async {
    final db = await DatabaseHelper().database;
    await db.transaction((txn) async {
      for (final (:row, :date) in await _datesOf(txn, calendarId)) {
        if (date.monthId != monthId) continue;
        await txn.update(
          'rubricValues',
          {'value': encode((year: date.year + yearShift, monthId: nextId, day: 1))},
          where: 'rubricId = ? AND fieldId = ? AND rowId = ?',
          whereArgs: [row['rubricId'], row['fieldId'], row['rowId']],
        );
      }
    });
  }

  /// Vide toutes les dates du calendrier [calendarId], qui va être
  /// supprimé. [txn] : la transaction de sa suppression (tout ou rien).
  Future<void> clearDates(Transaction txn, String calendarId) => txn.rawDelete('''
        DELETE FROM rubricValues WHERE fieldId IN
          (SELECT id FROM rubricFields WHERE type = 'date' AND calendarId = ?)
      ''', [calendarId]);
}
