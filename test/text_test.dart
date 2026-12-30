import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/quill_delta.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mythopolis/providers/text_zone_provider.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/text_search_service.dart';
import 'package:mythopolis/utils/error_message.dart';
import 'package:mythopolis/utils/placeholder.dart';
import 'package:mythopolis/utils/quill_clipboard.dart';
import 'package:mythopolis/utils/sorting.dart';

import 'test_tools.dart';

/// Les textes : recherche, collage, enregistrement, messages d'erreur.
void main() {
  useTestFolder();

  test("la recherche montre un extrait autour du mot trouvé", () {
    const String long = 'Il était une fois dans un royaume très lointain, le Dragon '
        "s'envola vers les montagnes enneigées du nord, où personne ne vivait plus depuis longtemps.";
    final texts = [(objectId: 'a', text: long, key: long.toLowerCase())];
    final extract = TextSearchService.find(texts, 'dragon')['a']!;
    expect(extract.found, 'Dragon');
    expect(extract.before, startsWith('…'));
    expect(extract.after, endsWith('…'));
    expect(TextSearchService.find(texts, 'd'), isEmpty); // une lettre : trop court
  });

  test('la recherche lit les notes, les scènes et les fiches', () async {
    final db = await DatabaseHelper().database;
    await db.execute('PRAGMA foreign_keys = OFF'); // (objets sans leur dossier)
    await addRow(db, 'notes', {'id': 'n1', 'content': textToDeltaJson('Un dragon\n\n rouge')});
    await addRow(db, 'scenes', {'id': 's1', 'summary': textToDeltaJson('dragon en résumé')});
    await addRow(db, 'pages', {'id': 'p1', 'parentSheet': 'f1'});
    // Un texte d'exemple jamais modifié n'est pas un résultat
    await addRow(db, 'textZones', {
      'id': 'z1', 'parentPage': 'p1', 'isLocked': 0,
      'content': textToDeltaJson('exemple dragon'),
      'placeholder': textToDeltaJson('exemple dragon'),
    });

    Future<Set<String>> search() async =>
        TextSearchService.find(await TextSearchService().loadTexts(), 'DRAGON').keys.toSet();
    expect(await search(), {'n1', 's1'});

    await db.update('textZones', {'content': textToDeltaJson('mon dragon')});
    expect(await search(), {'n1', 's1', 'f1'});
  });

  test("un texte de fiche n'est pas perdu si l'enregistrement échoue", () async {
    final db = await DatabaseHelper().database;
    final TextZoneProvider provider = TextZoneProvider();
    await provider.loadTextZonesFromPage('p1');
    final String typed = textToDeltaJson('mon texte');

    // La base refuse d'écrire
    await db.execute('CREATE TRIGGER panne BEFORE UPDATE ON textZones '
        "BEGIN SELECT RAISE(ABORT, 'panne'); END");
    await expectLater(provider.saveContent(id: 'z1', content: typed), throwsA(anything));
    expect(await provider.saveUnsaved(), isFalse);

    // Elle remarche : le texte gardé est enregistré
    await db.execute('DROP TRIGGER panne');
    expect(await provider.saveUnsaved(), isTrue);
    expect((await db.query('textZones')).single['content'], typed);
  });

  test('coller du texte retire les images et garde le style', () {
    final controller = TextOnlyQuillController(
      document: Document()..insert(0, 'abc'),
      selection: const TextSelection.collapsed(offset: 3),
    );
    final Delta pasted = Delta()
      ..insert('gras', {'bold': true})
      ..insert({'image': 'C:/x.png'})
      ..insert(' fin');
    controller.replaceText(3, 0, pasted, const TextSelection.collapsed(offset: 3));
    expect(controller.document.toPlainText(), 'abcgras fin\n');
    expect(controller.document.toDelta().toList()[1].attributes, {'bold': true});
  });

  test('les noms sont triés de A à Z, avec les nombres dans le bon ordre', () {
    const List<String> sorted = [
      '1. Commence ici', '2. Les boutons', '3 bis. Modifier', '3. La carte', '10. Retrouver',
      'Chapitre 2', 'chapitre 10', 'Chapitre 10 bis', 'Écurie', 'elfe', 'Elfes', 'Zoé',
    ];
    expect([...sorted.reversed]..sort(compareText), sorted);
    expect(compareText('Éa', 'ea'), 0); // ni accents, ni majuscules

    // Les lignes de la base : pareil, puis d'après leur id
    final rows = sortRows([
      {'id': 'c', 'name': 'Note 10'}, {'id': 'b', 'name': 'Note 2'}, {'id': 'a', 'name': 'note 2'},
    ]);
    expect([for (final row in rows) row['id']], ['a', 'b', 'c']);
  });

  test("les messages d'erreur sont lisibles", () {
    expect(errorMessage(Exception('Le nom est vide.')), 'Le nom est vide.');
    expect(errorMessage(const FileSystemException('x')), startsWith('Un fichier'));
    expect(errorMessage(StateError('x')), startsWith('Quelque chose'));
  });
}
