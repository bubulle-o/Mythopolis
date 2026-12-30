import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:mythopolis/models/crop_area.dart';
import 'package:mythopolis/models/icon_style.dart';
import 'package:mythopolis/models/rubric.dart';
import 'package:mythopolis/models/rubric_row.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/favorite_service.dart';
import 'package:mythopolis/services/file_store.dart';
import 'package:mythopolis/services/last_modified.dart';
import 'package:mythopolis/services/link_cleaner.dart';
import 'package:mythopolis/services/name_check.dart';
import 'package:mythopolis/services/tag_service.dart';
import 'package:mythopolis/utils/default_icon_colors.dart';
import 'package:mythopolis/utils/icon_catalog.dart';
import 'package:mythopolis/utils/image_processing.dart';
import 'package:mythopolis/utils/sorting.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';
import 'package:sqflite/sqflite.dart';

/// Service responsable des rubriques (tables rubrics et rubricValues).
///
/// Une rubrique ne copie PAS sa template : elle n'enregistre que ce qui a
/// été écrit dans chaque champ (une ligne de rubricValues par champ
/// rempli). Un champ vide n'a pas de ligne.
/// Valeur d'un champ texte = texte Quill (Delta JSON) ; d'un nombre = le
/// nombre tel que tapé (ex. « +1.75 ») ; d'une photo = le chemin du
/// fichier (stockage partagé : une rubrique dupliquée pointe vers le même
/// fichier, voir FileStore).
class RubricService {

  static final RubricService _instance = RubricService._internal();
  factory RubricService() => _instance;
  RubricService._internal();

  static const String _prefix = 'rubric_';
  static const String _rowPrefix = 'rubricRow_';


  //////////////////////////////////////////////////////
  //                     CRÉATION                     //
  //////////////////////////////////////////////////////

  /// Crée une rubrique vide [name] dans le dossier [parentFolder], avec la
  /// template de rubrique [templateId]. Retourne son ID.
  /// Si la template a une icône globale (ex. la potion), la rubrique la
  /// reçoit dans son sceau ; sinon, sceau par défaut.
  /// Lève une exception si le nom est vide ou déjà pris dans ce dossier.
  Future<String> createRubric(String name, String parentFolder, String templateId) async {
    name = await checkFreeName(table: 'rubrics', name: name, parentFolder: parentFolder);
    final db = await DatabaseHelper().database;
    // L'icône de la template (même nom de design pour les rubriques)
    final templateRows = await db.query('rubricTemplates',
        columns: ['iconDesign'], where: 'id = ?', whereArgs: [templateId]);
    final String? templateDesign = templateRows.firstOrNull?['iconDesign'] as String?;
    final String design = templateDesign != null && IconCatalog.globalIcon(templateDesign) != null
        ? templateDesign
        : Rubric.defaultIconDesign;
    final Rubric rubric = Rubric(
      id: await _generateId(),
      name: name,
      parentFolder: parentFolder,
      templateId: templateId,
      lastModified: LastModified.now(),
      iconDesign: design,
      // Couleurs par défaut du thème actif (rouleau, ruban, sceau),
      // enregistrées pour de bon
      iconColors: newIconColors(ObjectKind.rubric, design),
    );
    // Transaction : la rubrique et ses premières lignes de tableau, ou rien
    await db.transaction((txn) async {
      await txn.insert('rubrics', rubric.toMap());
      // Une ligne vide dans chaque tableau de sa template
      final grids = await txn.rawQuery('''
        SELECT g.id FROM rubricGrids g
        JOIN rubricCategories c ON c.id = g.parentCategory
        WHERE c.parentTemplate = ?
      ''', [templateId]);
      int next = await nextRowNumber(txn);
      for (final grid in grids) {
        await txn.insert('rubricRows',
            RubricRow(id: rowIdOf(next++), rubricId: rubric.id, gridId: grid['id'] as String, zOrder: 0).toMap());
      }
    });
    return rubric.id;
  }

  /// Le numéro de la prochaine ligne de tableau (après le plus grand id).
  /// [db] : la base, ou la transaction en cours.
  static Future<int> nextRowNumber(DatabaseExecutor db) async {
    final String? lastId =
        (await db.rawQuery('SELECT MAX(id) AS m FROM rubricRows $notTutorial')).first['m'] as String?;
    return lastId == null ? 1 : int.parse(lastId.substring(_rowPrefix.length)) + 1;
  }

