import 'dart:isolate';
import 'dart:typed_data';

import 'package:mythopolis/models/crop_area.dart';
import 'package:mythopolis/models/page_model.dart';
import 'package:mythopolis/services/choice_zone_service.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/file_store.dart';
import 'package:mythopolis/utils/image_processing.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';
import 'package:sqflite/sqflite.dart';
import 'dart:io';

class PageService {

  static final PageService _instance = PageService._internal();
  factory PageService() => _instance;
  PageService._internal();

  static const String _prefix = "page_";

  //////////////////////////////////////////////////////
  //                      CRUD                        //
  //////////////////////////////////////////////////////

  /// Crée une page et retourne son ID.
  /// Si [sourceBackgroundPath] est fourni, l'image est redimensionnée à
  /// [targetWidth] × [targetHeight] et copiée dans le stockage de l'app.
  Future<String> addPage(
    String? parentTemplate,
    String? parentSheet,
    String? sourceBackgroundPath,
    int targetWidth,
    int targetHeight,
    double zOrder,
  ) async {
    final db = await DatabaseHelper().database;
    String id = await _generateId();

    // Copie + compression du fond, si présent
    String? storedBackgroundPath;
    if (sourceBackgroundPath != null) {
      storedBackgroundPath = await _importBackground(
        sourceBackgroundPath, targetWidth, targetHeight,
      );
    }

    PageModel page = PageModel(
      id: id,
      parentTemplate: parentTemplate,
      parentSheet: parentSheet,
      backgroundPath: storedBackgroundPath,
      zOrder: zOrder,
    );

    await db.insert('pages', page.toMap());
    return id;
  }

  /// Recadre (si [crop] est fourni) puis redimensionne l'image source à
  /// [targetWidth] × [targetHeight], et l'enregistre dans le stockage
  /// partagé (FileStore) : PNG si elle a de la transparence, JPEG sinon,
  /// nommée d'après son empreinte. Retourne le chemin.
  ///
  /// Le nom change avec le contenu : Flutter ne réaffiche jamais une
  /// ancienne image gardée en cache.
  Future<String> _importBackground(
    String sourcePath,
    int targetWidth,
    int targetHeight, {
    CropArea? crop,
  }) async {
    final Uint8List bytes = await File(sourcePath).readAsBytes();

    // Décodage / recadrage / redimensionnement / encodage : plusieurs
    // secondes sur une grosse photo → dans un isolate, pour ne pas figer
    // l'interface. On ne lui passe que des données simples.
    final EncodedImage? image = await Isolate.run(
      () => processImage(bytes, crop, targetWidth, targetHeight),
    );
    if (image == null) {
      throw Exception("Impossible de lire l'image sélectionnée.");
    }
    return FileStore.save(image.bytes, FileStore.backgroundsFolder, image.extension);
  }

  /// Génère un ID unique incrémental au format "page_00001".
  Future<String> _generateId() async {
    final db = await DatabaseHelper().database;
    String? lastId = (await db.rawQuery('SELECT MAX(id) FROM pages $notTutorial'))
        .first['MAX(id)'] as String?;
    int nextId =
        lastId == null ? 1 : int.parse(lastId.substring(_prefix.length)) + 1;
    return _prefix + nextId.toString().padLeft(5, '0');
  }

  /// Charge une page par son ID. Lève une exception si elle est introuvable.
  Future<PageModel> loadPage(String id) async {
    final db = await DatabaseHelper().database;
    List<Map<String, Object?>> maps =
        await db.rawQuery('SELECT * FROM pages WHERE id = ?', [id]);
    if (maps.isEmpty) throw Exception("Cette page n'existe plus.");
    return PageModel.fromMap(maps.first);
  }

  //////////////////////////////////////////////////////
  //                  IMAGE DE FOND                   //
  //////////////////////////////////////////////////////

  /// Remplace le fond d'une page par [sourcePath], recadrée selon [crop]
  /// (pixels de l'image originale) puis compressée à la taille du canvas.
  /// L'ancien fichier est libéré une fois la base à jour (supprimé s'il ne
  /// sert plus à aucune page).
  Future<void> setBackground(
    String pageId,
    String sourcePath,
    CropArea crop,
    int targetWidth,
    int targetHeight,
  ) async {
    final db = await DatabaseHelper().database;
    final PageModel page = await loadPage(pageId);

    final String newPath = await _importBackground(
      sourcePath, targetWidth, targetHeight,
      crop: crop,
    );

    try {
      await db.update(
        'pages',
        {'backgroundPath': newPath},
        where: 'id = ?',
        whereArgs: [pageId],
      );
    } catch (e) {
      await FileStore.releaseIfUnused(newPath); // pas de fichier orphelin
      rethrow;
    }
    await FileStore.releaseIfUnused(page.backgroundPath);
  }

