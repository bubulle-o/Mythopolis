import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:mythopolis/models/icon_style.dart';
import 'package:mythopolis/models/map_model.dart';
import 'package:mythopolis/models/map_pin.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/favorite_service.dart';
import 'package:mythopolis/services/file_store.dart';
import 'package:mythopolis/services/last_modified.dart';
import 'package:mythopolis/services/link_cleaner.dart';
import 'package:mythopolis/services/tag_service.dart';
import 'package:mythopolis/services/name_check.dart';
import 'package:mythopolis/utils/default_icon_colors.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/icon_catalog.dart';
import 'package:mythopolis/utils/image_processing.dart';
import 'package:mythopolis/utils/sorting.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';


//////////////////////////////////////////////////////
//                    SINGLETON                     //
//////////////////////////////////////////////////////

/// Service responsable des cartes et de leurs pins.
///
/// L'image d'une carte est dans le stockage PARTAGÉ (FileStore) : une
/// carte dupliquée réutilise le même fichier. Les pins sont supprimés
/// automatiquement avec leur carte (cascade en base).
class MapService {

  static final MapService _instance = MapService._internal();
  factory MapService() => _instance;
  MapService._internal();

  static const String _mapPrefix = 'map_';
  static const String _pinPrefix = 'pin_';


  //////////////////////////////////////////////////////
  //                   IDENTIFIANTS                   //
  //////////////////////////////////////////////////////

  /// ID unique incrémental : "map_00001", "pin_00001"…
  Future<String> _generateId(String table, String prefix) async {
    final db = await DatabaseHelper().database;
    final String? lastId = (await db.rawQuery('SELECT MAX(id) AS last FROM $table $notTutorial'))
        .first['last'] as String?;
    final int next = lastId == null ? 1 : int.parse(lastId.substring(prefix.length)) + 1;
    return prefix + next.toString().padLeft(5, '0');
  }


  //////////////////////////////////////////////////////
  //                      CARTES                      //
  //////////////////////////////////////////////////////

  /// Crée une carte [name] dans [parentFolder] avec l'image [sourcePath]
  /// (gardée entière, réduite à 4096 px max). Retourne l'ID.
  /// Lève une exception si le nom est vide ou déjà pris dans le dossier.
  Future<String> createMap(String name, String parentFolder, String sourcePath) async {
    // Nom nettoyé, non vide et libre dans ce dossier (voir checkFreeName)
    name = await checkFreeName(table: 'maps', name: name, parentFolder: parentFolder);

    final ShrunkImage image = await _importImage(sourcePath);
    final String imagePath =
        await FileStore.save(image.bytes, FileStore.mapsFolder, image.extension);

    final db = await DatabaseHelper().database;
    final MapModel map = MapModel(
      id: await _generateId('maps', _mapPrefix),
      name: name,
      parentFolder: parentFolder,
      imagePath: imagePath,
      imageWidth: image.width,
      imageHeight: image.height,
      lastModified: LastModified.now(),
      // Couleurs par défaut du thème actif, enregistrées pour de bon
      iconColors: newIconColors(ObjectKind.map, MapModel.defaultIconDesign),
    );
    await db.insert('maps', map.toMap());
    return map.id;
  }

  /// Lit et réduit une image dans un isolate (l'écran ne se fige pas).
  Future<ShrunkImage> _importImage(String sourcePath) async {
    final Uint8List bytes = await File(sourcePath).readAsBytes();
    final ShrunkImage? image =
        await Isolate.run(() => shrinkImage(bytes, kMapImageMaxSide));
    if (image == null) throw Exception("Impossible de lire l'image");
    return image;
  }

  /// Charge une carte. Lève une exception si elle est introuvable.
  Future<MapModel> loadMap(String id) async {
    final db = await DatabaseHelper().database;
    final rows = await db.rawQuery('SELECT * FROM maps WHERE id = ?', [id]);
    if (rows.isEmpty) throw Exception("Cette carte n'existe plus.");
    return MapModel.fromMap(rows.first);
  }