  /// L'id de la ligne de tableau n° [number] (ex. « rubricRow_00012 »).
  static String rowIdOf(int number) => _rowPrefix + number.toString().padLeft(5, '0');

  /// Génère un ID unique incrémental au format « rubric_00001 ».
  Future<String> _generateId() async {
    final db = await DatabaseHelper().database;
    final String? lastId =
        (await db.rawQuery('SELECT MAX(id) AS m FROM rubrics $notTutorial')).first['m'] as String?;
    final int next = lastId == null ? 1 : int.parse(lastId.substring(_prefix.length)) + 1;
    return _prefix + next.toString().padLeft(5, '0');
  }


  //////////////////////////////////////////////////////
  //                    LECTURE                       //
  //////////////////////////////////////////////////////

  /// Charge une rubrique AVEC ses valeurs. Lève une exception si elle
  /// n'existe plus.
  Future<Rubric> loadRubric(String id) async {
    final db = await DatabaseHelper().database;
    final rows = await db.query('rubrics', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) throw Exception("Cette rubrique n'existe plus.");
    final Rubric rubric = Rubric.fromMap(rows.first);
    rubric.values = await getValues(id);
    return rubric;
  }

  /// Les valeurs d'une rubrique : clé (voir Rubric.valueKey : l'id du
  /// champ, suivi de celui de la ligne pour une case de tableau) → valeur.
  Future<Map<String, String>> getValues(String rubricId) async {
    final db = await DatabaseHelper().database;
    final rows = await db.query('rubricValues', where: 'rubricId = ?', whereArgs: [rubricId]);
    return {
      for (final row in rows)
        Rubric.valueKey(row['fieldId'] as String, row['rowId'] as String?): row['value'] as String,
    };
  }

  /// Les lignes des tableaux d'une rubrique : id du tableau → ses lignes,
  /// de haut en bas.
  Future<Map<String, List<RubricRow>>> getRows(String rubricId) async {
    final db = await DatabaseHelper().database;
    final rows = await db.query('rubricRows',
        where: 'rubricId = ?', whereArgs: [rubricId], orderBy: 'zOrder ASC, id ASC');
    final Map<String, List<RubricRow>> byGrid = {};
    for (final row in rows) {
      final RubricRow tableRow = RubricRow.fromMap(row);
      byGrid.putIfAbsent(tableRow.gridId, () => []).add(tableRow);
    }
    return byGrid;
  }

  /// Rubriques d'un dossier, triées par nom (sans leurs valeurs).
  Future<List<Rubric>> getRubricsFromFolder(String parentFolder) async {
    final db = await DatabaseHelper().database;
    final folder = FavoriteService.inFolder(parentFolder);
    final rows = await db.query('rubrics',
        where: folder.where, whereArgs: folder.args, orderBy: 'name ASC');
    return rows.map(Rubric.fromMap).toList();
  }

  /// Toutes les rubriques (recherche globale, sélecteur de liens), sans
  /// leurs valeurs.
  Future<List<Rubric>> getAllRubrics() async {
    final db = await DatabaseHelper().database;
    final rows = await db.query('rubrics');
    return sortRows(rows).map(Rubric.fromMap).toList();
  }


  //////////////////////////////////////////////////////
  //                  MODIFICATION                    //
  //////////////////////////////////////////////////////