  /// Retire le fond d'une page (fond blanc) et libère son fichier.
  Future<void> removeBackground(String pageId) async {
    final db = await DatabaseHelper().database;
    final PageModel page = await loadPage(pageId);

    await db.update(
      'pages',
      {'backgroundPath': null},
      where: 'id = ?',
      whereArgs: [pageId],
    );
    await FileStore.releaseIfUnused(page.backgroundPath);
  }

  /// Supprime une page et ses zones (cascade), puis libère ses fichiers
  /// (fond, photos des zones).
  /// Refuse de supprimer la dernière page d'une template ou d'une fiche.
  Future<void> deletePage(String id) async {
    final db = await DatabaseHelper().database;
    PageModel page = await loadPage(id);

    final List<String> siblings = await _getSiblingIds(db, page);
    if (siblings.length <= 1) {
      throw Exception('Impossible de supprimer la dernière page.');
    }

    // Chemins relevés AVANT la suppression (la cascade efface les zones)…
    final List<String> files = await filesOfPages([id]);
    await db.delete('pages', where: 'id = ?', whereArgs: [id]);
    // …et libérés APRÈS : un fichier partagé par une autre page reste.
    // (Vérifiés tous ensemble, en une lecture de la base.)
    await FileStore.releaseAllIfUnused(files);
  }

  /// Fichiers utilisés par les pages [pageIds] : leurs fonds, les photos
  /// de leurs zones et les images des choix de leurs menus déroulants.
  /// Sert à les libérer après une suppression.
  Future<List<String>> filesOfPages(List<String> pageIds) async {
    if (pageIds.isEmpty) return [];
    final db = await DatabaseHelper().database;
    final String marks = List.filled(pageIds.length, '?').join(', ');
    final rows = await db.rawQuery(
      'SELECT backgroundPath AS path FROM pages WHERE id IN ($marks) AND backgroundPath IS NOT NULL '
      'UNION '
      'SELECT photoPath AS path FROM photoZones WHERE parentPage IN ($marks) AND photoPath IS NOT NULL '
      'UNION '
      'SELECT c.imagePath AS path FROM zoneChoices c JOIN choiceZones z ON z.id = c.parentZone '
      'WHERE z.parentPage IN ($marks) AND c.imagePath IS NOT NULL',
      [...pageIds, ...pageIds, ...pageIds],
    );
    return rows.map((row) => row['path'] as String).toList();
  }

  //////////////////////////////////////////////////////
  //              DUPLICATION / ORDRE                 //
  //////////////////////////////////////////////////////

  /// Duplique une page juste après l'originale et retourne l'ID de la copie.
  /// La copie a TOUTES ses zones (textes, photos, jauges) avec leur contenu.
  /// Le fond et les photos ne sont pas recopiés sur le disque : la copie
  /// pointe vers les mêmes fichiers (stockage partagé, voir FileStore).
  /// Les pages sont ensuite renumérotées 0..n-1.
  Future<String> duplicatePage(String id) async {
    final db = await DatabaseHelper().database;
    final PageModel source = await loadPage(id);

    // Hors transaction : _generateId utilise la connexion principale,
    // qui est bloquée pendant une transaction sqflite.
    final String newId = await _generateId();

    await db.transaction((txn) async {
      // Ordre actuel des pages du même parent, avec la copie insérée
      // juste après la source.
      final List<String> orderedIds = await _getSiblingIds(txn, source);
      orderedIds.insert(orderedIds.indexOf(source.id) + 1, newId);

      final PageModel copy = PageModel(
        id: newId,
        parentTemplate: source.parentTemplate,
        parentSheet: source.parentSheet,
        backgroundPath: source.backgroundPath, // même fichier, partagé
        zOrder: 0, // valeur provisoire, fixée par la renumérotation
      );
      await txn.insert('pages', copy.toMap());
      await _copyZones(txn, source.id, newId);
      await _renumber(txn, orderedIds);
    });
    return newId;
  }

  /// Copie la page [sourcePageId] (fond + toutes ses zones) dans une
  /// template ([parentTemplate]) ou une fiche ([parentSheet]), à la place
  /// [zOrder]. Retourne l'ID de la copie, qui ne dépend plus de la source.
  ///
  /// Sert à créer une fiche (copie de la 1re page de la template) et à
  /// dupliquer une fiche (copie de chacune de ses pages).
  Future<String> copyPage({
    required String sourcePageId,
    String? parentTemplate,
    String? parentSheet,
    required double zOrder,
  }) async {
    final db = await DatabaseHelper().database;
    final PageModel source = await loadPage(sourcePageId);

    // Hors transaction (voir duplicatePage)
    final String newId = await _generateId();

    await db.transaction((txn) async {
      final PageModel copy = PageModel(
        id: newId,
        parentTemplate: parentTemplate,
        parentSheet: parentSheet,
        backgroundPath: source.backgroundPath, // même fichier, partagé
        zOrder: zOrder,
      );
      await txn.insert('pages', copy.toMap());
      await _copyZones(txn, source.id, newId);
    });
    return newId;
  }