  /// Renomme et/ou déplace une carte. Les paramètres null ne changent pas.
  Future<void> changeMap(String id, {String? name, String? parentFolder}) async {
    final MapModel map = await loadMap(id);
    final String newParent = parentFolder ?? map.parentFolder;
    // Nom nettoyé, non vide, libre à la destination pour une AUTRE carte
    final String newName = await checkFreeName(
      table: 'maps',
      name: name ?? map.name,
      parentFolder: newParent,
      exceptId: id,
    );

    final db = await DatabaseHelper().database;
    await db.update(
      'maps',
      {'name': newName, 'parentFolder': newParent},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Change l'apparence de l'icône d'une carte (design + couleur du sceau).
  Future<void> setIconStyle(String id, IconStyle style) async {
    final db = await DatabaseHelper().database;
    await db.update(
      'maps',
      {'iconDesign': style.design, 'iconColors': IconStyle.encodeColors(style.colors)},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Remplace l'image de la carte. Les pins ne bougent pas (positions en
  /// fraction de l'image). L'ancienne image est libérée.
  Future<void> changeImage(String id, String sourcePath) async {
    final MapModel map = await loadMap(id);
    final ShrunkImage image = await _importImage(sourcePath);
    final String imagePath =
        await FileStore.save(image.bytes, FileStore.mapsFolder, image.extension);

    final db = await DatabaseHelper().database;
    await db.update(
      'maps',
      {'imagePath': imagePath, 'imageWidth': image.width, 'imageHeight': image.height},
      where: 'id = ?',
      whereArgs: [id],
    );
    await FileStore.releaseIfUnused(map.imagePath);
  }

  /// Duplique une carte (« nom (copie) », même dossier) avec tous ses
  /// pins. L'image est partagée. Retourne l'ID de la copie.
  Future<String> duplicateMap(String id) async {
    final db = await DatabaseHelper().database;
    final MapModel source = await loadMap(id);

    // Premier nom libre dans le dossier
    final Set<String> names = (await db.rawQuery(
      'SELECT name FROM maps WHERE parentFolder = ?', [source.parentFolder],
    )).map((row) => row['name'] as String).toSet();
    String name = '${source.name} (copie)';
    int number = 2;
    while (names.contains(name)) {
      name = '${source.name} (copie $number)';
      number++;
    }

    final String newId = await _generateId('maps', _mapPrefix);
    final MapModel copy = MapModel(
      id: newId,
      name: name,
      parentFolder: source.parentFolder,
      imagePath: source.imagePath,
      imageWidth: source.imageWidth,
      imageHeight: source.imageHeight,
      iconPath: source.iconPath,
      lastModified: LastModified.now(),
      // La copie garde l'apparence de l'icône
      iconDesign: source.iconDesign,
      iconColors: source.iconColors,
    );

    // Tout ou rien : la carte et ses pins dans une même transaction
    final List<MapPin> pins = await getPins(id);
    await db.transaction((txn) async {
      await txn.insert('maps', copy.toMap());
      // IDs des pins : calculés ici (dans la transaction) et incrémentés
      final String? lastPin = (await txn.rawQuery('SELECT MAX(id) AS last FROM pins $notTutorial'))
          .first['last'] as String?;
      int next = lastPin == null ? 1 : int.parse(lastPin.substring(_pinPrefix.length)) + 1;
      for (final MapPin pin in pins) {
        final Map<String, dynamic> row = pin.toMap();
        row['id'] = _pinPrefix + next.toString().padLeft(5, '0');
        row['parentMap'] = newId;
        await txn.insert('pins', row);
        next++;
      }
    });
    // La copie garde les étiquettes de l'original
    await TagService().copyTags(id, newId);
    return newId;
  }

  /// Supprime une carte et ses pins (cascade), puis libère son image.
  Future<void> deleteMap(String id) async {
    final db = await DatabaseHelper().database;
    final MapModel map = await loadMap(id);
    await db.delete('maps', where: 'id = ?', whereArgs: [id]);
    // Liens vers cette carte → texte (voir LinkCleaner)
    await LinkCleaner.removeDeadLinks();
    await FileStore.releaseIfUnused(map.imagePath);
  }

  /// Cartes d'un dossier, triées par nom.
  Future<List<MapModel>> getMapsFromFolder(String parentFolder) async {
    final db = await DatabaseHelper().database;
    final folder = FavoriteService.inFolder(parentFolder);
    final rows = await db.query('maps',
        where: folder.where, whereArgs: folder.args, orderBy: 'name ASC');
    return rows.map((row) => MapModel.fromMap(row)).toList();
  }

  /// Toutes les cartes (recherche globale, sélecteur de liens).
  Future<List<MapModel>> getAllMaps() async {
    final db = await DatabaseHelper().database;
    final rows = await db.query('maps');
    return sortRows(rows).map((row) => MapModel.fromMap(row)).toList();
  }


  //////////////////////////////////////////////////////
  //                       PINS                       //
  //////////////////////////////////////////////////////

  /// Pins d'une carte.
  Future<List<MapPin>> getPins(String mapId) async {
    final db = await DatabaseHelper().database;
    final rows = await db.rawQuery('SELECT * FROM pins WHERE parentMap = ?', [mapId]);
    return rows.map((row) => MapPin.fromMap(row)).toList();
  }

  /// Pose un nouveau pin (design par défaut, taille normale).
  Future<MapPin> createPin({
    required String mapId,
    required double x,
    required double y,
    required String name,
    String? content,
  }) async {
    name = name.trim();
    if (name.isEmpty) throw Exception('Le nom est obligatoire.');
    final MapPin pin = MapPin(
      id: await _generateId('pins', _pinPrefix),
      parentMap: mapId,
      x: x,
      y: y,
      name: name,
      content: content,
      // Couleurs par défaut du thème actif, enregistrées pour de bon
      iconColors: newIconColors(ObjectKind.pin, MapPin.defaultIconDesign),
    );
    final db = await DatabaseHelper().database;
    await db.insert('pins', pin.toMap());
    return pin;
  }

  /// Enregistre toutes les valeurs d'un pin (position, texte, apparence).
  Future<void> updatePin(MapPin pin) async {
    if (pin.name.trim().isEmpty) throw Exception('Le nom est obligatoire.');
    final db = await DatabaseHelper().database;
    await db.update('pins', pin.toMap(), where: 'id = ?', whereArgs: [pin.id]);
  }

  /// Supprime un pin.
  Future<void> deletePin(String id) async {
    final db = await DatabaseHelper().database;
    await db.delete('pins', where: 'id = ?', whereArgs: [id]);
  }
}
