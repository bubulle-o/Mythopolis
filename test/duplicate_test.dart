import 'package:flutter_test/flutter_test.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/duplicate_service.dart';
import 'package:mythopolis/services/folder_service.dart';

import 'test_tools.dart';

/// « Dupliquer » et supprimer.
void main() {
  useTestFolder();

  /// Un texte avec un lien vers la note B (dans le dossier copié) et un
  /// autre vers la note C (ailleurs).
  const String links = '[{"insert":"a","attributes":{"link":"https://note_00002"}},'
      '{"insert":"b","attributes":{"link":"https://note_00003"}},{"insert":"\\n"}]';

  test('dossier : tout est copié, et les liens suivent', () async {
    final db = await DatabaseHelper().database;
    await addRow(db, 'folders', {'id': 'folder_00001', 'name': 'Monde', 'parentFolder': null});
    await addRow(db, 'folders',
        {'id': 'folder_00002', 'name': 'Sous-dossier', 'parentFolder': 'folder_00001'});
    await addRow(db, 'folders', {'id': 'folder_00003', 'name': 'Autre', 'parentFolder': null});
    await addRow(db, 'notes',
        {'id': 'note_00001', 'name': 'A', 'parentFolder': 'folder_00001', 'content': links});
    await addRow(db, 'notes', {'id': 'note_00002', 'name': 'B', 'parentFolder': 'folder_00002'});
    await addRow(db, 'notes', {'id': 'note_00003', 'name': 'C', 'parentFolder': 'folder_00003'});
    await addRow(db, 'maps', {'id': 'map_00001', 'parentFolder': 'folder_00001'});
    await addRow(db, 'pins', {'id': 'pin_00001', 'parentMap': 'map_00001', 'content': links});

    await DuplicateService().duplicateFolder('folder_00001');

    final copy = (await db.query('folders', where: "name = 'Monde (copie)'")).single;
    final noteA =
        (await db.query('notes', where: 'parentFolder = ?', whereArgs: [copy['id']])).single;
    final noteB = (await db.query('notes', where: "name = 'B' AND id != 'note_00002'")).single;
    // Lien vers B : vers la copie de B. Lien vers C : inchangé
    final String newLinks = links.replaceAll('note_00002', noteB['id'] as String);
    expect(noteA['content'], newLinks);
    expect((await db.query('pins', where: "id != 'pin_00001'")).single['content'], newLinks);
    expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);

    // Supprimer la copie ne touche pas à l'original
    await FolderService().deleteFolder(copy['id'] as String);
    expect((await db.query('notes')).map((note) => note['id']).toSet(),
        {'note_00001', 'note_00002', 'note_00003'});
    expect((await db.query('pins')).single['id'], 'pin_00001');
  });

  test('dictionnaire : un mot copié cite la copie', () async {
    final db = await DatabaseHelper().database;
    await addRow(db, 'dictionaries', {'id': 'dictionary_00001', 'name': 'Elfique'});
    await addRow(db, 'dictionaryWords', {
      'id': 'word_00001',
      'parentDictionary': 'dictionary_00001',
      'name': 'elfe',
      'definition': '[{"insert":"x","attributes":{"link":"https://word_00001"}}]',
    });
    await DuplicateService().duplicateDictionary('dictionary_00001');
    final word = (await db.query('dictionaryWords', where: "id != 'word_00001'")).single;
    expect(word['definition'], contains('https://${word['id']}'));
  });

  test('calendrier : avec ou sans ses évènements', () async {
    final db = await DatabaseHelper().database;
    await addRow(db, 'calendars', {'id': 'calendar_00001', 'name': 'Empire'});
    await addRow(db, 'calendarMonths',
        {'parentCalendar': 'calendar_00001', 'position': 0, 'name': 'Givre'});
    await addRow(db, 'calendarEvents',
        {'id': 'event_00001', 'parentCalendar': 'calendar_00001', 'repeatUnit': 'year'});

    await DuplicateService().duplicateCalendar('calendar_00001', withEvents: false);
    expect((await db.query('calendarMonths')).length, 2);
    expect((await db.query('calendarEvents')).length, 1);

    await DuplicateService().duplicateCalendar('calendar_00001', withEvents: true);
    expect((await db.query('calendarEvents')).length, 2);
    expect((await db.query('calendars')).map((calendar) => calendar['name']).toSet(),
        {'Empire', 'Empire (copie)', 'Empire (copie 2)'});
  });
}
