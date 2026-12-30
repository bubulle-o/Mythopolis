import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mythopolis/services/app_storage.dart';
import 'package:mythopolis/services/data_move.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'test_tools.dart';

/// Les données passent de l'ancien dossier (« com.example ») au nouveau.
void main() {
  final Directory newDir = useTestFolder();
  final Directory oldDir =
      Directory('${newDir.parent.parent.path}\\com.example\\mythopolis');
  final File newBase = File('${newDir.path}\\database.db');

  /// Une petite base, avec un chemin d'image seul et un autre dans un texte.
  Future<void> createBase(String path) async {
    final Database db = await openDatabase(path, version: 7, singleInstance: false,
        onCreate: (db, _) => db.execute('CREATE TABLE notes (banner TEXT, content TEXT, size INT)'));
    await db.insert('notes', {
      'banner': '${oldDir.path}\\banners\\a.png',
      'content': jsonEncode([
        {'insert': {'image': '${oldDir.path}\\note_images\\b.png'}},
        {'insert': 'com.example reste écrit dans mes textes\n'},
      ]),
      'size': 12,
    });
    await db.close();
  }

  test('rien à copier : rien ne se passe', () async {
    await DataMove.run();
    expect(newDir.listSync(), isEmpty);
  });

  test('tout est copié, et les images pointent vers le nouveau dossier', () async {
    Directory('${oldDir.path}\\backups').createSync(recursive: true);
    Directory('${oldDir.path}\\banners').createSync();
    File('${oldDir.path}\\banners\\a.png').writeAsStringSync('image');
    File('${oldDir.path}\\shared_preferences.json').writeAsStringSync('{}');
    File('${oldDir.path}\\database_abimee_20261201_100000.db').writeAsStringSync('illisible');
    await createBase('${oldDir.path}\\database.db');
    await createBase('${oldDir.path}\\backups\\database_20261230_100000.db');
    final List<int> before = File('${oldDir.path}\\database.db').readAsBytesSync();

    await DataMove.run();

    expect(File('${newDir.path}\\banners\\a.png').readAsStringSync(), 'image');
    expect(File('${newDir.path}\\shared_preferences.json').existsSync(), isTrue);
    expect(File('${newDir.path}\\database_abimee_20261201_100000.db').existsSync(), isTrue);
    expect(File('${newDir.path}\\database_provisoire.db').existsSync(), isFalse);

    for (final String name in ['database.db', 'backups\\database_20261230_100000.db']) {
      final Database db =
          await openReadOnlyDatabase('${newDir.path}\\$name', singleInstance: false);
      final row = (await db.query('notes')).single;
      final int version = await db.getVersion();
      await db.close();
      expect(row['banner'], '${newDir.path}\\banners\\a.png');
      final List content = jsonDecode(row['content'] as String);
      expect(content[0]['insert']['image'], '${newDir.path}\\note_images\\b.png');
      expect(content[1]['insert'], startsWith('com.example')); // le texte ne change pas
      expect(row['size'], 12);
      expect(version, 7); // sinon la base serait prise pour une plus ancienne
    }

    // L'ancien dossier n'a pas bougé
    expect(File('${oldDir.path}\\database.db').readAsBytesSync(), before);
  });

  test('déjà copié : les nouvelles données ne sont pas écrasées', () async {
    newBase.writeAsStringSync('mes nouvelles données');
    await DataMove.run();
    expect(newBase.readAsStringSync(), 'mes nouvelles données');
  });

  test("copie impossible : l'appli garde l'ancien dossier", () async {
    newBase.deleteSync();
    Directory('${newDir.path}\\banners').deleteSync(recursive: true);
    // Un fichier à la place du dossier « banners » : la copie échoue
    File('${newDir.path}\\banners').writeAsStringSync('');
    await DataMove.run();
    expect(newBase.existsSync(), isFalse); // elle sera donc recommencée
    expect((await AppStorage.root()).path, oldDir.path);
  });
}