  //////////////////////////////////////////////////////
  //                COPIE DES ZONES                   //
  //////////////////////////////////////////////////////

  /// Tables des zones et préfixe de leurs IDs ("textZone_00000001"…).
  static const Map<String, String> _zoneTables = {
    'textZones': 'textZone_',
    'photoZones': 'photoZone_',
    'ratingZones': 'ratingZone_',
    'choiceZones': 'choiceZone_',
  };

  /// Copie toutes les zones de la page [fromPageId] vers [toPageId] :
  /// mêmes valeurs (position, contenu, options, ordre, photo), nouvel ID.
  /// Une photo déjà choisie garde le même fichier (stockage partagé).
  Future<void> _copyZones(
    Transaction txn,
    String fromPageId,
    String toPageId,
  ) async {
    for (final MapEntry(key: table, value: prefix) in _zoneTables.entries) {
      final List<Map<String, Object?>> rows = await txn.rawQuery(
        'SELECT * FROM $table WHERE parentPage = ? ORDER BY zOrder ASC',
        [fromPageId],
      );
      if (rows.isEmpty) continue;

      // Prochain numéro libre, puis +1 pour chaque zone copiée.
      // (Dans la transaction : les IDs des zones de cette table sont lus
      // avec la même connexion.)
      int next = await _nextZoneNumber(txn, table, prefix);

      for (final Map<String, Object?> row in rows) {
        final String newZoneId = prefix + next.toString().padLeft(8, '0');
        next++;

        // Copie de la ligne avec le nouvel ID et la nouvelle page
        final Map<String, Object?> copy = Map.of(row)
          ..['id'] = newZoneId
          ..['parentPage'] = toPageId;
        await txn.insert(table, copy);
        // Menu déroulant : ses choix sont copiés avec lui
        if (table == 'choiceZones') {
          await ChoiceZoneService.copyChoices(txn, row['id'] as String, newZoneId);
        }
      }
    }
  }

  /// Numéro à utiliser pour le prochain ID de [table] (1 si vide).
  Future<int> _nextZoneNumber(Transaction txn, String table, String prefix) async {
    final String? lastId = (await txn.rawQuery('SELECT MAX(id) FROM $table $notTutorial'))
        .first['MAX(id)'] as String?;
    return lastId == null ? 1 : int.parse(lastId.substring(prefix.length)) + 1;
  }

  /// Enregistre un nouvel ordre : la page orderedIds[i] reçoit zOrder = i.
  /// Tout est fait dans une transaction : soit tout passe, soit rien.
  Future<void> reorderPages(List<String> orderedIds) async {
    final db = await DatabaseHelper().database;
    await db.transaction((txn) => _renumber(txn, orderedIds));
  }

  /// IDs des pages ayant le même parent (template ou fiche), dans l'ordre.
  Future<List<String>> _getSiblingIds(DatabaseExecutor db, PageModel page) async {
    final bool isTemplate = page.parentTemplate != null;
    final List<Map<String, Object?>> maps = await db.rawQuery(
      'SELECT id FROM pages WHERE ${isTemplate ? 'parentTemplate' : 'parentSheet'} = ? '
      'ORDER BY zOrder ASC',
      [isTemplate ? page.parentTemplate : page.parentSheet],
    );
    return maps.map((row) => row['id'] as String).toList();
  }

  /// Donne à chaque page son index dans la liste comme zOrder.
  Future<void> _renumber(DatabaseExecutor db, List<String> orderedIds) async {
    final Batch batch = db.batch();
    for (int i = 0; i < orderedIds.length; i++) {
      batch.update(
        'pages',
        {'zOrder': i.toDouble()},
        where: 'id = ?',
        whereArgs: [orderedIds[i]],
      );
    }
    await batch.commit(noResult: true);
  }

  //////////////////////////////////////////////////////
  //                    LECTURE                       //
  //////////////////////////////////////////////////////

  /// Retourne les pages d'un template, dans l'ordre d'affichage.
  Future<List<PageModel>> getPagesFromTemplate(String templateId) async {
    final db = await DatabaseHelper().database;
    List<Map<String, Object?>> maps = await db.rawQuery(
      'SELECT * FROM pages WHERE parentTemplate = ? ORDER BY zOrder ASC',
      [templateId],
    );
    return maps.map((data) => PageModel.fromMap(data)).toList();
  }

  /// Retourne les pages d'une fiche, dans l'ordre d'affichage.
  Future<List<PageModel>> getPagesFromSheet(String sheetId) async {
    final db = await DatabaseHelper().database;
    List<Map<String, Object?>> maps = await db.rawQuery(
      'SELECT * FROM pages WHERE parentSheet = ? ORDER BY zOrder ASC',
      [sheetId],
    );
    return maps.map((data) => PageModel.fromMap(data)).toList();
  }
}

// Le traitement d'image (recadrage, rotation, compression) est dans
// utils/image_processing.dart, commun avec les photos des zones photo.
