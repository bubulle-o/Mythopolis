import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mythopolis/services/database_backup.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/file_store.dart';
import 'package:mythopolis/services/storage_maintenance.dart';

import 'test_tools.dart';

/// Les sauvegardes de la base, et le ménage des images.
void main() {
  final Directory dir = useTestFolder();

  test('une copie par jour, sur 4 jours, et on peut les supprimer', () async {
    final Directory backups = Directory('${dir.path}\\backups')..createSync();
    final db = await DatabaseHelper().database;
    for (final String day in ['20', '21', '22', '23', '24', '25']) {
      await db.execute('VACUUM INTO ?', ['${backups.path}\\database_202612${day}_100000.db']);
    }

    await DatabaseBackup.makeBackup();
    final saved = await DatabaseBackup.listSaved();
    expect(saved.length, 4);
    expect(saved.map((copy) => copy.date.day).skip(1), [25, 24, 23]);

    await DatabaseBackup.delete(saved.last);
    expect((await DatabaseBackup.listSaved()).length, 3);
  });

  test('restaurer une copie ramène les données', () async {
    final db = await DatabaseHelper().database;
    await addRow(db, 'folders', {'id': 'folder_00001', 'name': 'Royaume', 'parentFolder': null});
    await DatabaseBackup.makeBackup();
    await db.delete('folders');

    final copy = (await DatabaseBackup.listSaved()).first;
    expect(await DatabaseBackup.restore(copy.file), isTrue);
    final folders = await (await DatabaseHelper().database).query('folders');
    expect(folders.single['name'], 'Royaume');

    // La base remplacée est mise de côté, pas perdue
    final aside = (await DatabaseBackup.listSaved())
        .where((saved) => saved.kind == SavedKind.beforeRestore);
    expect(aside.length, 1);
    await DatabaseBackup.delete(aside.single); // (elle bloquerait le ménage du test suivant)
  });

  test("une image est gardée tant qu'une copie en a besoin", () async {
    /// Une image rangée par l'appli, vieille d'un jour (le ménage ne touche
    /// pas à celles du jour).
    Future<File> addImage(int content) async {
      final File file = File(await FileStore.save(
          Uint8List.fromList([content]), FileStore.photosFolder, 'png'));
      file.setLastModifiedSync(DateTime.now().subtract(const Duration(days: 1)));
      return file;
    }

    final db = await DatabaseHelper().database;
    final File inCopy = await addImage(1);
    final File unused = await addImage(2);
    await addRow(db, 'maps',
        {'id': 'map_00001', 'parentFolder': 'folder_00001', 'imagePath': inCopy.path});
    await DatabaseBackup.makeBackup();
    await db.delete('maps');

    await StorageMaintenance.run();
    expect(inCopy.existsSync(), isTrue);
    expect(unused.existsSync(), isFalse);

    // La copie du jour est refaite sans l'image : elle peut partir
    await DatabaseBackup.makeBackup();
    await StorageMaintenance.run();
    expect(inCopy.existsSync(), isFalse);
  });
}