  /// Enregistre ce qui est écrit dans le champ [fieldId] de la rubrique
  /// [rubricId] ([rowId] : la ligne, pour une case de tableau).
  /// [value] null = champ vidé (sa ligne en base est supprimée).
  Future<void> setValue(String rubricId, String fieldId, String? value, {String? rowId}) async {
    final db = await DatabaseHelper().database;
    final String row = rowId ?? ''; // '' = champ seul
    if (value == null) {
      await db.delete('rubricValues',
          where: 'rubricId = ? AND fieldId = ? AND rowId = ?', whereArgs: [rubricId, fieldId, row]);
    } else {
      // Ajoute la ligne, ou remplace celle qui existe déjà (même clé)
      await db.insert(
        'rubricValues',
        {'rubricId': rubricId, 'fieldId': fieldId, 'rowId': row, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }


  //////////////////////////////////////////////////////
  //              LIGNES DES TABLEAUX                 //
  //////////////////////////////////////////////////////

  /// Ajoute une ligne vide à la fin du tableau [gridId] de la rubrique
  /// [rubricId]. Retourne la ligne.
  Future<RubricRow> addRow(String rubricId, String gridId) async {
    final db = await DatabaseHelper().database;
    final num? last = (await db.rawQuery(
            'SELECT MAX(zOrder) AS m FROM rubricRows WHERE rubricId = ? AND gridId = ?',
            [rubricId, gridId]))
        .first['m'] as num?;
    final RubricRow row = RubricRow(
      id: rowIdOf(await nextRowNumber(db)),
      rubricId: rubricId,
      gridId: gridId,
      zOrder: last == null ? 0 : last.toDouble() + 1,
    );
    await db.insert('rubricRows', row.toMap());
    return row;
  }

  /// Supprime une ligne de tableau et ses valeurs (ses photos sont
  /// libérées).
  Future<void> deleteRow(RubricRow row) async {
    final db = await DatabaseHelper().database;
    final List<String> photos = await photoPaths('v.rowId = ?', [row.id]);
    await db.transaction((txn) async {
      await txn.delete('rubricValues', where: 'rowId = ?', whereArgs: [row.id]);
      await txn.delete('rubricRows', where: 'id = ?', whereArgs: [row.id]);
    });
    await FileStore.releaseAllIfUnused(photos);
  }

  /// Enregistre l'ordre des lignes d'un tableau : [rowIds] de haut en bas.
  Future<void> saveRowOrder(List<String> rowIds) async {
    final db = await DatabaseHelper().database;
    await db.transaction((txn) async {
      for (int i = 0; i < rowIds.length; i++) {
        await txn.update('rubricRows', {'zOrder': i.toDouble()}, where: 'id = ?', whereArgs: [rowIds[i]]);
      }
    });
  }

  /// Champ Photo : met la photo [sourcePath] dans le champ [fieldId] de la
  /// rubrique [rubricId] ([rowId] : la ligne, pour une case de tableau).
  /// Comme pour les zones photo des fiches : recadrée
  /// selon [crop], compressée à [targetWidth] × [targetHeight], enregistrée
  /// en rectangle dans le stockage partagé (la forme est découpée à
  /// l'affichage, voir PhotoInShape). Retourne le chemin de la photo.
  /// L'ancienne photo est libérée une fois la base à jour.
  Future<String> setPhoto(
    String rubricId,
    String fieldId,
    String sourcePath,
    CropArea crop,
    int targetWidth,
    int targetHeight, {
    String? rowId,
  }) async {
    final String? oldPath = (await getValues(rubricId))[Rubric.valueKey(fieldId, rowId)];

    // Traitement lourd dans un isolate (l'interface ne se fige pas)
    final Uint8List bytes = await File(sourcePath).readAsBytes();
    final EncodedImage? image =
        await Isolate.run(() => processImage(bytes, crop, targetWidth, targetHeight));
    if (image == null) throw Exception("Impossible de lire l'image sélectionnée.");

    final String newPath = await FileStore.save(image.bytes, FileStore.photosFolder, image.extension);
    try {
      await setValue(rubricId, fieldId, newPath, rowId: rowId);
    } catch (e) {
      await FileStore.releaseIfUnused(newPath); // pas de fichier orphelin
      rethrow;
    }
    if (oldPath != newPath) await FileStore.releaseIfUnused(oldPath);
    return newPath;
  }

  /// Champ Photo : retire la photo (le champ redevient vide) et la libère.
  Future<void> removePhoto(String rubricId, String fieldId, {String? rowId}) async {
    final String? oldPath = (await getValues(rubricId))[Rubric.valueKey(fieldId, rowId)];
    await setValue(rubricId, fieldId, null, rowId: rowId);
    await FileStore.releaseIfUnused(oldPath);
  }

  /// Renomme et/ou déplace une rubrique. Les paramètres null ne changent
  /// pas. Lève une exception si le nom est vide ou déjà pris à la
  /// destination par une AUTRE rubrique.
  Future<void> changeRubric(String id, {String? name, String? parentFolder}) async {
    final db = await DatabaseHelper().database;
    final Rubric rubric = await loadRubric(id);
    final String newParent = parentFolder ?? rubric.parentFolder;
    final String newName = await checkFreeName(
      table: 'rubrics',
      name: name ?? rubric.name,
      parentFolder: newParent,
      exceptId: id,
    );
    await db.update('rubrics', {'name': newName, 'parentFolder': newParent},
        where: 'id = ?', whereArgs: [id]);
  }

  /// Change l'apparence de l'icône d'une rubrique (design du sceau +
  /// couleurs du rouleau, du ruban et du sceau).
  Future<void> setIconStyle(String id, IconStyle style) async {
    final db = await DatabaseHelper().database;
    await db.update(
      'rubrics',
      {'iconDesign': style.design, 'iconColors': IconStyle.encodeColors(style.colors)},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Duplique une rubrique dans le même dossier : « nom (copie) » (ou
  /// « nom (copie 2) »…), avec toutes ses valeurs et ses étiquettes.
  /// Retourne l'ID de la copie.
  Future<String> duplicateRubric(String id) async {
    final db = await DatabaseHelper().database;
    final Rubric source = await loadRubric(id);

    // Premier nom libre dans le dossier (comme pour les fiches)
    final Set<String> names = (await db.query('rubrics',
            columns: ['name'], where: 'parentFolder = ?', whereArgs: [source.parentFolder]))
        .map((row) => row['name'] as String)
        .toSet();
    String name = '${source.name} (copie)';
    int number = 2;
    while (names.contains(name)) {
      name = '${source.name} (copie $number)';
      number++;
    }

    final Rubric copy = Rubric(
      id: await _generateId(),
      name: name,
      parentFolder: source.parentFolder,
      templateId: source.templateId,
      lastModified: LastModified.now(),
      iconDesign: source.iconDesign,
      iconColors: source.iconColors,
    );
    // Transaction : la rubrique, ses lignes de tableau et toutes ses
    // valeurs, ou rien
    await db.transaction((txn) async {
      await txn.insert('rubrics', copy.toMap());
      // Les lignes de tableau, copiées avec un nouvel id (ancien → nouveau)
      final Map<String, String> rowCopies = {};
      int next = await nextRowNumber(txn);
      for (final row in await txn.query('rubricRows', where: 'rubricId = ?', whereArgs: [id])) {
        final String newId = rowIdOf(next++);
        rowCopies[row['id'] as String] = newId;
        await txn.insert('rubricRows', {...row, 'id': newId, 'rubricId': copy.id});
      }
      // Les valeurs (celles d'une case de tableau : dans la ligne copiée)
      for (final value in await txn.query('rubricValues', where: 'rubricId = ?', whereArgs: [id])) {
        final String rowId = value['rowId'] as String? ?? '';
        await txn.insert('rubricValues', {
          'rubricId': copy.id,
          'fieldId': value['fieldId'],
          'rowId': rowId.isEmpty ? '' : (rowCopies[rowId] ?? rowId),
          'value': value['value'],
        });
      }
    });
    await TagService().copyTags(id, copy.id);
    return copy.id;
  }

  /// Supprime une rubrique et ses valeurs (cascade), puis transforme en
  /// texte les liens qui pointaient vers elle (voir LinkCleaner).
  Future<void> deleteRubric(String id) async {
    final db = await DatabaseHelper().database;
    // Ses photos, notées avant la suppression (libérées ensuite)
    final List<String> photos = await photoPaths('v.rubricId = ?', [id]);
    await db.delete('rubrics', where: 'id = ?', whereArgs: [id]);
    await FileStore.releaseAllIfUnused(photos);
    await LinkCleaner.removeDeadLinks();
  }

  /// Les chemins des photos (champs Photo) des valeurs qui respectent
  /// [where] (sur rubricValues « v » et rubricFields « f »).
  /// Ex. photoPaths('v.rubricId = ?', [id]).
  static Future<List<String>> photoPaths(String where, List<Object?> args) async {
    final db = await DatabaseHelper().database;
    final rows = await db.rawQuery('''
      SELECT v.value AS path FROM rubricValues v
      JOIN rubricFields f ON f.id = v.fieldId
      WHERE f.type = 'photo' AND $where
    ''', args);
    return [for (final row in rows) row['path'] as String];
  }
}
